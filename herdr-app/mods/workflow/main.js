import { View, div } from "gpui-kit";
import { nextCommand, run, home, focused, panes, exec, spaces, machines, readTextFile, writeTextFile, notify } from "herdr";
// Let fullscreen Codex redraw on resize. Keep one status row above INSERT
// so the prompt shares Claude's baseline even in a narrow quadrant.
const codexArgs = ["codex", "-c", 'tui.status_line=["context-remaining","weekly-limit"]'];
const closedTabs = [];

function rememberTab(tabId, pane) {
  const space = spaces().find(s => (s.tabs ?? []).some(t => t.id === tabId));
  const tab = space?.tabs.find(t => t.id === tabId);
  if (!space || !tab) return;
  const program = pane?.program;
  const argv = program?.key === "codex" ? codexArgs : program && !program.shell && program.key !== "agent"
    ? [program.key === "program" ? program.name : program.key]
    : undefined;
  closedTabs.push({ space: space.id, index: tab.index, name: tab.named ? tab.name : undefined, folder: pane?.cwd || undefined, argv });
  if (closedTabs.length > 20) closedTabs.shift();
}

function reopenTab() {
  const entry = closedTabs.pop();
  if (!entry) return;
  const spaceExists = spaces().some(s => s.id === entry.space);
  run("tab.new", { name: entry.name, space: spaceExists ? entry.space : undefined, folder: entry.folder, argv: entry.argv });
  if (spaceExists) run("tab.move", { index: entry.index });
}
import { goFolder } from "./locations.js";
// Agents start in the home folder, not in the folder of the shown pane.
const agentFolder = () => spaces().find(s => s.active)?.machine ? undefined : home();

const localSpace = folder => spaces().find(s => !s.machine && s.folder?.replace(/\/+$/, "") === folder);
// The Neovim that stays open in ~/funny: the first one in that space.
const funnyVim = () => {
  const tabs = new Set((localSpace(home() + "/funny")?.tabs ?? []).map(t => t.id));
  return panes().find(p => tabs.has(p.tab) && p.program?.key === "nvim");
};
function openFunny(focus) {
  const folder = home() + "/funny", space = localSpace(folder);
  if (space) {
    run("tab.new", { space: space.id, folder, argv: ["nvim"], focus });
    if (focus) run("space.select", { id: space.id });
  }
  else run("space.new", { folder, machine: "", argv: ["nvim"], focus });
}

