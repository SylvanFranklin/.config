// The Neovim of ~/funny (kept open by mods/workflow), then
// the agents of every space in one queue, oldest first: a new agent goes last.
// Its helpers come below it, then sessions with their numbered tabs.

import { View, div, image, svg, PathBuilder } from "gpui-kit";
import { v_flex, h_flex, ScrollHandle } from "gpui-base";
import { spaces, panes, agents, terminals, focused, setAgentOrder, nextCommand, run, home, theme, shared, setShared, layout } from "herdr";
import { GUTTER, WIDTH, FLOOR_MS, laneX, reach, moving, glide, part, bezier } from "./wires.js"; // a copy of border-collie/wires.js

function find(node, id) {
  if (node?.id === id) return node;
  for (const child of node?.children ?? []) {
    const found = find(child, id);
    if (found) return found;
  }
  return null;
}

// The sidebar's rail goes by its width, not a flag: dragging its edge narrows it too.
const narrow = () => (find(layout(), "sidebar")?.size?.px ?? Infinity) < 160;

// Terminal addresses count up (t9, t1a, t1b), so they give the order of start.
const serial = (a) => a.address.split("/").pop();
const byStart = (a, b) => serial(a).length - serial(b).length || (serial(a) < serial(b) ? -1 : serial(a) > serial(b) ? 1 : 0);

const EDITOR_H = 61; // a 31 header and a 30 row

export default class AgentQueue extends View {
  init(_props, cx) {
    this.agentFolded = new Set();
    this.visibleAgents = [];
    this.rowAgent = new Map(); // a row drawn just now -> its agent's address
    this.lanes = {};           // agent address -> its wire's lane, gliding
    this.wireTick = Date.now();
    // Wires move for a second when an agent starts or stops; no redraw between.
    cx.timer.every(40, (cx) => {
      const now = Date.now(), wires = shared("wires") ?? {}, delta = Math.min(200, now - this.wireTick);
      this.wireTick = now;
      const gliding = glide(this.lanes, wires, delta);
      if (gliding || this.wasMoving || Object.values(wires).some(w => moving(w, now))) cx.notify();
      this.wasMoving = gliding || Object.values(wires).some(w => moving(w, now));
    });
    cx.spawn(async () => { for (;;) {
      const command = await nextCommand();
      if (command === "next" && this.visibleAgents.length) {
        const index = this.visibleAgents.indexOf(focused()?.pane);
        run("pane.focus", { pane: this.visibleAgents[(index + 1) % this.visibleAgents.length] });
      }
    }});
    this.scroll = ScrollHandle.new(); // brings the focused agent into view
  }

  // Keep the agent number aligned with the navigation order and the visible rows.
  prepareAgents() {
    const ps = panes();
    const tabs = spaces().flatMap(s => s.tabs ?? []);
    const clean = value => (value ?? "").replace(/^[^\p{L}\p{N}]+/u, "").trim();
    const label = a => {
      const tab = tabs.find(tab => tab.id === a.tab);
      const pane = ps.find(p => p.pane === a.pane);
      if (!tab) return a.title || a.program?.name || "";
      const prog = pane?.program?.name;
      const live = clean(pane?.title);
      const telling = live && live !== prog && !/^[~/]|^[A-Za-z]:\\/.test(live) && !live.includes("@") && live.toLowerCase() !== pane?.program?.key;
      return (tab.panes > 1 || tab.name === prog || !tab.named) && telling ? live : tab.panes > 1 ? String(tab.index) : tab.name;
    };
    const available = agents();
    this.agentList = available.slice().sort(byStart);
    this.agentLabels = new Map(this.agentList.map(a => [a.address, label(a)]));
    this.agentTerminals = terminals();
    this.agentStatuses = new Map(available.map(a => [a.address, a.status]));
    this.visibleAgents = this.agentList.map(a => a.pane);
    setAgentOrder(this.agentList.map(a => a.address));
  }

