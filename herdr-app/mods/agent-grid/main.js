// Agent grid: agent-grid.toggle swaps the tabs view for up to four agents.
// Agents that wait for you come first. When you send one off, the next waiting
// one takes its slot. agent-grid.claude and agent-grid.codex start an agent in the
// grid, or in a tab when the grid is off. The layout holds the slots, so the grid survives reloads.

import { View, div } from "gpui-kit";
import { agents, panes, focused, layout, nextCommand, run, checking, home, spaces } from "herdr";
import { slotsOf, doneAgents, whole, withGrid, withoutGrid, nextSlots, withNew, neighbor } from "./grid.js";

const FOCUS_MS = 2000; // how long to wait for a focus request to land
const START_MS = 10000; // how long to wait for a new agent's terminal
// Let fullscreen Codex redraw on resize. Keep one status row above INSERT
// so the prompt shares Claude's baseline even in a narrow quadrant.
const codexArgs = ["codex", "-c", 'tui.status_line=["context-remaining","weekly-limit"]'];
const START = { claude: ["claude"], codex: codexArgs };

export default class AgentGrid extends View {
  init(_props, cx) {
    this.since = {};      // address -> when its slot was first seen working
    this.sent = {};       // address -> when it started to work while in the grid
    this.want = null;     // { terminal, until }: a focus request under way
    this.last = null;     // { terminal, index }: the slot that last had the keyboard
    this.pane = undefined; // the tab pane that last had the keyboard
    this.starts = [];     // { space, known, until }: agents asked for, no terminal yet
    this.fresh = {};      // address -> when it started: new agents that report no status yet
    if (checking()) return;
    cx.spawn(async (cx) => { for (;;) {
      const c = await nextCommand();
      if (c === "toggle") slotsOf(layout()) ? this.close() : this.open();
      else if (["left", "right", "up", "down"].includes(c)) this.go(c);
      else if (START[c]) this.start(c, cx);
      else if (/^slot-\d$/.test(c)) this.pick(Number(c.slice(5)));
    } });
    cx.timer.every(300, () => this.tick());
  }

  // The agents with a pane, also those that just started and report no status yet.
  list() {
    const list = agents().filter((a) => a.pane), open = new Set(panes().map((p) => p.terminal));
    for (const s of Object.keys(this.fresh)) if (!open.has(s) || list.some((a) => a.address === s)) delete this.fresh[s];
    return [...list, ...Object.entries(this.fresh).map(([address, since]) => ({ address, since, status: "idle" }))];
  }

  // The new tab opens behind the grid; tick() gives its terminal a slot.
  start(name, cx) {
    const space = spaces().find((s) => s.active);
    if (!slotsOf(layout()) || !space) { run(`workflow.${name}`); return; }
    this.starts.push({ space: space.id, known: panes().map((p) => p.terminal), until: Date.now() + START_MS });
    run("tab.new", { space: space.id, argv: START[name], folder: space.machine ? undefined : home(), focus: false });
    // Look often, so that the agent draws its first screen at the size of its slot.
    cx.spawn(async (cx) => { for (let i = 0; i < 50 && this.starts.length; i++) { await cx.sleep(20); this.tick(); } });
  }

  // The terminal of an agent asked for in the grid, once it is there.
  arrived(now) {
    this.starts = this.starts.filter((s) => now < s.until);
    for (const start of this.starts) {
      const tabs = new Set(spaces().find((s) => s.id === start.space)?.tabs.map((x) => x.id));
      const pane = panes().find((p) => p.terminal && tabs.has(p.tab) && !start.known.includes(p.terminal) && !(p.terminal in this.fresh));
      if (!pane) continue;
      this.starts = this.starts.filter((s) => s !== start);
      for (const s of this.starts) s.known.push(pane.terminal);
      return pane.terminal;
    }
    return null;
  }

  open() {
    const list = this.list(), slots = nextSlots([], list, () => false);
    this.since = {}; this.sent = {}; this.last = null;
    this.pane = focused()?.pane ?? null;
    run("layout.set", { layout: withGrid(layout(), slots, doneAgents(list)) });
    const here = focused()?.terminal;
    this.focus(here && slots.includes(here) ? here : slots.find(Boolean));
  }

  close(pane = this.pane) {
    this.want = null;
    run("layout.set", { layout: withoutGrid(layout()) });
    if (pane && panes().some((p) => p.pane === pane)) run("pane.focus", { pane });
  }

  focus(terminal) {
    if (!terminal) return;
    this.want = { terminal, until: Date.now() + FOCUS_MS };
    run("pane.focus", { terminal });
  }

  go(direction) {
    const slots = slotsOf(layout());
    if (!slots) { run("pane.go", { direction }); return; }
    const to = neighbor(slots, slots.indexOf(focused()?.terminal || ""), direction);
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
    const now = Date.now(), added = this.arrived(now);
    if (added) this.fresh[added] = now;
    const list = this.list(), at = focused();
    const done = doneAgents(list);
    if (added) {
      if (slots.includes(added)) return;
      const next = withNew(slots, list, added, this.want?.terminal ?? at?.terminal);
      run("layout.set", { layout: withGrid(layout(), next, done) });
      this.focus(added);
      return;
    }
    if (at?.terminal && !at.pane && slots.includes(at.terminal)) this.last = { terminal: at.terminal, index: slots.indexOf(at.terminal) };
    // The agent with the keyboard closed: Herdr moved the keyboard to a tab, not the person.
    const lost = this.last && !(slots.includes(this.last.terminal) && list.some((a) => a.address === this.last.terminal));

    if (this.want) {
      if ((at?.terminal === this.want.terminal && !at.pane) || now > this.want.until) this.want = null;
      else run("pane.focus", { terminal: this.want.terminal });
    } else if (at?.pane && !lost && slots.some(Boolean)) {
      // A tab pane took the keyboard: the sidebar, a new tab, a tab key.
      if (at.terminal && slots.includes(at.terminal)) this.focus(at.terminal);
      else { this.close(at.pane); return; }
    }

    const status = Object.fromEntries(list.map((a) => [a.address, a.status]));
    for (const s of slots) {
      if (!s) continue;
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

    // A completion can change just the halo. Leave keyboard focus alone.
    const same = next.every((s, i) => s === slots[i]);
    if (!same || !whole(layout(), done)) run("layout.set", { layout: withGrid(layout(), next, done) });
    if (same && (!lost || this.want)) return;
    for (const s of Object.keys(this.since)) if (!next.includes(s)) { delete this.since[s]; delete this.sent[s]; }
    const i = lost ? this.last.index : Math.max(slots.indexOf(holder), 0);
    if (lost) this.last = null;
    this.focus(holder && next.includes(holder) ? holder : next[i] ?? next.find(Boolean));
  }

  render() { return div().h(1); }
}
