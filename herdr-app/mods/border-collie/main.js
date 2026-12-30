import { View, div, image, PathBuilder } from "gpui-kit";
import { v_flex } from "gpui-base";
import { agents, exec, nextCommand, run, shared, theme, window } from "herdr";
import clips from "./clips.js";
import { WIDTH, FLOOR_MS, laneX, reach, glide, part, bezier } from "./wires.js";

// Two border collies that live by what the agents do. Each dog rests in one of
// four poses (lie, sit, crouch, asleep). Every clip starts and ends in a pose,
// so clips join without a jump. README.md tells how the clips are made.
//
//   working  herd: stalk low with "eye", creep forward, drop
//   blocked  call the person: Brown barks, Black stares and taps with a paw
//   done     celebrate, then sit and wait; lie down when nobody comes
//   idle     lie and watch, yawn or scratch; then fall asleep
//
// With both dogs shown they share the work: Black stays with the flock while
// any agent works, Brown comes to fetch the person.
const LIE = "lie", SIT = "sit", CROUCH = "crouch", ASLEEP = "asleep";
const home = {
  lie: LIE, quirk: LIE, patlie: LIE, sit: SIT, call: SIT, happy: SIT, paw: SIT,
  stalk: CROUCH, drop: CROUCH, creep: CROUCH, sleep: ASLEEP,
};
// All changes of pose go through lying. Backwards, the clip leads back to it.
const fromLie = { [CROUCH]: "rise", [SIT]: "up", [ASLEEP]: "doze" };

const minute = 60000;
const dogsByCoat = {
  // The old hand: calm, slow, strong eye, sleeps late.
  black: {
    speed: 0.95, sleepAfter: 4 * minute, giveUpAfter: 6 * minute,
    herd: ({ busy, long }) => ({ stalk: 6, creep: 2 + busy, drop: long ? 2 : 1 }),
    rest: { lie: 7, quirk: 1 },
    wait: { sit: 6, call: 1, happy: 0.3 },
    call: { sit: 1.6, call: 2 },
    onPraise: "paw", onCommand: "drop", onStart: "stalk", strides: 1, pace: 0.82,
  },
  // The youngster: quick, bouncy, loud, tires sooner.
  brown: {
    speed: 1.08, sleepAfter: 2.5 * minute, giveUpAfter: 3 * minute,
    herd: ({ busy, long }) => ({ stalk: 3, creep: 4 + busy, drop: long ? 1 : 0.5 }),
    rest: { lie: 3, quirk: 1.4 },
    wait: { sit: 4, happy: 1.2, call: 0.4 },
    call: { sit: 0.8, call: 2.4 },
    onPraise: "happy", onCommand: "creep", onStart: "creep", strides: 3, pace: 0.8,
  },
};

const coatOrder = ["black", "brown", "both"]; // Shift-click cycles; kept in localStorage.
// The stage, seen flat from the side: a floor under a glass dome (dome-*.svg).
const height = 278;              // the block, as in the layout
const floorTop = 234, floorBottom = 243;
const bulb = { x: 134, y: 23 };   // the middle of the lamp on top of the dome (bulb-*.svg)
const canvas = 205;              // a clip's canvas, 440 px: room for tails and leaps
const scale = canvas / 440;
const feet = 379 * scale;        // where the paws stand in the canvas
const apart = 42;                // how far the back dog stands from the front one
const tickMs = 41;
const blendMs = 160;
const lookahead = 5;
const hurried = 1.6;              // a dog that must leave a clip plays on this much faster
const urgency = { blocked: 2, done: 1 };

function pick(weights, avoid) {
  const list = Object.entries(weights).filter(([name, w]) => w > 0 && name !== avoid);
  let at = Math.random() * list.reduce((sum, [, w]) => sum + w, 0);
  for (const [name, w] of list) if ((at -= w) <= 0) return name;
  return list[0][0];
}

