import { View, div, image } from "gpui-kit";
import { agents, run, window } from "herdr";

// The two transitions are registered in reverse order, so reversing midway
// keeps the same pose when the last unreviewed agent is opened.
const transitionMs = 800;
const urgency = { blocked: 2, done: 1 };
function positionAt(view, now) {
  const progress = Math.min(1, Math.max(0, (now - view.changedAt) / transitionMs));
  return view.startPosition + (view.target - view.startPosition) * progress;
}
// The agent that needs the person most: blocked before done, then the latest change.
function neediestAgent() {
  return agents()
    .filter(a => urgency[a.status])
    .sort((a, b) => urgency[b.status] - urgency[a.status] || b.seq - a.seq)[0] ?? null;
}
export default class BorderCollie extends View {
  init(_props, cx) {
    this.startPosition = 0;
    this.target = 0;
    this.changedAt = Date.now();
    cx.timer.every(135, (next) => { if (window()?.visible) next.notify(); });
  }
  render() {
    const now = Date.now();
    const target = agents().some(a => a.status === "done") ? 1 : 0;
    if (target !== this.target) {
      this.startPosition = positionAt(this, now);
      this.target = target;
      this.changedAt = now;
    }
    const position = positionAt(this, now);
    let clip, frame;
    if (position <= 0) {
      clip = "alert-rest";
      frame = Math.floor(now / 135) % 20;
    } else {
      clip = "rise-to-sit";
      frame = Math.min(9, Math.floor(position * 10));
    }
    const number = String(frame).padStart(3, "0");
    const path = `mods/border-collie/${clip}/${number}.png`;
    const needy = neediestAgent();
    return div().id("border-collie").size_full().flex().items_center().justify_center()
      .when(needy !== null, el => el.cursor_pointer())
      .on_click(() => {
        // Read again at click time: the agent list can change after render.
        const agent = neediestAgent();
        if (agent) run("agent.focus", { terminal: agent.address });
      })
      .child(image(path).w(175).h(175));
  }
}