  agentRows(t, collapsed) {
    const color = status => status === "working" ? t.ansi3 : status === "done" ? t.ansi4 : "#ffffff";
    const isCodex = program => program?.key?.toLowerCase() === "codex" || program?.name?.toLowerCase() === "codex";
    const icon = (program, size) => isCodex(program) ? image("mods/spaces-agents/codex.svg").w(size).h(size).flex_none()
      : !program?.icon ? null
      : program.tint ? svg(program.icon).size(size).flex_none().text_color(t.foreground) : image(program.icon).w(size).h(size).flex_none();
    const tree = (address, lines = []) => {
      const kids = this.agentTerminals.filter(k => k.parent === address && k.state === "live");
      return kids.flatMap((k, i) => [{ terminal: k, lines: [...lines, i === kids.length - 1 ? "└" : "├"] }, ...tree(k.address, [...lines, i === kids.length - 1 ? "" : "│"])]);
    };
    return this.agentList.flatMap((a, i) => {
      const index = i + 1;
      const subs = collapsed ? [] : tree(a.address);
      const pic = icon(a.program, 16);
      const label = this.agentLabels.get(a.address);
      const session = label && !/^\d+$/.test(label) ? label : a.title;
      const name = session && !/^(?:[~\/]|[A-Za-z]:\\)/.test(session) && !/^\d+$/.test(session) && session !== a.address && session !== a.address.split("/").pop() ? session : a.program?.name || "Agent";
      const row = h_flex().id(`ag-${a.address}`).h(30).flex_none().items_center().rounded(8)
        .px(collapsed ? 8 : 8).when(!collapsed, el => el.pl(24)).gap(9).relative()
        // Working agents get the tab bar's spinner in the gap before their number.
        .when(!collapsed && a.status === "working", el => el.child(div().absolute().left(7).top(9)
          .child(svg("mods/workspace-chrome/spinner.svg").size(12).text_color(t.working).spin(900))))
        .when(a.focused, el => el.bg(t.raised)).hover(el => el.bg(t.hover)).cursor_pointer()
        .on_click(() => run("pane.focus", { pane: a.pane }))
        .child(div().flex_1().min_w(0).truncate().text_color(color(a.status)).when(a.focused, el => el.font_bold()).child(collapsed ? String(index) : `${index}:${name}`))
        .when(Boolean(pic), el => el.child(pic))
        .when(subs.length > 0, el => el.child(div().id(`fold-${a.address}`).px(3).text_color(t.dim)
          .on_click((_e, cx) => { cx.stop_propagation(); this.agentFolded.has(a.address) ? this.agentFolded.delete(a.address) : this.agentFolded.add(a.address); cx.notify(); })
          .child(svg(`mods/workspace-chrome/chevron-${this.agentFolded.has(a.address) ? "right" : "down"}.svg`).size(11))));
      this.rowAgent.set(row, a.address);
      if (this.agentFolded.has(a.address)) return [row];
      return [row, ...subs.map(({ terminal: k, lines }) => {
        const status = this.agentStatuses.get(k.address) ?? k.status;
        const pic = icon(k.program, 14);
        return h_flex().id(`sub-${k.address}`).pl(48).pr(8).h(30).flex_none().rounded(8).items_center()
          .when(k.address === focused()?.agent, el => el.bg(t.raised)).hover(el => el.bg(t.hover))
          .on_click(() => run("terminal.peek", { terminal: k.address }))
          .children(lines.map(line => div().self_start().mt(-4).w(9).h(17).mr(4).flex_none()
            .when(Boolean(line), el => el.border_l(1.5).border_color(t.input))
            .when(line === "└" || line === "├", el => el.border_b(1.5).rounded_bl(6))))
          .child(div().flex_1().min_w(0).truncate().text_color(color(status === "error" ? "blocked" : status === "done" ? "idle" : status)).child(k.name || k.template || k.program?.name || k.address))
          .when(Boolean(pic), el => el.child(div().ml(8).flex_none().child(pic)));
      })];
    });
  }

  // A wire for each agent that works: set where it goes, and drop it once it is back at the floor.
  plugIn(list, collapsed) {
    const now = Date.now(), old = shared("wires") ?? {}, wires = {};
    const working = new Set(collapsed ? [] : agents().filter(a => a.status === "working").map(a => a.address));
    const at = new Map();
    list.forEach((el, i) => { if (this.rowAgent.has(el)) at.set(this.rowAgent.get(el), i); });
    for (const [address, i] of at) {
      const wire = old[address], on = working.has(address);
      if (!wire && !on) continue;
      const len = Math.min(900, 160 + 45 * (i + 1));
      if (!wire) wires[address] = { at: now, len };
      // Turn round where it is now, so that it never jumps.
      else if (on && wire.off != null) wires[address] = { at: now - reach(wire, now), len: wire.len };
      else if (!on && wire.off == null) wires[address] = { off: now - (FLOOR_MS + wire.len - reach(wire, now)), len: wire.len };
      else if (on || reach(wire, now) > 0) wires[address] = wire;
    }
    // The upper the row, the more to the inside its lane: no wire crosses another.
    const order = [...at.keys()].filter(address => wires[address]), n = order.length;
    order.forEach((address, i) => { wires[address] = { ...wires[address], q: (n - 1 - i) * Math.min(1, 4 / Math.max(1, n - 1)) }; });
    if (JSON.stringify(wires) !== JSON.stringify(old)) setShared("wires", wires);
    glide(this.lanes, wires, 0);
    return order.map(address => ({ address, wire: wires[address], row: at.get(address), lane: this.lanes[address] }));
  }