class Dog {
  constructor(coat) {
    this.coat = coat;
    this.clips = clips[coat];
    this.nature = dogsByCoat[coat];
    this.pose = LIE;
    this.mood = "rest";
    this.moodAt = 0;
    this.hovered = false;
    this.wish = null;   // one clip to do soon: { clip, until, wait }
    this.play = null;
    this.pace = 1;
    this.pawUntil = 0;
    this.leaving = false; // the mood changed or somebody asked: go on to the next clip soon
    this.start("lie", 0);
    this.at = Math.floor(Math.random() * this.last); // the dogs never breathe in step
  }
  get last() { return this.clips[this.play.clip].seq.length - 1; }

  start(clip, now, { back = false, at = null, speed = 1, to = home[clip] } = {}) {
    // A tick can skip over the exit frame. Blend from the picture on screen.
    if (this.visible) this.under = { ...this.visible, until: now + blendMs };
    const last = this.clips[clip].seq.length - 1;
    this.play = { clip, back, to, speed: speed * this.nature.speed * (0.95 + Math.random() * 0.1) };
    this.at = at ?? (back ? last : 0);
    this.startedAt = now;
    // A gait repeats its stride, a new number of times on each run.
    this.strides = this.clips[clip].loop ? 1 + Math.floor(Math.random() * (this.nature.strides + 1)) : 0;
  }
  setMood(mood, now) {
    if (mood === this.mood) return;
    this.mood = mood;
    this.moodAt = now;
    this.leaving = true;
  }
  // "leaving" plays on, faster, to the next step that shows the rest pose. A clip
  // never stops halfway: that is what makes a dog snap from one state to another.
  ask(clip, now) {
    this.wish = { clip, until: now + 12000 };
    this.leaving = true;
  }
  command(now) {
    if (this.pose === ASLEEP || this.play.to === ASLEEP) return this.wake(now);
    this.ask({ [LIE]: "patlie", [SIT]: this.nature.onPraise, [CROUCH]: this.nature.onCommand }[this.play.to], now);
  }
  wake(now) { this.moodAt = now; this.leaving = true; }
  hover(inside, now) {
    this.hovered = inside;
    if (inside && this.pose === SIT && this.play.to === SIT && this.play.clip === "sit") this.leaving = true;
  }

