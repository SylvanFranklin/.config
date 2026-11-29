import { View, div, image } from "gpui-kit";
import { agents, nextCommand, run, window } from "herdr";

// Lying down is the hub pose. Each other pose has a 10-frame clip that goes
// from lying (frame 0) to that pose (frame 9). To change from one pose to
// another, the collie first plays its clip back to lying, then the new clip
// forward. Reversing midway keeps the same pose, so nothing jumps.
const transitionMs = 800;
const frameMs = 135;
const clips = { sit: "rise-to-sit", crouch: "crouch" };
const urgency = { blocked: 2, done: 1 };
// A click (or Command Y) presses the collie down a little and lets it spring back.
const pressPx = 7;
const pressMs = 110;

// The agent that needs the person most: blocked before done, then the latest change.
function neediestAgent() {
  return agents()
    .filter(a => urgency[a.status])
    .sort((a, b) => urgency[b.status] - urgency[a.status] || b.seq - a.seq)[0] ?? null;
}
// Show the agent that needs the person most, if there is one.
function goToNeediest() {
  const agent = neediestAgent();
  if (agent) run("agent.focus", { terminal: agent.address });
}
// Sit when an agent finished unseen, crouch while agents work, else lie down.
function wantedPose() {
  const all = agents();
  if (all.some(a => a.status === "done")) return "sit";
  if (all.some(a => a.status === "working")) return "crouch";
  return "lie";
}

export default class BorderCollie extends View {
  init(_props, cx) {
    this.pose = "lie";      // the clip in use, or "lie" when fully down
    this.amount = 0;        // 0 = lying, 1 = fully in this.pose
    this.lastTick = Date.now();
    // keys.json binds "border-collie.go" (Command Y) to the same action as a click.
    cx.spawn(async (cx) => {
      for (;;) if (await nextCommand() === "go") this.press(cx);
    });
    // Redraw only while something moves: a transition or the lying loop.
    cx.timer.every(frameMs, (next) => {
      if (window()?.visible && this.moving) next.notify();
    });
  }
  // Dip down, then come back up after pressMs. Native motion does the easing.
  press(cx) {
    goToNeediest();
    this.pressCount = (this.pressCount ?? 0) + 1;
    const count = this.pressCount;
    this.pressed = true;
    cx.notify();
    cx.timer.after(pressMs, (cx) => {
      if (count !== this.pressCount) return; // a newer press owns the release
      this.pressed = false;
      cx.notify();
    });
  }
  step(now) {
    // After a still pose, renders can be minutes apart: move at most two frames.
    const delta = Math.min(now - this.lastTick, 2 * frameMs) / transitionMs;
    this.lastTick = now;
    const wanted = wantedPose();
    if (this.amount === 0) this.pose = wanted;
    const goal = this.pose !== "lie" && this.pose === wanted ? 1 : 0;
    if (this.amount < goal) this.amount = Math.min(goal, this.amount + delta);
    else if (this.amount > goal) this.amount = Math.max(goal, this.amount - delta);
    if (this.amount === 0) this.pose = wanted;
    // Lying loops; other poses move until they reach their goal and hold.
    this.moving = this.pose === "lie" || this.amount !== (this.pose === wanted ? 1 : 0);
  }
  render() {
    const now = Date.now();
    this.step(now);
    let path;
    if (this.pose === "lie" || this.amount <= 0) {
      const frame = Math.floor(now / frameMs) % 20;
      path = `mods/border-collie/alert-rest/${String(frame).padStart(3, "0")}.png`;
    } else {
      const frame = Math.min(9, Math.floor(this.amount * 10));
      path = `mods/border-collie/${clips[this.pose]}/${String(frame).padStart(3, "0")}.png`;
    }
    const needy = neediestAgent();
    return div().id("border-collie").size_full().flex().items_center().justify_center()
      .when(needy !== null, el => el.cursor_pointer())
      // The agent is read again at click time: the list can change after render.
      .on_click((_event, cx) => this.press(cx))
      .child(div().relative().w(175).h(175)
        .child(image(path).absolute().left(0).top(this.pressed ? pressPx : 0).w(175).h(175)
          .transition("top", { duration: pressMs, easing: "ease-out" })));
  }
}
