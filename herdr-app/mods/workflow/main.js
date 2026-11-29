import { View, div } from "gpui-kit";
import { nextCommand, run, home, focused, panes, exec, spaces, readTextFile } from "herdr";
import { goFolder } from "./locations.js";
export default class Workflow extends View {
  init(_props, cx) {
    cx.spawn(async cx => { for (;;) {
      const c = await nextCommand();
      const roots = { notes: "/Documents/notes", projects: "/Documents/projects", stormyseas: "/Documents/projects/StormySeas", movies: "/Movies", config: "/.config", home: "", downloads: "/Downloads" };
      if (Object.prototype.hasOwnProperty.call(roots, c)) goFolder(home() + roots[c]);
      else if (c === "location") this.openLocation();
      else if (c === "location-finished") cx.spawn(async () => this.finishLocation());
      else if (c === "yazi") run("tab.new", { name: "yazi", argv: ["yazi"] });
      else if (c === "git") run("tab.new", { name: "git", argv: ["lazygit"] });
      else if (c === "close-pane") {
        const current = focused();
        if (current?.pane && current.tab) {
          const tabPanes = panes().filter(p => p.tab === current.tab);
          if (tabPanes.some(p => p.pane === current.pane)) {
            if (tabPanes.length === 1) run("tab.close", { id: current.tab });
            else run("pane.close", { pane: current.pane });
          }
        }
      }
      else if (c === "codex") run("tab.new", { argv: ["codex", "--no-alt-screen"] });
      else if (c === "codex-split") run("pane.split", { direction: "right", argv: ["codex", "--no-alt-screen"] });
      else if (c === "claude") run("tab.new", { argv: ["claude"] });
      else if (c === "scripts") run("tab.new", { name: "scripts", argv: ["bash", home() + "/.config/scripts/script-picker.sh", focused()?.cwd || home()] });
      else if (c === "typst") run("tab.new", { name: "typst", argv: ["bash", home() + "/.config/scripts/typst-preview-picker.sh", focused()?.cwd || home()] });
      else if (c === "links") run("tab.new", { argv: ["bash", home() + "/.config/scripts/links-picker.sh"] });
      else if (c === "pdf") run("tab.new", { name: "pdf", argv: ["bash", home() + "/.config/scripts/open-pdf.sh"] });
      cx.notify();
    }});
  }
  openLocation() {
    const all = spaces();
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
    this.location = { path, name, before, space: space.id };
    run("tab.new", { space: space.id, folder: home(), name,
      argv: ["/bin/bash", home() + "/.config/scripts/herdr-space-picker.sh", path] });
  }

  async finishLocation() {
    const picker = this.location;
    if (!picker) return;
    const selected = await readTextFile(picker.path);
    if (selected === null || picker !== this.location) return;
    const all = spaces();
    const tab = all.find(s => s.id === picker.space)?.tabs?.find(t => t.name === picker.name && !picker.before.includes(t.id));
    if (tab && selected) {
      const folder = home() + "/" + selected.replace(/\/+$/, "");
      // fd can spell a path with different case on a case-insensitive volume.
      const candidates = all.filter(s => !s.machine && s.folder && s.folder.toLowerCase().replace(/\/+$/, "") === folder.toLowerCase());
      let existing = candidates.find(s => s.folder.replace(/\/+$/, "") === folder);
      if (!existing && candidates.length) {
        const result = await exec("/bin/bash", ["-c", 'for p in "${@:2}"; do if [[ "$1" -ef "$p" ]]; then printf "%s" "$p"; break; fi; done', "picker", folder, ...candidates.map(s => s.folder)]);
        existing = candidates.find(s => s.folder === result.stdout);
      }
      if (existing) run("space.select", { id: existing.id });
      else run("space.new", { folder, machine: "" });
    }
    if (tab) run("tab.close", { id: tab.id, confirmed: true });
    this.location = null;
    try { await exec("/bin/rm", ["--", picker.path]); } catch {}
  }

  render() { return div().h(1); }
}