  // Which pose the mood wants, and which clip there comes next.
  plan(now, world) {
    const age = now - this.moodAt;
    if (this.wish && now > this.wish.until) this.wish = null;
    if (this.wish) return this.wish.clip;
    const { nature } = this, before = this.play.clip;
    const once = name => (before === name ? name : null); // no trick twice in a row
    const choose = weights => pick(weights, before === "stalk" || before === "sit" || before === "lie" ? null : once(before));
    if (this.mood === "herd") return choose(nature.herd(world));
    if (this.mood === "call") {
      // Ask often at first, then keep watch lying down and ask now and then.
      if (age > nature.giveUpAfter) return choose({ lie: 6, quirk: 1, call: 1 });
      return choose(nature.call);
    }
    if (this.mood === "wait") {
      if (age > nature.giveUpAfter) return choose({ lie: 6, quirk: 1 });
      return choose(nature.wait);
    }
    if (age > nature.sleepAfter) return "sleep";
    return choose(nature.rest);
  }
  next(now, world) {
    this.leaving = false;
    this.pose = this.play.to;
    if (this.hovered && this.pose === SIT && !this.wish) return this.start("paw", now, { speed: 1.5 });
    const clip = this.plan(now, world), goal = home[clip];
    if (goal === this.pose) {
      if (this.wish?.clip === clip) this.wish = null;
      if (clip === "paw") { this.pawUntil = now + 1800; return this.start(clip, now, { speed: 1.5 }); }
      // The more agents work, the brisker the dogs walk; never more than a walk.
      const pace = clip === "stalk" || clip === "creep" ? this.nature.pace * (0.95 + 0.05 * Math.min(world.busy, 4)) : 1;
      return this.start(clip, now, { speed: pace });
    }
    if (this.pose === LIE) this.start(fromLie[goal], now, { to: goal, speed: 1.25 });
    else this.start(fromLie[this.pose], now, { to: LIE, back: true, speed: this.pose === ASLEEP ? 1.8 : 1.5 });
  }
  step(now, delta, world) {
    const { play } = this, { fps, exits, loop } = this.clips[play.clip];
    // Ease into each new speed.
    const speed = play.speed * (this.leaving ? hurried : 1);
    this.pace += (speed - this.pace) * Math.min(1, delta / 250);
    // A delayed tick should not jump past the frames already loaded.
    const move = Math.min(lookahead, delta * fps * this.pace / 1000);
    if (play.clip === "paw") {
      // Hold the paw up while the pointer stays, or a moment when praised; then put it down.
      const up = (this.hovered || now < this.pawUntil) && this.mood !== "herd" && !this.wish;
      this.at = Math.max(0, Math.min(this.last, this.at + (up ? move : -move)));
      if (!up && this.at === 0) this.next(now, world);
      return;
    }
    this.at += play.back ? -move : move;
    if (loop && this.strides > 0 && !this.leaving && this.at >= loop[1]) {
      this.strides--;
      this.at -= loop[1] - loop[0];
    }
    if (play.back ? this.at < 0 : this.at > this.last + 0.99) return this.next(now, world);
    // Only a clip that stays in its pose can stop early.
    if (this.leaving && home[play.clip] && now - this.startedAt > 200 && exits.includes(Math.floor(this.at))) this.next(now, world);
  }
  frame() {
    return this.clips[this.play.clip].seq[Math.floor(this.at)];
  }
  // A pose may hold for many steps without a redraw. Load distinct pictures,
  // following the stride across its seam and both directions of a paw lift.
  preload(out, direction) {
    const { clip } = this.play, { seq, loop } = this.clips[clip];
    let i = Math.floor(this.at), previous = seq[i], remaining = lookahead;
    while (remaining > 0) {
      i += direction;
      // A mood change can cancel the repeat on the next tick. Warm both paths.
      if (loop && this.strides && !this.leaving && i === loop[1]) {
        for (let j = 0; j < remaining; j++) out.push([clip, seq[loop[0] + j], 0]);
      }
      if (i < 0 || i >= seq.length) break;
      if (seq[i] === previous) continue;
      previous = seq[i];
      out.push([clip, previous, 0]);
      remaining--;
    }
  }
  // What to draw, back to front: [clip, frame, opacity].
  layers(now) {
    const top = { clip: this.play.clip, frame: this.frame() }, out = [];
    let opacity = 1;
    if (this.under && now < this.under.until) {
      // Fade in the new pose, then fade out the old silhouette. Keeping one
      // layer opaque avoids a dip in brightness where the two dogs overlap.
      const t = 1 - (this.under.until - now) / blendMs;
      out.push([this.under.clip, this.under.frame, Math.min(1, 2 * (1 - t))]);
      opacity = Math.min(1, 2 * t);
    } else this.under = null;
    this.preload(out, this.play.back ? -1 : 1);
    if (top.clip === "paw") this.preload(out, -1);
    out.push([top.clip, top.frame, opacity]);
    this.visible = top;
    return out;
  }
}

// The agent that needs the person most: blocked before done, then the latest change.
function neediestAgent() {
  return agents()
    .filter(a => urgency[a.status])
    .sort((a, b) => urgency[b.status] - urgency[a.status] || b.seq - a.seq)[0] ?? null;
}
function goToNeediest() {
  const agent = neediestAgent();
  if (agent) run("agent.focus", { terminal: agent.address });
}

