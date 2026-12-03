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
// A click (or Command Y) pats the collie: it ducks its head with its ears back
// and eyes shut, then looks up again. pat-<pose>/000 is the pose, 003 the
// patted head, 001 and 002 blends between them.
const patHoldMs = 420;
const patMs = 520;
const patFrameMs = 50;
// Shift-click swaps the coat. Black is the original art; brown/ holds the same
// frames recolored. The choice is kept in localStorage.
const coats = { black: "mods/border-collie", brown: "mods/border-collie/brown" };
function patFrame(t) {
  if (t < patFrameMs) return 1;
  if (t < 2 * patFrameMs) return 2;
  if (t < patHoldMs) return 3;
  if (t < patHoldMs + patFrameMs) return 2;
  if (t < patMs) return 1;
  return null;
}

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
    this.coat = localStorage.getItem("coat") === "brown" ? "brown" : "black";
    // keys.json binds "border-collie.go" (Command Y) to the same action as a click.
    cx.spawn(async (cx) => {
      for (;;) if (await nextCommand() === "go") this.press(cx);
    });
    // Redraw only while something moves: a transition or the lying loop.
    cx.timer.every(frameMs, (next) => {
      if (window()?.visible && this.moving) next.notify();
    });
  }
  // Play the pat clip: a short timer steps its frames and stops when it ends.
  press(cx) {
    goToNeediest();
    this.patAt = Date.now();
    cx.notify();
    this.patTimer?.cancel(); // a new press restarts the clip
    this.patTimer = cx.timer.every(patFrameMs, (cx) => {
      const t = Date.now() - this.patAt;
      if (t >= patMs) this.patTimer.cancel();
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
  toggleCoat(cx) {
    this.coat = this.coat === "brown" ? "black" : "brown";
    localStorage.setItem("coat", this.coat);
    cx.notify();
  }
  render() {
    const now = Date.now();
    const base = coats[this.coat];
    this.step(now);
    let path;
    const pat = this.patAt ? patFrame(now - this.patAt) : null;
    // Pat only from a still pose; in mid-transition a click only focuses the agent.
    const still = this.amount <= 0 ? "lie" : this.amount >= 1 ? this.pose : null;
    if (pat !== null && still) {
      path = `${base}/pat-${still}/${String(pat).padStart(3, "0")}.png`;
    } else if (this.pose === "lie" || this.amount <= 0) {
      const frame = Math.floor(now / frameMs) % 20;
      path = `${base}/alert-rest/${String(frame).padStart(3, "0")}.png`;
    } else {
      const frame = Math.min(9, Math.floor(this.amount * 10));
      path = `${base}/${clips[this.pose]}/${String(frame).padStart(3, "0")}.png`;
    }
    const needy = neediestAgent();
    return div().id("border-collie").size_full().flex().items_center().justify_center()
      .when(needy !== null, el => el.cursor_pointer())
      // The agent is read again at click time: the list can change after render.
      .on_click((event, cx) => event.modifiers?.shift ? this.toggleCoat(cx) : this.press(cx))
      .child(div().relative().w(175).h(175)
        .child(image(path).absolute().left(0).top(0).w(175).h(175))
        // Keep this pose's pat frames loaded, so the first pat doesn't flash blank.
        .when(still !== null, el => el.children([1, 2, 3].map(n =>
          image(`${base}/pat-${still}/00${n}.png`)
            .absolute().left(0).top(0).w(175).h(175).opacity(0)))));
  }
}
