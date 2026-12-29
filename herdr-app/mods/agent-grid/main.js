// Agent grid: agent-grid.toggle swaps the tabs view for up to four agents.
// Agents that wait for you come first. When you send one off, the next waiting
// one takes its slot. The layout holds the slots, so the grid survives reloads.

import { View, div } from "gpui-kit";
import { agents, panes, focused, layout, nextCommand, notify, run, checking } from "herdr";
import { slotsOf, withGrid, withoutGrid, nextSlots, neighbor } from "./grid.js";

const FOCUS_MS = 2000; // how long to wait for a focus request to land

export default class AgentGrid extends View {
  init(_props, cx) {
    this.since = {};      // address -> when its slot was first seen working
    this.sent = {};       // address -> when it started to work while in the grid
    this.want = null;     // { terminal, until }: a focus request under way
    this.pane = undefined; // the tab pane that last had the keyboard
    if (checking()) return;
    cx.spawn(async () => { for (;;) {
      const c = await nextCommand();
      if (c === "toggle") slotsOf(layout()) ? this.close() : this.open();
      else if (["left", "right", "up", "down"].includes(c)) this.go(c);
    } });
    cx.timer.every(300, () => this.tick());
  }

  list() { return agents().filter((a) => a.pane); }

  open() {
    const slots = nextSlots([], this.list(), () => false);
    if (!slots.length) { notify({ title: "No agents are running" }); return; }
    this.since = {}; this.sent = {};
    this.pane = focused()?.pane ?? null;
    run("layout.set", { layout: withGrid(layout(), slots) });
    const here = focused()?.terminal;
    this.focus(slots.includes(here) ? here : slots[0]);
  }

  close(pane = this.pane) {
    this.want = null;
    run("layout.set", { layout: withoutGrid(layout()) });
    if (pane && panes().some((p) => p.pane === pane)) run("pane.focus", { pane });
  }

  focus(terminal) {
    this.want = { terminal, until: Date.now() + FOCUS_MS };
    run("pane.focus", { terminal });
  }

  go(direction) {
    const slots = slotsOf(layout());
    if (!slots) { run("pane.go", { direction }); return; }
    const to = neighbor(slots, slots.indexOf(focused()?.terminal), direction);
    if (to) this.focus(to);
  }

  tick() {
    const slots = slotsOf(layout());
    if (!slots) return;
    const now = Date.now(), list = this.list(), at = focused();

    if (this.want) {
      if ((at?.terminal === this.want.terminal && !at.pane) || now > this.want.until) this.want = null;
      else run("pane.focus", { terminal: this.want.terminal });
    } else if (at?.pane) {
      // A tab pane took the keyboard: the sidebar, a new tab, a tab key.
      if (slots.includes(at.terminal)) this.focus(at.terminal);
      else { this.close(at.pane); return; }
    }

    const status = Object.fromEntries(list.map((a) => [a.address, a.status]));
    for (const s of slots) {
      if (status[s] !== "working") { this.since[s] = 0; delete this.sent[s]; }
      else if (!this.since[s]) {
        if (this.since[s] === 0) this.sent[s] = now;
        this.since[s] = now;
      }
    }
    const holder = this.want?.terminal ?? at?.terminal;
    // Never swap the slot you may be typing in, except just after you sent it off.
    const free = (s) => now - this.since[s] > 1000 && (s !== holder || now - (this.sent[s] ?? 0) < 5000);
    const next = nextSlots(slots, list, free);
    if (!next.length) { this.close(); return; }
    if (next.length === slots.length && next.every((s, i) => s === slots[i])) return;
    for (const s of Object.keys(this.since)) if (!next.includes(s)) { delete this.since[s]; delete this.sent[s]; }
    run("layout.set", { layout: withGrid(layout(), next) });
    const i = slots.indexOf(holder);
    this.focus(next.includes(holder) ? holder : next[Math.min(Math.max(i, 0), next.length - 1)]);
  }

  render() { return div().h(1); }
}
