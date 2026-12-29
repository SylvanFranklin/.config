// Workspace spaces: stable colored avatars, worktrees under their checkout,
// grouped by machine when more than one is known. After a space's name, the repo
// its first terminal is in now, only where unusual: branch, ahead/behind. Agent state lives in the agents list, not here. Click to
// switch, right-click for its menu, drag to reorder.

import { View, div, image, svg, PathBuilder } from "gpui-kit";
import { v_flex, h_flex, ScrollHandle } from "gpui-base";
import { spaces, machines, panes, agents, terminals, focused, setAgentOrder, nextCommand, run, openOverlay, exec, hc, theme, shared, setShared, watchFolder, window, layout } from "herdr";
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

// Where a space is now: its first terminal's live folder, else where it was made.
// `ps`: panes(), read once by the caller (each read copies every pane).
function place(s, ps) {
  const tabs = new Set((s.tabs ?? []).map((c) => c.id));
  return ps.find((p) => tabs.has(p.tab) && p.cwd)?.cwd || s.folder;
}
// Use the home shorthand on macOS and Linux, including remote spaces.
const displayPath = (path) => (path || "~").replace(/^\/(?:Users|home)\/[^/]+(?=\/|$)/, "~");
const RAIL_CELL = 32;
// A space's name and its git tail never shrink below this, so a short one ("api")
// stays readable instead of turning into an ellipsis next to a long branch.
const SIDE_MIN = 48;
const railCell = (el) => h_flex().flex_none().justify_center().child(el);
const where = (s, ps) => JSON.stringify([s.machine ?? null, place(s, ps)]);
const base = (path) => path.replace(/\/+$/, "").split("/").pop();
// A repo's name from its git folder: the folder holding .git, a bare repo's own
// name, or the folder holding a hidden bare repo (<project>/.bare).
const repoName = (common) => {
  if (common.endsWith("/.git")) return base(common.slice(0, -5));
  const own = base(common);
  return own === ".bare" ? base(common.slice(0, -own.length - 1)) : own.replace(/\.git$/, "");
};
// Changes made outside Herdr (an editor's save, a commit in another app): looked
// for this often, in repos the list shows, while the window is in front.
const FALLBACK = 60000;
// Places looked at together (two git runs each). All at once, a few hundred spaces
// run out of the app's open files (256 when started from the Dock on macOS) or
// past a machine core's 16 running execs, and those spaces wait for FALLBACK.
const AT_ONCE = 6;

// Both runs, finished: a place isn't done while one of its runs still holds a slot.
async function both(a, b) {
  const done = await Promise.allSettled([a, b]);
  const failed = done.find((d) => d.status === "rejected");
  if (failed) throw failed.reason;
  return done.map((d) => d.value);
}

// What a stored color name looks like on an avatar (the same in every mod
// that draws space avatars): one strong color per hue, light and dark alike.
const MARK = { ansi6: "#22a99a", ansi3: "#e3814f", ansi4: "#5b8def", ansi5: "#8b7cf6", ansi2: "#3fae6a", ansi1: "#d9649a" };