export default class BorderCollie extends View {
  init(_props, cx) {
    this.dogs = { black: new Dog("black"), brown: new Dog("brown") };
    const saved = localStorage.getItem("coat");
    this.coat = coatOrder.includes(saved) ? saved : "black";
    this.now = 0;        // a clock that stops while the window is hidden
    this.lastTick = Date.now();
    this.drawn = "";
    this.light = 0;      // the lamp, 0 to 1: brighter with each agent that works
    this.caffeinated = false;
    this.nextPowerCheck = 0;
    this.lanes = {};     // agent address -> its wire's lane, gliding
    this.before = null;  // each agent's status at the last look
    // keys.json binds "border-collie.go" (Command Y) to the same action as a click.
    cx.spawn(async (cx) => {
      for (;;) if (await nextCommand() === "go") this.press(cx);
    });
    cx.timer.every(tickMs, (next) => {
      const w = window();
      const real = Date.now(), delta = Math.max(0, Math.min(real - this.lastTick, 120));
      if (!w?.visible) { this.lastTick = real; return; }
      if (real >= this.nextPowerCheck) {
        this.nextPowerCheck = real + 2000;
        next.spawn(async (cx) => {
          // Check the live assertion, since the saved preference survives quitting Raymarch.
          try {
            const result = await exec("/usr/bin/pmset", ["-g", "assertions"], { timeout: 1500 });
            if (result.code !== 0) return;
            const on = result.stdout.includes('named: "Raymarch: macos:caffeinate"');
            if (this.caffeinated !== on) {
              this.caffeinated = on;
              cx.notify();
            }
          } catch { /* Keep the last reading until the next check. */ }
        });
      }
      // Half the redraws while another app is in front.
      if (!w.active && real - this.lastTick < 2 * tickMs - 6) return;
      this.lastTick = real;
      if (this.tick(delta)) next.notify();
    });
  }
  shownDogs() {
    return this.coat === "both" ? [this.dogs.brown, this.dogs.black] : [this.dogs[this.coat]];
  }
  // Read the agents: set each dog's mood and react to what just changed.
  watch() {
    const all = agents(), status = new Map(all.map(a => [a.address, a.status]));
    const count = s => all.filter(a => a.status === s).length;
    const busy = count("working"), blocked = count("blocked"), done = count("done");
    if (busy && !this.busySince) this.busySince = this.now;
    if (!busy) this.busySince = null;
    const both = this.coat === "both";
    const top = blocked ? "call" : done ? "wait" : busy ? "herd" : "rest";
    for (const dog of this.shownDogs()) {
      dog.setMood(both && busy && dog.coat === "black" ? "herd" : top, this.now);
    }
    if (this.before) {
      let started = false, finished = false, stuck = false, arrived = false, left = false;
      for (const [address, s] of status) {
        const was = this.before.get(address);
        if (was === undefined) arrived = true;
        if (was === s) continue;
        if (s === "working") started = true;
        if (s === "blocked") stuck = true;
        if (was === "working" && (s === "done" || s === "idle")) finished = true;
      }
      for (const address of this.before.keys()) if (!status.has(address)) left = true;
      for (const dog of this.shownDogs()) {
        const { mood, now = this.now } = dog;
        if (stuck && mood === "call") dog.ask("call", now);
        else if (finished && mood !== "herd") dog.ask("happy", now);
        else if (started && mood === "herd") dog.ask(dog.nature.onStart, now);
        else if (finished) dog.ask(dog.nature.onCommand, now);
        else if (arrived && mood === "rest") dog.wake(now);
        else if (left && mood === "rest" && dog.pose === LIE) dog.ask("quirk", now);
      }
    }
    this.before = status;
    return { busy, long: this.busySince !== null && this.now - this.busySince > 3 * minute };
  }
  // Move the dogs on. True when the picture changed.
  tick(delta) {
    this.now += delta;
    const world = this.watch(), dogs = this.shownDogs();
    for (const dog of dogs) dog.step(this.now, delta, world);
    const bright = 1 - 0.62 ** world.busy;
    this.light += (bright - this.light) * Math.min(1, delta / 350);
    if (Math.abs(bright - this.light) < 0.004) this.light = bright;
    const wires = shared("wires") ?? {}, real = Date.now();
    glide(this.lanes, wires, delta);
    const key = this.light.toFixed(3) + dogs.map(d => `${d.play.clip}${d.frame()}${d.under ? this.now : ""}`).join()
      + Object.entries(wires).map(([address, w]) => `${Math.min(FLOOR_MS, reach(w, real))}/${this.lanes[address]?.toFixed(2)}`).join();
    const changed = key !== this.drawn;
    this.drawn = key;
    return changed;
  }
  press(cx) {
    goToNeediest();
    for (const dog of this.shownDogs()) dog.command(this.now);
    cx.notify();
  }
  toggleCoat(cx) {
    this.coat = coatOrder[(coatOrder.indexOf(this.coat) + 1) % coatOrder.length];
    localStorage.setItem("coat", this.coat);
    cx.notify();
  }
  // The wires under the floor: out of a socket, round to the right edge, down to the list.
  wires(t) {
    const now = Date.now(), wires = shared("wires") ?? {};
    glide(this.lanes, wires, 0);
    return Object.entries(wires).flatMap(([address, wire]) => {
      const q = this.lanes[address], from = 226 - q * 17, x = laneX(q), y = floorBottom + 8 + q * 4.2;
      const bend = Math.min(14, height - y - 1);
      const points = [
        ...bezier([from, floorBottom + 2], [from, y + 3], [from + 4, y + 1], [from + 10, y], 16),
        ...bezier([from + 10, y], [from + 18, y - 2], [x - 12, y + 1.5], [x - 6, y], 16).slice(1),
        ...bezier([x - 6, y], [x - 1, y], [x, y + 2], [x, y + bend * 0.6], 14).slice(1), [x, height],
      ];
      const line = part(points, reach(wire, now) / FLOOR_MS);
      const draw = (width, color) => {
        const p = PathBuilder.stroke(width);
        line.forEach(([px, py], k) => p[k ? "line_to" : "move_to"](`${px / WIDTH * 100}%`, `${py / height * 100}%`));
        return globalThis.window.paint_path(p.build(), color).absolute().top(0).left(0).size_full();
      };
      const live = wire.off == null && now - wire.at >= FLOOR_MS + wire.len;
      return [draw(3, t.input),
        live ? div().id(`current-${address}`).absolute().top(0).left(0).size_full().loop("opacity", { from: 0.35, to: 1, period: 1800 }).child(draw(1.3, t.working)) : draw(1.3, t.working),
        div().absolute().left(from - 3.5).top(floorBottom - 1).w(7).h(4).rounded(1).bg(t.working)];
    });
  }

