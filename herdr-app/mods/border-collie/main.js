import { View, div, image } from "gpui-kit";
import { v_flex } from "gpui-base";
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
// Shift-click cycles the coat: black, brown, then both (brown behind, offset up
// and right, the pair centered). Black is the original art; brown/ holds the same
// frames recolored. The choice is kept in localStorage.
const coats = { black: "mods/border-collie", brown: "mods/border-collie/brown" };
const coatOrder = ["black", "brown", "both"];
const size = 175;
const offset = { x: 48, y: 12 }; // how far the back dog sits from the front one
// Approximate the seated silhouette in the 400px source, excluding transparent
// margins. Keep the target fixed while the paw moves.
/** @param {number} x @param {number} y */
function overCollie(x, y) {
  if (y < 30 || y > 384) return false;
  if (y < 145) return x >= 123 && x <= 242;
  if (y < 260) return x >= 125 - (y - 145) / 3 && x <= 234;
  return x >= (y < 320 ? 67 : 30) && x <= 222;
}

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
    const saved = localStorage.getItem("coat");
    this.coat = coatOrder.includes(saved) ? saved : "black";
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
    this.coat = coatOrder[(coatOrder.indexOf(this.coat) + 1) % coatOrder.length];
    localStorage.setItem("coat", this.coat);
    cx.notify();
  }
  render() {
    const now = Date.now();
    this.step(now);
    const pat = this.patAt ? patFrame(now - this.patAt) : null;
    // Pat only from a still pose; in mid-transition a click only focuses the agent.
    const still = this.amount <= 0 ? "lie" : this.amount >= 1 ? this.pose : null;
    const pathFor = base => {
      if (pat !== null && still) return `${base}/pat-${still}/${String(pat).padStart(3, "0")}.png`;
      if (still === "sit" && this.hovered === base) return `${base}/paw.png`;
      if (this.pose === "lie" || this.amount <= 0) {
        const frame = Math.floor(now / frameMs) % 20;
        return `${base}/alert-rest/${String(frame).padStart(3, "0")}.png`;
      }
      const frame = Math.min(9, Math.floor(this.amount * 10));
      return `${base}/${clips[this.pose]}/${String(frame).padStart(3, "0")}.png`;
    };
    // Back to front. The box holds the whole pair, so centering it centers both dogs.
    const dogs = this.coat === "both"
      ? [{ base: coats.brown, x: offset.x, y: 0 }, { base: coats.black, x: 0, y: offset.y }]
      : [{ base: coats[this.coat], x: 0, y: 0 }];
    const w = size + Math.max(...dogs.map(d => d.x)), h = size + Math.max(...dogs.map(d => d.y));
    const needy = neediestAgent();
    const frontFirst = [...dogs].reverse();
    return v_flex().id("border-collie").size_full().items_center().justify_center()
      .when(needy !== null, el => el.cursor_pointer())
      // The agent is read again at click time: the list can change after render.
      .on_click((event, cx) => event.modifiers?.shift ? this.toggleCoat(cx) : this.press(cx))
      .child(div().id("collie-pair").relative().w(w).h(h)
        .on_mouse_move(({ local_position: point }, cx) => {
          const dog = frontFirst.find(({ x, y }) =>
            overCollie((point.x - x) * 400 / size, (point.y - y) * 400 / size));
          if (this.hovered === dog?.base) return;
          this.hovered = dog?.base;
          cx.notify();
        })
        .on_hover((inside, cx) => {
          if (inside || !this.hovered) return;
          this.hovered = undefined;
          cx.notify();
        })
        .children(dogs.flatMap(({ base, x, y }) => {
          // Preload the still pose's reactions so the first hover or pat won't flash.
          const preload = still ? [1, 2, 3].map(n => `${base}/pat-${still}/00${n}.png`) : [];
          if (still === "sit") preload.push(`${base}/paw.png`);
          return [
            image(pathFor(base)).absolute().left(x).top(y).w(size).h(size),
            ...preload.map(path => image(path).absolute().left(x).top(y).w(size).h(size).opacity(0)),
          ];
        })));
  }
}