// Keep the whole leading emoji in the avatar (same rule in spaces and picker).
// Newer pictographs such as 🖥 may be drawn as emoji without VS16. A trailing
// selector, modifier or joiner can signal that we matched only part of a glyph.
const EMOJI = /^(?:[#*0-9]\uFE0F?\u20E3|\p{Regional_Indicator}{2}|(?:\p{Emoji_Presentation}|(?=[\u{1F000}-\u{1FFFF}])\p{Extended_Pictographic}|\p{Extended_Pictographic}(?=\uFE0F)|\p{Emoji_Modifier_Base}(?=\p{Emoji_Modifier}))\uFE0F?[\p{Emoji_Modifier}\u{E0020}-\u{E007F}]*(?:\u200D\p{Extended_Pictographic}\uFE0F?\p{Emoji_Modifier}?)*)(?![\p{Grapheme_Extend}\p{Emoji_Modifier}\u200D])/u;
function spaceAvatar(name) {
  return EMOJI.exec(name)?.[0] ?? ([...name][0]?.toUpperCase() ?? "?");
}

// A space speaks up only when something in it needs you.
export function glyph(status) {
  return status === "blocked" || status === "done" ? "●" : "·";
}

export function tone(t, status) {
  return t[status] ?? t.unknown;
}

export default class Spaces extends View {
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
    this.git = {}; // where() -> { name, branch, ahead, behind, repo, linked }, null: not a repo
    this.checked = {}; // where() -> when it was last looked at
    this.unsure = new Set(); // where()s git couldn't answer for (a machine away)
    this.pending = new Set(); // where()s to look at next
    this.busy = {}; // pane -> an agent working or a program in front of its shell
    this.ready = {}; // machine -> its layout was readable at the last look
    this.at = {}; // space -> its where() at the last look
    this.watching = new Map(); // local repos' pending folder watches
    // Spaces made while this runs wait (at most a moment) for their git, so a
    // worktree appears under its repo instead of jumping there.
    this.shown = new Set(spaces().map((s) => s.id));
    this.born = {};
    this.pressed = null;
    this.over = null;
    this.scroll = ScrollHandle.new(); // the list's position: the active space is brought into view through it
    this.activeAt = -1; // the active space's place among the list's children (headers and rows), -1 when not drawn
    this.machines = [];
    try {
      this.reconnecting = JSON.parse(localStorage.getItem("machines.reconnecting") ?? "{}");
      if (!this.reconnecting || typeof this.reconnecting !== "object" || Array.isArray(this.reconnecting)) this.reconnecting = {};
      for (const state of Object.values(this.reconnecting)) state.busy = false;
    } catch { this.reconnecting = {}; }
    try { this.folded = new Set(JSON.parse(localStorage.getItem("machines.folded") ?? "[]")); } catch { this.folded = new Set(); }
    this.refreshMachines(cx);
    cx.timer.every(15000, cx => this.refreshMachines(cx));
    // Refresh only when the refs could have changed (see `due`).
    cx.timer.every(250, (cx) => this.checkNew(cx));
  }

  checkNew(cx) {
    const now = Date.now();
    const sp = spaces();
    for (const s of sp) if (!this.shown.has(s.id)) this.born[s.id] ??= now;
    const due = this.due(now, sp, panes());
    if (due.size) this.refreshGit(due, cx);
    if (sp.some((s) => !this.shown.has(s.id)) || this.orderingDue(now)) cx.notify();
  }

  // Places whose git could have changed: new ones (a new space, a cd), where a
  // command or an agent's turn just ended (a checkout, a commit, edits), those on
  // a machine that is back, and repos in view whose fallback is due.
  due(now, sp, ps) {
    // Moved there: what it knew of that place may be old.
    const at = {};
    for (const s of sp) at[s.id] = where(s, ps);
    const keys = new Set(Object.values(at).filter((k) => JSON.parse(k)[1]));
    for (const k of Object.keys(this.git)) if (!keys.has(k)) {
      delete this.git[k];
      delete this.checked[k];
      this.unsure.delete(k);
    }
    const repos = new Set(Object.values(this.git).filter(Boolean).map((g) => g.repo));
    for (const [repo, pending] of this.watching) if (!repos.has(JSON.stringify([null, repo]))) {
      this.watching.delete(repo);
      pending.cancel();
    }
    const due = new Set([...keys].filter((k) => !(k in this.git)));
    for (const [id, k] of Object.entries(at)) if (this.at[id] && this.at[id] !== k && keys.has(k)) due.add(k);
    this.at = at;
    const spaceOf = {};
    for (const s of sp) for (const t of s.tabs ?? []) spaceOf[t.id] = s;
    const busy = {};
    for (const p of ps) {
      if (!p.terminal || !spaceOf[p.tab]) continue;
      busy[p.pane] = p.status === "working" || !(p.program?.shell || p.program?.agent);
      if (this.busy[p.pane] && !busy[p.pane]) this.sameRepo(at[spaceOf[p.tab].id], keys).forEach((k) => due.add(k));
    }
    this.busy = busy;
    for (const m of machines()) {
      const ready = m.layout === "ready";
      if (ready && this.ready[m.name] === false) for (const k of keys) if (JSON.parse(k)[0] === m.name) due.add(k);
      this.ready[m.name] = ready;
    }
    if (window().active) {
      for (const k of keys) {
        const asks = this.git[k] || this.unsure.has(k);
        if (asks && !this.folded.has(JSON.parse(k)[0]) && now - (this.checked[k] ?? 0) > FALLBACK) due.add(k);
      }
    }
    return due;
  }

  // `key` and the other places in its repo (a commit there moves their ahead/behind).
  sameRepo(key, keys) {
    const repo = this.git[key]?.repo;
    return [key, ...(repo ? [...keys].filter((k) => this.git[k]?.repo === repo) : [])];
  }

  refreshMachines(cx) {
    cx.spawn(async cx => {
      try { const r = await hc(["machine", "ls", "--json"]); if (r.code === 0) this.machines = (JSON.parse(r.stdout).machines ?? []).filter((m) => !m.temporary); } catch {}
      cx.notify();
    });
  }

  rebuilt(machine) {
    return machine?.state === "unreachable" && /^a different core answers there \("[^"]+"\)$/.test(machine.why ?? "");
  }

  reconnect(machine, cx) {
    const name = machine.name;
    if (this.reconnecting[name]?.busy) return;
    const state = this.reconnecting[name] ??= { machine, removed: false };
    state.busy = true;
    state.error = null;
    localStorage.setItem("machines.reconnecting", JSON.stringify(this.reconnecting));
    cx.notify();
    cx.spawn(async cx => {
      try {
        const ask = async args => {
          const r = await hc([...args, "--json"]);
          if (r.code !== 0) {
            let error;
            try { error = JSON.parse(r.stdout || r.stderr).error?.message; } catch {}
            throw new Error(error || r.stderr || r.stdout || "Couldn't connect.");
          }
        };
        if (!state.removed) {
          await ask(["machine", "rm", name]);
          state.removed = true;
          localStorage.setItem("machines.reconnecting", JSON.stringify(this.reconnecting));
        }
        const args = ["machine", "add"];
        if (machine.via) args.push("--via", machine.target);
        else args.push(machine.target);
        args.push("--name", name);
        if (machine.session) args.push("--session", machine.session);
        if (machine.temporary) args.push("--temp");
        await ask(args);
        this.folded.delete(name);
        localStorage.setItem("machines.folded", JSON.stringify([...this.folded]));
        delete this.reconnecting[name];
      } catch (e) {
        state.error = String(e.message ?? e);
        state.busy = false;
      }
      localStorage.setItem("machines.reconnecting", JSON.stringify(this.reconnecting));
      this.refreshMachines(cx);
      cx.notify();
    });
  }

  // One look at a time, each place once however often it was asked for meanwhile.
  refreshGit(keys, cx) {
    for (const k of keys) this.pending.add(k);
    if (this.refreshing) return;
    this.refreshing = true;
    cx.spawn(async (cx) => {
      while (this.pending.size) {
        const keys = [...this.pending];
        this.pending.clear();
        let next = 0;
        await Promise.all(Array.from({ length: Math.min(AT_ONCE, keys.length) }, async () => {
          while (next < keys.length) await this.check(keys[next++], cx);
        }));
      }
      this.refreshing = false;
      cx.notify();
    });
  }

  // One place's git: branch, ahead/behind, its repo.
  async check(key, cx) {
    const [on, cwd] = JSON.parse(key);
    this.checked[key] = Date.now();
    this.unsure.delete(key);
    try {
      // Ref-only reads avoid scanning the worktree or waking its index watch.
      // Two reads: a folder name may itself contain a newline.
      const [r, common] = await both(
        exec("git", ["rev-parse", "--path-format=absolute", "--show-toplevel"], { cwd, on }),
        exec("git", ["rev-parse", "--path-format=absolute", "--git-common-dir"], { cwd, on }),
      );
      if (r.code !== 0 || common.code !== 0) {
        // Only git's own "no" is remembered as no repo; anything else is asked again.
        if (!/not a git repository/i.test(r.code !== 0 ? r.stderr : common.stderr)) {
          this.unsure.add(key);
          this.git[key] ??= null;
        } else this.git[key] = null;
        return;
      }
      // The repo's own .git folder names it; a worktree's top differs from it.
      const top = r.stdout.replace(/\n$/, ""), repo = common.stdout.replace(/\n$/, "");
      const [branch, counts] = await both(
        exec("git", ["symbolic-ref", "-q", "HEAD"], { cwd, on }),
        exec("git", ["rev-list", "--left-right", "--count", "HEAD...@{upstream}"], { cwd, on }),
      );
      const name = repoName(repo);
      const [ahead, behind] = counts.code === 0 ? counts.stdout.trim().split(/\s+/).map(Number) : [0, 0];
      const info = { name, branch: branch.code === 0 ? branch.stdout.trim().replace(/^refs\/heads\//, "") : "(detached)", ahead, behind, repo: JSON.stringify([on, repo]), linked: repo !== `${top}/.git` };
      this.git[key] = info;
      if (!on) this.watch(repo, cx);
    } catch {
      // Couldn't ask (the machine is away): keep what it showed, look again later.
      this.git[key] ??= null;
      this.unsure.add(key);
    }
  }

  watch(repo, cx) {
    if (this.watching.has(repo)) return;
    const pending = watchFolder(repo);
    this.watching.set(repo, pending);
    cx.spawn(async (cx) => {
      let current = pending;
      try {
        for (;;) {
          await current;
          if (this.watching.get(repo) !== current) return;
          const mine = JSON.stringify([null, repo]);
          const keys = Object.keys(this.git).filter((k) => this.git[k]?.repo === mine);
          if (!keys.length) break;
          this.refreshGit(keys, cx);
          current = watchFolder(repo);
          this.watching.set(repo, current);
        }
      } catch {}
      if (this.watching.get(repo) === current) this.watching.delete(repo);
    });
  }

  menu(w) {
    // A popup is as tall as its items; height is only the most.
    openOverlay({ mod: "menu", kind: "popup", width: 200, height: 260, props: { tab: "space", target: { id: w.id } } });
  }

  orderingDue(now) {
    return this.ordering && now - this.ordering.at >= 1000
      && this.ordering.machines.every(name => machines().some(m => m.name === name && m.layout === "ready"));
  }

  // Spaces in order, each worktree space moved under its main checkout's.
  ordered() {
    const sp = spaces(), ps = panes();
    const ready = (w) => this.shown.has(w.id) || where(w, ps) in this.git || Date.now() - (this.born[w.id] ??= Date.now()) > 1500;
    for (const w of sp) if (!this.shown.has(w.id) && ready(w)) this.shown.add(w.id);
    const list = sp.map((w, i) => ({ w, i, g: this.git[where(w, ps)] ?? null }));
    const mains = new Set(list.filter((r) => r.g && !r.g.linked).map((r) => r.g.repo));
    const nested = (r) => r.g?.linked && mains.has(r.g.repo);
    const out = [];
    const placed = new Set(); // repos whose worktrees are listed (under the first of its spaces)
    for (const r of list) {
      if (nested(r)) continue;
      out.push({ ...r, tree: null });
      if (!r.g || r.g.linked || placed.has(r.g.repo)) continue;
      placed.add(r.g.repo);
      const kids = list.filter((k) => nested(k) && k.g.repo === r.g.repo);
      kids.forEach((k, n) => out.push({ ...k, tree: n === kids.length - 1 ? "└─" : "├─" }));
    }
    // Simulate the batch so later indexes include earlier moves. An attempted
    // write can lose a sync conflict: allow the echo to settle before retrying.
    const order = sp.map(w => w.id);
    const target = out.map(r => r.w.id);
    const key = JSON.stringify([order, target, machines()]);
    if (order.every((id, i) => id === target[i])) {
      this.ordering = null;
    } else if (this.ordering?.key !== key || this.orderingDue(Date.now())) {
      const moved = new Set();
      this.ordering = { key, at: Date.now(), machines: [] };
      for (let i = 0; i < out.length; i++) {
        const from = order.indexOf(out[i].w.id);
        if (from === i) continue;
        run("space.move", { id: out[i].w.id, index: i + 1 });
        moved.add(out[i].w.machine ?? null);
        order.splice(i, 0, order.splice(from, 1)[0]);
      }
      this.ordering.machines = [...moved];
    }
    return out.filter(r => this.shown.has(r.w.id));
  }

  // The rows, under a header per machine once one isn't this computer.
  grouped(t, collapsed) {
    const rows = this.ordered();
    const draw = (r) => [collapsed ? this.compact(r, t) : this.row(r, t),
      ...this.agentRows(r.w, t, collapsed)];
    // Where the active space's row lands among the children this returns: the list scrolls by its direct
    // children, and machine headers, login notes and loading rows count too.
    this.activeAt = -1;
    let before = 0;
    const remote = [...new Set([...rows.map(r => r.w.machine).filter(Boolean), ...this.machines.map(m => m.name), ...Object.keys(this.reconnecting)])].sort();
    const loading = m => {
      const layout = machines().find(k => k.name === m)?.layout;
      return layout === "loading" || (!layout && this.machines.some(k => k.name === m && k.state === "connected"))
        || spaces().some(s => (s.machine ?? null) === m && !this.shown.has(s.id));
    };
    const loadingRow = m => h_flex().id(`machine-loading-${m ?? "local"}`).h(28).flex_none().px(collapsed ? 0 : 8).items_center().when(collapsed, el => el.justify_center()).text_size(12).text_color(t.dim).child(collapsed ? "…" : "Loading…");
    if (!remote.length) {
      if (loading(null) && !rows.length) return [loadingRow(null)];
      const items = [];
      for (const row of rows) {
        if (row.w.active) this.activeAt = items.length;
        items.push(...draw(row));
      }
      return items;
    }
    const machineNames = [null, ...remote];
    return machineNames.flatMap((m) => {
      const mine = rows.filter((r) => (r.w.machine ?? null) === m);
      const repair = this.reconnecting[m];
      const machine = this.machines.find(k => k.name === m) ?? repair?.machine;
      const connected = !m || machine?.state === "connected";
      const rebuilt = this.rebuilt(machine) || !!repair;
      const login = machine?.state === "needs_login" ? `hc machine login ${m}` : null;
      const folded = this.folded.has(m);
      const icon = svg(`mods/workspace-chrome/${m ? "server" : "monitor"}.svg`).size(13).flex_none();
      const badge = div().absolute().right(-3).bottom(-2).size(6).rounded(3).border_1().border_color(t.chrome).bg(connected ? t.ansi2 : t.dim);
      const head = h_flex().id(`machine-${m ?? "local"}`).h(26).flex_none().px(collapsed ? 0 : 8).gap(7).items_center().text_size(11).text_color(t.dim)
        .when(collapsed, el => el.mt(4).w(RAIL_CELL).justify_center().rounded(6).tooltip(login ? `${m} needs a login: run ${login}. Click for Copy.` : m ? `${m} · ${connected ? "connected" : (machine?.state ?? "asleep").replace(/_/g, " ")}` : "This computer"))
        .cursor_pointer().hover(s => s.bg(t.hover))
        .on_click((_e, cx) => {
          if (collapsed && login) { run("app.settings", { section: "machines" }); return; }
          folded ? this.folded.delete(m) : this.folded.add(m);
          localStorage.setItem("machines.folded", JSON.stringify([...this.folded]));
          cx.notify();
        })
        .when(machine?.keeps_running_after_logout === false, el => el.child(div().id(`machine-logout-${m}`)
          .flex_none().text_color(t.blocked).tooltip("Agents stop when you disconnect. Click for the fix.")
          .on_click((_e, cx) => { cx.stop_propagation(); openOverlay({ mod: "machine-add", kind: "dialog", width: 560 }); }).child("⚠")))
        .when(!collapsed, el => el.child(icon))
        .when(collapsed, el => el.child(div().relative().flex_none().child(icon).when(Boolean(m), el => el.child(badge))))
        .when(!collapsed, el => el.child(div().flex_1().truncate().child(m ?? "This computer"))
          .when(!connected && !rebuilt && !login, el => el.child(div().flex_none().child((machine?.state ?? "asleep").replace(/_/g, " "))))
          .when(rebuilt, el => el.child(h_flex().flex_none().gap(3).items_center()
            .child(div().max_w(140).truncate().child(repair?.error || "rebuilt ·"))
            .child(div().id(`machine-connect-${m}`).text_color(repair?.error ? t.blocked : t.muted)
              .hover(s => s.text_color(t.foreground))
              .tooltip(repair?.error || "This machine was rebuilt or replaced. Click to connect to the new one.")
              .on_click((_e, cx) => { cx.stop_propagation(); this.reconnect(machine, cx); })
              .child(repair?.busy ? "Connecting…" : "Connect"))))
          .when(connected, el => el.child(div().id(`machine-add-${m ?? "local"}`).flex_none().px(4).rounded(4).hover(s => s.bg(t.hover).text_color(t.foreground))
            .on_click((_e, cx) => { cx.stop_propagation(); run("space.new", { machine: m ?? "" }); }).child("+")))
          .child(div().size(6).rounded(3).flex_none().bg(connected ? t.ansi2 : t.dim))
          .child(svg(`mods/workspace-chrome/chevron-${folded ? "right" : "down"}.svg`).size(11).flex_none()));
      const empty = h_flex().id(`machine-new-${m ?? "local"}`).h(28).flex_none().px(collapsed ? 0 : 8).gap(7).items_center().rounded(7)
        .text_size(12).text_color(t.dim).hover(s => s.bg(t.hover).text_color(t.foreground))
        .on_click(() => run("space.new", { machine: m ?? "" }))
        .when(collapsed, el => el.w(RAIL_CELL).rounded(6).justify_center().tooltip(`New space on ${m ?? "this computer"}`)
          .child(h_flex().size(18).rounded(5).border_1().border_color(t.dim).items_center().justify_center()
            .child(svg("mods/workspace-chrome/plus.svg").size(10))))
        .when(!collapsed, el => el.child(svg("mods/workspace-chrome/plus.svg").size(12)).child("New space there"));
      if (!collapsed && rebuilt) { before += 1; return [head]; }
      const cell = collapsed ? railCell : (el) => el;
      const guidance = !collapsed && login ? [v_flex().px(8).pb(6).gap(3).flex_none()
        .child(div().text_size(11).text_color(t.blocked).child("needs a login: run"))
        .child(h_flex().gap(5).items_center()
          .child(div().flex_1().min_w(0).truncate().tooltip(login).text_size(11).text_color(t.muted).child(login))
          .child(div().id(`machine-login-copy-${m}`).flex_none().px(5).py(2).rounded(4)
            .text_size(11).text_color(t.foreground).bg(t.raised).cursor_pointer().hover(s => s.bg(t.hover))
            .on_click((_e, cx) => { cx.stop_propagation(); cx.write_to_clipboard(login); this.copiedLogin = login; cx.notify(); })
            .child(this.copiedLogin === login ? "Copied" : "Copy")))] : [];
      const items = [cell(head), ...guidance];
      if (!folded && mine.length) {
        for (const row of mine) {
          if (row.w.active) this.activeAt = before + items.length;
          items.push(...draw(row));
        }
      } else if (!folded) items.push(loading(m) ? loadingRow(m) : cell(empty));
      before += items.length;
      return items;
    });
  }

  // Keep the agent number aligned with the navigation order and the visible rows.
  prepareAgents(rows) {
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
    this.agentList = rows.flatMap(r => available.filter(a => a.space === r.w.id));
    this.agentLabels = new Map(this.agentList.map(a => [a.address, label(a)]));
    this.agentTerminals = terminals();
    this.agentStatuses = new Map(available.map(a => [a.address, a.status]));
    this.visibleAgents = this.agentList.map(a => a.pane);
    setAgentOrder(this.agentList.map(a => a.address));
  }

  agentRows(space, t, collapsed) {
    const color = status => status === "working" ? t.ansi3 : status === "done" ? t.ansi4 : "#ffffff";
    const isCodex = program => program?.key?.toLowerCase() === "codex" || program?.name?.toLowerCase() === "codex";
    const icon = (program, size) => isCodex(program) ? image("mods/spaces-agents/codex.svg").w(size).h(size).flex_none()
      : !program?.icon ? null
      : program.tint ? svg(program.icon).size(size).flex_none().text_color(t.foreground) : image(program.icon).w(size).h(size).flex_none();
    const tree = (address, lines = []) => {
      const kids = this.agentTerminals.filter(k => k.parent === address && k.state === "live");
      return kids.flatMap((k, i) => [{ terminal: k, lines: [...lines, i === kids.length - 1 ? "└" : "├"] }, ...tree(k.address, [...lines, i === kids.length - 1 ? "" : "│"])]);
    };
    return this.agentList.filter(a => a.space === space.id).flatMap(a => {
      const index = this.agentList.indexOf(a) + 1;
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

  // Only what's unusual, after the name: "herdr \u00b7 spike \u21912 \u21931". The repo or
  // branch goes when the name already says it (a worktree is named after its branch),
  // and master/main go: nearly every space is on one. When the row is full, it
  // and the name both start from their text's width and give way in proportion.
  gitTail(g, tree, name, t) {
    const raw = g.branch ?? "detached";
    const fullName = name.toLowerCase();
    const emoji = EMOJI.exec(name)?.[0];
    const label = emoji ? name.slice(emoji.length).trim().toLowerCase() : fullName;
    const same = (a) => {
      const text = a.toLowerCase();
      return text === fullName || text === label;
    };
    const branch = same(raw) || raw === "master" || raw === "main" ? "" : raw;
    const repo = tree || same(g.name) ? "" : g.name;
    const where = [repo, branch].filter(Boolean).join(" \u00b7 ");
    return h_flex()
      .flex_auto()
      .min_w(where ? SIDE_MIN : 0)
      .gap(5)
      .justify_end()
      .items_center()
      .text_size(11.5)
      .text_color(t.dim)
      .when(Boolean(where), (el) => el.child(div().min_w(0).truncate().child(where)))
      .when(g.ahead > 0, (el) => el.child(div().flex_none().text_color(t.ansi2).child(`\u2191${g.ahead}`)))
      .when(g.behind > 0, (el) => el.child(div().flex_none().text_color(t.ansi1).child(`\u2193${g.behind}`)));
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

  // The pieces of wire beside row `i` (-1: the header above the list).
  wirePieces(wires, i, t) {
    const now = Date.now(), left = WIDTH - GUTTER, high = i < 0 ? 31 : 30;
    const pieces = wires.filter(w => w.row >= i).flatMap(({ address, wire, row, lane }) => {
      const share = (reach(wire, now) - FLOOR_MS) / wire.len * (row + 2) - (i + 1);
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

  row({ w, i, g, tree }, t) {
    const on = w.active;
    const fromIndex = this.pressed === null ? -1 : spaces().findIndex(s => s.id === this.pressed);
    const path = displayPath(place(w, panes()));
    return v_flex()
      .relative()
      .id(`space-${w.id}`)
      .px(8)
      .min_h(30)
      .py(5)
      .flex_none()
      .justify_center()
      .rounded(8)
      .when(on, (el) => el.bg(t.raised).child(div().absolute().left(0).top(6).bottom(6).w(3).rounded(2).bg(t.accent)))
      .when(!on, (el) => el.hover((s) => s.bg(t.hover)))
      .when(this.pressed === w.id && this.over !== w.id, (el) => el.opacity(0.5))
      .when(this.pressed !== null && this.over === w.id && this.pressed !== w.id, (el) => el.child(
        div().absolute().left(0).right(0).h(2).bg(t.accent)
          .when(fromIndex < i, line => line.bottom(0))
          .when(fromIndex > i, line => line.top(0)),
      ))
      .on_mouse_down("left", () => {
        this.pressed = w.id;
        this.over = w.id;
      })
      .on_mouse_move((_e, cx) => {
        const source = spaces().find(s => s.id === this.pressed);
        const over = source && (source.machine ?? null) === (w.machine ?? null) ? w.id : null;
        if (this.pressed !== null && this.over !== over) {
          this.over = over;
          cx.notify();
        }
      })
      .on_mouse_up("left", (_e, cx) => {
        const from = this.pressed;
        const over = this.over;
        this.pressed = null;
        this.over = null;
        if (from !== null && over === w.id && from !== w.id) {
          const index = spaces().findIndex(s => s.id === w.id);
          if (index !== -1) run("space.move", { id: from, index: index + 1 });
        } else if (from === w.id) run("space.select", { id: w.id });
        cx.notify();
      })
      .on_mouse_down("right", () => this.menu(w))
      .child(
        h_flex()
          .gap(6)
          .items_center()
          // The shown space gets an accent arrow; others keep its width so names stay aligned.
          .child(div().w(12).flex_none().text_size(13).text_color(t.accent).child(on ? "▶" : ""))
          .child(div().flex_1().min_w(0).text_color(on ? t.foreground : t.muted).when(on, el => el.font_bold()).tooltip(path).child(path)),
      );
  }

  compact({ w, i }, t) {
    return railCell(h_flex()
      .id(`space-${w.id}`)
      .relative()
      .w(RAIL_CELL)
      .h(26)
      .rounded(6)
      .justify_center()
      .items_center()
      .when(w.active, (el) => el.bg(t.selected).child(div().absolute().left(0).top(5).bottom(5).w(3).rounded(2).bg(t.accent)))
      .when(!w.active, (el) => el.hover((s) => s.bg(t.hover)))
      .on_click(() => run("space.select", { id: w.id }))
      .child(div().text_color(w.active ? t.foreground : t.muted).child(String(i + 1)))
      .child(div().absolute().right(5).text_color(tone(t, w.status)).child(glyph(w.status))));
  }

  render() {
    const t = theme();
    const collapsed = narrow();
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
    this.prepareAgents(this.ordered());
    this.rowAgent.clear();
    const rows = this.grouped(t, collapsed);
    const wires = this.plugIn(rows, collapsed);
    const list = collapsed ? rows : rows.map((el, i) => div().relative().flex_none().w_full().child(el).child(this.wirePieces(wires, i, t)));
    // Bring the active space into view when it, or its place in the list, changes; a row already in view stays put.
    const active = sp.find(p => p.active)?.id;
    if (active !== this.revealed || this.activeAt !== this.revealedAt) {
      this.revealed = active;
      this.revealedAt = this.activeAt;
      if (this.activeAt >= 0) this.scroll.scroll_to_item(this.activeAt);
    }
    return v_flex().size_full().min_h(0).bg(t.chrome).text_size(13)
      .child(h_flex().relative().h(31).flex_none().pl(16).pr(GUTTER + 2).items_center().justify_between().text_size(11.5).text_color(t.dim)
        .when(collapsed, el => el.pl(0).pr(0).justify_center())
        .when(!collapsed, el => el.child("Spaces"))
        .child(div().id("space-new").size(26).flex_none().flex().items_center().justify_center().rounded(6).hover(s => s.bg(t.hover).text_color(t.foreground))
          .on_click(() => run("space.new")).child(svg("mods/workspace-chrome/plus.svg").size(14)))
        .when(!collapsed, el => el.child(this.wirePieces(wires, -1, t))))
      .child(v_flex().flex_1().min_h(0).px(collapsed ? 0 : 8).when(!collapsed, el => el.pr(GUTTER)).pb(14).overflow_y_scroll().track_scroll(this.scroll)
        // A block above (another mod's) growing, or the window resizing, shrinks this list and can push the active space out.
        .on_size_change((_size, cx) => { if (this.activeAt >= 0) { this.scroll.scroll_to_item(this.activeAt); cx.notify(); } })
        .on_mouse_up("left", (_e, cx) => { this.pressed = null; cx.notify(); })
        .children(list)
        .children(collapsed ? [] : this.sessionRows(t)));
  }

  // Tabs put away with Command H (tab.settle): still running, hidden from the tab bar.
  sessionRows(t) {
    const settled = spaces().flatMap(s => (s.tabs ?? []).filter(tab => tab.settled && !tab.active).map(tab => ({ s, tab })));
    if (!settled.length) return [];
    const head = h_flex().h(31).mt(8).px(8).items_center().text_size(11.5).text_color(t.dim).flex_none().child("Sessions");
    return [head, ...settled.map(({ s, tab }) => {
      const pane = panes().find(p => p.tab === tab.id);
      const name = tab.named ? tab.name : pane?.program?.name ?? "Terminal";
      return h_flex().id(`session-${tab.id}`).h(30).flex_none().px(8).gap(9).items_center().rounded(8)
        .cursor_pointer().hover(el => el.bg(t.hover))
        .on_click(() => { run("tab.unsettle", { id: tab.id }); run("space.select", { id: s.id }); run("tab.select", { id: tab.id }); })
        .child(div().flex_1().min_w(0).truncate().text_color(t.muted).child(name))
        .child(div().flex_none().max_w(110).truncate().text_size(11.5).text_color(t.dim).child(s.name))
        .when(tab.status === "working", el => el.child(svg("mods/workspace-chrome/spinner.svg").size(12).flex_none().text_color(t.working).spin(900)))
        .when(tab.status === "blocked" || tab.status === "done", el => el.child(div().size(6).rounded(3).flex_none().bg(t[tab.status])));
    })];
  }
}