  // The pieces of wire beside row `i` (-1: the header above the list, -2: the editor above that).
  wirePieces(wires, i, t) {
    const now = Date.now(), left = WIDTH - GUTTER, high = i === -2 ? EDITOR_H : i < 0 ? 31 : 30;
    const pieces = wires.filter(w => w.row >= i).flatMap(({ address, wire, row, lane }) => {
      const share = (reach(wire, now) - FLOOR_MS) / wire.len * (row + 3) - (i + 2);
      if (share <= 0) return [];
      const x = laneX(lane) - left, bend = i < 0 ? 0 : i % 2 ? -2.2 : 2.2;
      const line = part(row === i
        ? [...bezier([x, 0], [x + bend, high * 0.3], [x, high * 0.5], [9, high * 0.5], 28)]
        : Array.from({ length: 19 }, (_, k) => [x + bend * Math.sin(Math.PI * k / 18), high * k / 18]), share);
      const draw = (width, color) => {
        const p = PathBuilder.stroke(width);
        line.forEach(([px, py], k) => p[k ? "line_to" : "move_to"](`${px / GUTTER * 100}%`, `${py / high * 100}%`));
        return globalThis.window.paint_path(p.build(), color).absolute().top(0).left(0).size_full();
      };
      const live = wire.off == null && !moving(wire, now);
      return [draw(3, t.input), live
        ? div().id(`current-${address}-${i}`).absolute().top(0).left(0).size_full().loop("opacity", { from: 0.35, to: 1, period: 1800 }).child(draw(1.3, t.working))
        : draw(1.3, t.working),
        ...(row === i && share >= 1 ? [div().absolute().left(3).top("50%").mt(-3.5).w(7).h(7).rounded(2).bg(t.working)] : [])];
    });
    return div().absolute().top(0).bottom(0).right(i < 0 ? 0 : -GUTTER).w(GUTTER).children(pieces);
  }

  editorRow(t, collapsed) {
    const tabs = new Set((spaces().find(s => !s.machine && s.folder?.replace(/\/+$/, "") === home() + "/funny")?.tabs ?? []).map(tab => tab.id));
    const vim = panes().find(p => tabs.has(p.tab) && p.program?.key === "nvim");
    const active = Boolean(vim) && focused()?.pane === vim.pane;
    return h_flex().id("funny-nvim").w_full().h(30).flex_none().items_center().rounded(8).px(8).gap(9)
      .when(!collapsed, el => el.pl(24)).when(active, el => el.bg(t.raised))
      .hover(el => el.bg(t.hover)).cursor_pointer().tooltip("Neovim in ~/funny (⌘⇧N)")
      .on_click(() => run("workflow.funny"))
      .when(!collapsed, el => el.child(div().flex_1().min_w(0).truncate()
        .text_color(vim ? t.foreground : t.dim).when(active, el => el.font_bold()).child("funny")))
      .child(svg("icons/nvim.svg").size(16).flex_none().text_color(vim ? t.ansi2 : t.dim));
  }