export default class Workflow extends View {
  init(_props, cx) {
    this.missing = 0; // checks in a row without the ~/funny Neovim
    this.tries = 0;   // starts since it was last seen: stop after 3, so a broken Neovim can't fill the tab bar
    cx.timer.every(2000, () => this.keepSpaces());
    cx.spawn(async cx => { for (;;) {
      const c = await nextCommand();
      const roots = { notes: "/Documents/notes", projects: "", stormyseas: "/stormyseas", movies: "/Movies", config: "/.config", home: "", downloads: "/Downloads" };
      if (Object.prototype.hasOwnProperty.call(roots, c)) goFolder(home() + roots[c]);
      else if (c === "location") cx.spawn(async () => this.openLocation());
      else if (c === "location-finished") cx.spawn(async () => this.finishLocation());
      else if (c === "yazi") run("tab.new", { name: "yazi", argv: ["yazi"], folder: focused()?.cwd || undefined });
      else if (c === "vim") run("tab.new", { argv: ["nvim"], folder: focused()?.cwd || undefined });
      else if (c === "funny") {
        const vim = funnyVim();
        if (vim) run("pane.focus", { pane: vim.pane });
        else { this.missing = -5; openFunny(true); }
      }
      else if (c === "github") cx.spawn(async () => this.openGithub());
      else if (c === "git") run("tab.new", { name: "git", argv: ["lazygit"] });
      else if (c === "next-pane") {
        const current = focused();
        if (current?.pane) {
          const tabPanes = panes().filter(p => p.tab === current.tab);
          const index = tabPanes.findIndex(p => p.pane === current.pane);
          if (index >= 0 && tabPanes.length > 1) run("pane.focus", { pane: tabPanes[(index + 1) % tabPanes.length].pane });
        }
      }
      else if (c === "close-pane") {
        // An agent in the grid (mods/agent-grid) has no pane of its own: close its tab pane.
        const at = focused();
        const current = at?.pane ? at : panes().find(p => at?.terminal && p.terminal === at.terminal);
        if (current?.pane && current.tab) {
          const tabPanes = panes().filter(p => p.tab === current.tab);
          if (tabPanes.some(p => p.pane === current.pane)) {
            if (tabPanes.length === 1) {
              rememberTab(current.tab, tabPanes[0]);
              run("tab.close", { id: current.tab, ...(at.pane ? {} : { confirmed: true }) });
            }
            else run("pane.close", { pane: current.pane });
          }
        }
      }
      else if (c === "reopen-tab") reopenTab();
      else if (c === "last-space") {
        // Like tmux switch-client -l: go back to the space shown before this one.
        if (this.lastSpace && spaces().some(s => s.id === this.lastSpace)) run("space.select", { id: this.lastSpace });
      }
      else if (c === "settle") { const tab = focused()?.tab; if (tab) run("tab.settle", { id: tab }); }
      else if (c === "codex") run("tab.new", { argv: codexArgs, folder: agentFolder() });
      else if (c === "codex-split") run("terminal.open", { place: "right", argv: codexArgs, folder: agentFolder() });
      else if (c === "claude") run("tab.new", { argv: ["claude"], folder: agentFolder() });
      else if (c === "scripts") run("tab.new", { name: "scripts", argv: ["bash", home() + "/.config/scripts/script-picker.sh", focused()?.cwd || home()] });
      else if (c === "typst") run("tab.new", { name: "typst", argv: ["bash", home() + "/.config/scripts/typst-preview-picker.sh", focused()?.cwd || home()] });
      else if (c === "links") run("tab.new", { argv: ["bash", home() + "/.config/scripts/links-picker.sh"] });
      else if (c === "pdf") run("tab.new", { name: "pdf", argv: ["bash", home() + "/.config/scripts/open-pdf.sh"] });
      else if (c === "pi") run("tab.new", { name: "pi", argv: ["pi"], folder: agentFolder() });
      cx.notify();
    }});
  }
  // Keep the home space first and a Neovim open in ~/funny.
  keepSpaces() {
    if (machines().find(m => m.name === null)?.layout !== "ready") return;
    const homeSpace = localSpace(home());
    if (!homeSpace) { run("space.new", { folder: home(), machine: "", focus: false }); return; }
    if (spaces()[0]?.id !== homeSpace.id) run("space.move", { id: homeSpace.id, index: 1 });
    if (funnyVim()) { this.missing = 0; this.tries = 0; }
    else if (++this.missing >= 2 && this.tries < 3) {
      this.missing = -5; // give it time to start
      this.tries++;
      openFunny(false);
    }
  }

  async openGithub() {
    const space = spaces().find(s => s.active);
    if (!space) return;
    const tabs = new Set((space.tabs ?? []).map(t => t.id));
    const cwd = panes().find(p => tabs.has(p.tab) && p.cwd)?.cwd || space.folder || undefined;
    try {
      const result = await exec("git", ["remote", "-v"], { cwd, on: space.machine });
      if (result.code !== 0) return;
      const remotes = result.stdout.split("\n").map(line => line.match(/^(\S+)\s+(\S+)\s+\(fetch\)$/)).filter(Boolean);
      remotes.sort((a, b) => (a[1] === "origin" ? -1 : 0) - (b[1] === "origin" ? -1 : 0));
      for (const remote of remotes) {
        const match = remote[2].match(/^(?:https?:\/\/(?:[^@/]+@)?github\.com\/|ssh:\/\/(?:[^@/]+@)?github\.com(?::22)?\/|(?:[^@/]+@)?github\.com:)([^/\s]+\/[^/\s]+?)(?:\.git)?\/?$/i);
        if (!match) continue;
        await exec("open", ["-b", "dev.sylvan.Hemium", `https://github.com/${match[1]}`]);
        return;
      }
    } catch {}
  }

