// Agent grid: agent-grid.toggle swaps the tabs view for up to four agents.
// Agents that wait for you come first. When you send one off, the next waiting
// one takes its slot. The layout holds the slots, so the grid survives reloads.

import { View, div } from "gpui-kit";
import { agents, panes, focused, layout, nextCommand, notify, run, checking } from "herdr";
import { slotsOf, whole, withGrid, withoutGrid, nextSlots, neighbor } from "./grid.js";

const FOCUS_MS = 2000; // how long to wait for a focus request to land

export default class AgentGrid extends View {
  init(_props, cx) {
    this.since = {};      // address -> when its slot was first seen working
    this.sent = {};       // address -> when it started to work while in the grid
    this.want = null;     // { terminal, until }: a focus request under way
    this.last = null;     // { terminal, index }: the slot that last had the keyboard
    this.pane = undefined; // the tab pane that last had the keyboard
    if (checking()) return;
    cx.spawn(async () => { for (;;) {
      const c = await nextCommand();
      if (c === "toggle") slotsOf(layout()) ? this.close() : this.open();
      else if (["left", "right", "up", "down"].includes(c)) this.go(c);
      else if (/^slot-\d$/.test(c)) this.pick(Number(c.slice(5)));
    } });
    cx.timer.every(300, () => this.tick());
  }

  list() { return agents().filter((a) => a.pane); }

  open() {
    const slots = nextSlots([], this.list(), () => false);
    if (!slots.length) { notify({ title: "No agents are running" }); return; }
    this.since = {}; this.sent = {}; this.last = null;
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

  // Command 1 to 4: the grid's agents, or the tabs when the grid is off.
  pick(n) {
    const slots = slotsOf(layout());
    if (!slots) run("tab.select", { index: n });
    else if (slots[n - 1]) this.focus(slots[n - 1]);
  }

  tick() {
    const slots = slotsOf(layout());
    if (!slots) return;
    const now = Date.now(), list = this.list(), at = focused();
    if (!at?.pane && slots.includes(at?.terminal)) this.last = { terminal: at.terminal, index: slots.indexOf(at.terminal) };
    // The agent with the keyboard closed: Herdr moved the keyboard to a tab, not the person.
    const lost = this.last && !(slots.includes(this.last.terminal) && list.some((a) => a.address === this.last.terminal));

    if (this.want) {
      if ((at?.terminal === this.want.terminal && !at.pane) || now > this.want.until) this.want = null;
      else run("pane.focus", { terminal: this.want.terminal });
    } else if (at?.pane && !lost) {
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
    const holder = this.want?.terminal ?? (lost ? this.last.terminal : at?.terminal);
    // Never swap the slot you may be typing in, except just after you sent it off.
    const free = (s) => now - this.since[s] > 1000 && (s !== holder || now - (this.sent[s] ?? 0) < 5000);
    const next = nextSlots(slots, list, free);
    if (!next.length) { this.close(); return; }
    const same = whole(layout(), slots) && next.length === slots.length && next.every((s, i) => s === slots[i]);
    if (same && (!lost || this.want)) return;
    for (const s of Object.keys(this.since)) if (!next.includes(s)) { delete this.since[s]; delete this.sent[s]; }
    if (!same) run("layout.set", { layout: withGrid(layout(), next) });
    const i = lost ? this.last.index : Math.max(slots.indexOf(holder), 0);
    this.focus(next.includes(holder) ? holder : next[Math.min(i, next.length - 1)]);
  }

  render() { return div().h(1); }
}