  render() {
    const t = theme();
    const collapsed = narrow();
    // The space picker shows these colors.
    const palette = ["ansi6", "ansi3", "ansi4", "ansi5", "ansi2", "ansi1"];
    const sp = spaces();
    const ids = new Set(sp.map(p => p.id));
    const kept = Object.fromEntries(Object.entries(shared("space.colors") ?? {}).filter(([id]) => ids.has(id)));
    let changed = Object.keys(kept).length !== Object.keys(shared("space.colors") ?? {}).length;
    for (const p of sp) {
      if (kept[p.id] || p.name === "~") continue;
      const uses = c => Object.values(kept).filter(v => v === c).length;
      kept[p.id] = palette.reduce((best, c) => uses(c) < uses(best) ? c : best);
      changed = true;
    }
    if (changed) setShared("space.colors", kept);
    this.prepareAgents();
    this.rowAgent.clear();
    const rows = this.agentRows(t, collapsed);
    const wires = this.plugIn(rows, collapsed);
    const list = collapsed ? rows : rows.map((el, i) => div().relative().flex_none().w_full().child(el).child(this.wirePieces(wires, i, t)));
    // Bring the focused agent into view when it, or its place in the list, changes.
    const active = this.agentList.find(a => a.focused)?.address;
    this.activeAt = rows.findIndex(el => active && this.rowAgent.get(el) === active);
    if (active !== this.revealed || this.activeAt !== this.revealedAt) {
      this.revealed = active;
      this.revealedAt = this.activeAt;
      if (this.activeAt >= 0) this.scroll.scroll_to_item(this.activeAt);
    }
    return v_flex().size_full().min_h(0).bg(t.chrome).text_size(13)
      .child(collapsed ? this.editorRow(t, true) : v_flex().relative().h(EDITOR_H).flex_none()
        .child(h_flex().h(31).flex_none().pl(16).items_center().text_size(11.5).text_color(t.dim).child("Editor"))
        .child(div().w_full().pl(8).pr(8 + GUTTER).child(this.editorRow(t, false)))
        .child(this.wirePieces(wires, -2, t)))
      .child(h_flex().relative().h(31).flex_none().pl(16).items_center().text_size(11.5).text_color(t.dim)
        .when(!collapsed, el => el.child("Agents").child(this.wirePieces(wires, -1, t))))
      .child(v_flex().id("agent-list").min_h(0).px(collapsed ? 0 : 8)
        .when(collapsed, el => el.flex_1())
        .when(!collapsed, el => el.h(rows.length * 30).max_h("50%").flex_none().pr(GUTTER))
        .overflow_y_scroll().track_scroll(this.scroll)
        // A block above (another mod's) growing, or the window resizing, shrinks this list and can push the focused agent out.
        .on_size_change((_size, cx) => { if (this.activeAt >= 0) { this.scroll.scroll_to_item(this.activeAt); cx.notify(); } })
        .children(list))
      .when(!collapsed, el => el
        .child(h_flex().h(31).mt(8).pl(16).items_center().text_size(11.5).text_color(t.dim).flex_none().child("Sessions"))
        .child(v_flex().id("session-list").flex_1().min_h(0).px(8).pb(14).overflow_y_scroll()
          .children(this.sessionRows(t, sp))));
  }

  sessionRows(t, spaces) {
    const ps = panes();
    return spaces.flatMap(space => {
      const head = h_flex().id(`space-${space.id}`).h(28).flex_none().px(8).gap(6).items_center().rounded(8)
        .cursor_pointer().hover(el => el.bg(t.hover)).tooltip(space.folder)
        .on_click(() => run("space.select", { id: space.id }))
        .child(div().w(12).flex_none().text_color(t.accent).child(space.active ? "▶" : ""))
        .child(div().flex_1().min_w(0).truncate().font_bold().text_color(t.foreground).child(space.name));
      // Match the tab bar's numbering. Put away tabs stay available after the numbered ones.
      const visible = space.tabs.filter(tab => !tab.settled || tab.active);
      const hidden = space.tabs.filter(tab => tab.settled && !tab.active);
      return [head, ...visible.concat(hidden).map((tab, i) => {
        const active = space.active && tab.active;
        const settled = i >= visible.length;
        const program = ps.find(p => p.tab === tab.id && p.program?.agent)?.program ?? ps.find(p => p.tab === tab.id)?.program;
        const title = tab.named ? tab.name : program?.name ?? "Terminal";
        return h_flex().id(`session-${tab.id}`).h(24).flex_none().pl(42).pr(8).gap(6).items_center().rounded(6)
          .when(active, el => el.bg(t.raised)).cursor_pointer().hover(el => el.bg(t.hover)).tooltip(title)
          .on_click(() => {
            if (settled) run("tab.unsettle", { id: tab.id });
            run("space.select", { id: space.id });
            run("tab.select", { id: tab.id });
          })
          .child(div().flex_none().text_color(active ? t.accent : t.dim).child(settled ? "↩" : String(i + 1)))
          .child(div().flex_1().min_w(0).truncate().text_color(active ? t.foreground : settled ? t.dim : t.muted).child(title))
          .when(tab.status === "working", el => el.child(svg("mods/workspace-chrome/spinner.svg").size(12).flex_none().text_color(t.working).spin(900)))
          .when(tab.status === "blocked" || tab.status === "done", el => el.child(div().size(6).rounded(3).flex_none().bg(t[tab.status])));
      })];
    });
  }
}