  async openLocation() {
    if (this.locationLoading) return;
    this.locationLoading = true;
    try {
      const all = spaces();
      const machine = all.find(s => s.active)?.machine ?? null;
      if (this.location && all.some(s => (s.tabs ?? []).some(t => t.name === this.location.name && !this.location.before.includes(t.id)))) return;
      let local = all.filter(s => !s.machine);
      if (!local.length) {
        run("space.new", { folder: home(), machine: "" });
        local = spaces().filter(s => !s.machine);
      }
      const space = local.find(s => s.active) ?? local[0];
      if (!space) return;
      const token = `${Date.now()}-${Math.floor(Math.random() * 1000000)}`;
      const path = `/tmp/herdr-space-picker-${token}`;
      const name = "Choose space";
      const before = (space.tabs ?? []).map(t => t.id);
      const listPath = machine ? `${path}.list` : null;
      if (machine) {
        const result = await exec("/bin/sh", ["-c", 'printf "%s\\n" "$HOME/.config"; for d in "$HOME" "$HOME/Documents" "$HOME/Movies"; do if [ -d "$d" ]; then find "$d" -mindepth 1 -maxdepth 1 -type d ! -name ".*" -print || exit; fi; done'], { on: machine });
        if (result.code !== 0) throw new Error(result.stderr || "Could not list folders.");
        await writeTextFile(listPath, result.stdout, null);
      }
      this.location = { path, listPath, name, before, space: space.id, machine };
      run("tab.new", { space: space.id, folder: home(), name,
        argv: ["/bin/bash", home() + "/.config/scripts/herdr-space-picker.sh", path, ...(listPath ? [listPath] : [])] });
    } catch (error) {
      notify({ title: "Could not open folder picker", body: String(error) });
    } finally { this.locationLoading = false; }
  }

  async finishLocation() {
    const picker = this.location;
    if (!picker) return;
    const selected = await readTextFile(picker.path);
    if (selected === null || picker !== this.location) return;
    const all = spaces();
    const tab = all.find(s => s.id === picker.space)?.tabs?.find(t => t.name === picker.name && !picker.before.includes(t.id));
    if (tab && selected) {
      const folder = (picker.machine ? selected : home() + "/" + selected).replace(/\/+$/, "") || "/";
      // fd can spell a path with different case on a case-insensitive volume.
      const candidates = all.filter(s => s.machine === picker.machine && s.folder && s.folder.toLowerCase().replace(/\/+$/, "") === folder.toLowerCase());
      let existing = candidates.find(s => s.folder.replace(/\/+$/, "") === folder);
      if (!existing && candidates.length) {
        const result = await exec("/bin/bash", ["-c", 'for p in "${@:2}"; do if [[ "$1" -ef "$p" ]]; then printf "%s" "$p"; break; fi; done', "picker", folder, ...candidates.map(s => s.folder)], { on: picker.machine });
        existing = candidates.find(s => s.folder === result.stdout);
      }
      if (existing) run("space.select", { id: existing.id });
      else run("space.new", { folder, machine: picker.machine ?? "" });
    }
    if (tab) run("tab.close", { id: tab.id, confirmed: true });
    this.location = null;
    try { await exec("/bin/rm", ["--", picker.path, ...(picker.listPath ? [picker.listPath] : [])]); } catch {}
  }

  render() {
    // Remember the space shown before the current one, for last-space.
    const active = spaces().find(s => s.active)?.id;
    if (active && active !== this.currentSpace) {
      if (this.currentSpace) this.lastSpace = this.currentSpace;
      this.currentSpace = active;
    }
    return div().h(1);
  }
}