  /** @param {import("gpui-kit").Context} cx */
  render(cx) {
    const needy = neediestAgent();
    const both = this.coat === "both";
    const place = dog => (WIDTH - canvas) / 2 + (!both ? 0 : dog.coat === "brown" ? apart / 2 : -apart / 2);
    // The lamp: its wiring and glass, the same lit, and a glow that also grows.
    const lamp = side => image(`mods/border-collie/bulb-${side}.svg`).absolute().top(0).left(-5).w(278).h(height);
    const intensity = this.caffeinated ? 0.35 + 0.65 * this.light : this.light;
    const glow = 110 + 170 * intensity;
    const halo = this.caffeinated ? "bulb-red-glow" : "bulb-glow";
    const glass = side => image(`mods/border-collie/dome-${side}.svg`).absolute().top(0).left(0).w(WIDTH).h(height);
    return v_flex().id("border-collie").relative().size_full().items_center().justify_center()
      .when(needy !== null, el => el.cursor_pointer())
      // The agent is read again at click time: the list can change after render.
      .on_click((event, cx) => event.modifiers?.shift ? this.toggleCoat(cx) : this.press(cx))
      .on_hover((inside) => {
        for (const dog of Object.values(this.dogs)) dog.hover(inside, this.now);
      })
      // Back to front: the far glass, the dogs, the near glass with its sheen and the floor, the wires.
      .child(div().relative().flex_none().w(WIDTH).h(height).child(glass("back")).children(this.shownDogs().flatMap(dog => {
        const x = place(dog), y = floorTop - feet + 1;
        return dog.layers(this.now).map(([name, frame, opacity]) => {
          const clip = dog.clips[name];
          return image(`mods/border-collie/${dog.coat}/${name}/${String(frame).padStart(3, "0")}.webp`)
            .absolute().left(x + clip.x * scale).top(y + clip.y * scale)
            .w(clip.w * scale).h(clip.h * scale).opacity(opacity);
        });
      })).child(glass("front")).child(lamp("off")).child(lamp("on").opacity(Math.min(1, this.light * 1.25)))
        .when(this.caffeinated, el => el.child(lamp("red")))
        .child(image(`mods/border-collie/${halo}.svg`).absolute().left(bulb.x - glow / 2).top(bulb.y - glow / 2).w(glow).h(glow).opacity(intensity)))
      .child(div().absolute().top(0).right(0).w(WIDTH).h(height).children(this.wires(theme())));
  }
}
