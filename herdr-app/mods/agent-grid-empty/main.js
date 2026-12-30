import { View, div } from "gpui-kit";
import { props, theme } from "herdr";

export default class EmptySlot extends View {
  render() {
    return div().size_full().flex().items_center().justify_center()
      .text_size(32).text_color(theme().muted).child(String(props()?.number ?? ""));
  }
}
