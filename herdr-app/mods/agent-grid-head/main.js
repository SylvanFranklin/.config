// The line above an agent in the grid: its number (command 1 to 4),
// its space, its title and its status.
// Click it to give the agent the keyboard. Props: { terminal, number }.

import { View, div, svg } from "gpui-kit";
import { h_flex } from "gpui-base";
import { agents, focused, panes, props, run, theme } from "herdr";

export default class AgentGridHead extends View {
  render() {
    const t = theme(), { terminal, number } = props() ?? {};
    const pane = panes().find((p) => p.terminal === terminal);
    // A new agent reports no status for a moment.
    const a = agents().find((x) => x.address === terminal) ?? (pane && { space_name: "new", title: pane.title, program: pane.program });
    if (!a) return div().size_full().bg(t.chrome);
    const on = focused()?.terminal === terminal;
    return h_flex().id(`grid-head-${terminal}`).size_full().px(10).gap(10).items_center()
      .bg(on ? t.raised : t.chrome).text_size(22).text_color(on ? t.foreground : t.muted)
      .on_click(() => run("pane.focus", { terminal }))
      .child(div().flex_none().max_w(220).truncate().when(on, (el) => el.text_color(t.accent)).child(number ? `${number}:${a.space_name}` : a.space_name))
      .child(div().flex_1().min_w(0).truncate().text_color(t.dim).child(a.title || a.program?.name || ""))
      .when(a.status === "working", (el) => el.child(svg("mods/workspace-chrome/spinner.svg").size(12).flex_none().text_color(t.working).spin(900)))
      .when(a.status === "blocked" || a.status === "done", (el) => el.child(div().size(8).flex_none().rounded(4).bg(t[a.status])));
  }
}
