// The wires from the dogs' floor to the agents that work. Two mods draw them:
// border-collie from the floor to the sidebar's right edge, spaces-agents from
// there to each row. shared("wires") keeps one record per wire, set by spaces-agents:
//   { [agent address]: { at } while it grows or stays in, { off } while it goes back,
//     len: ms of its way through the list, q: its place counted from the outer lane } }
export const WIDTH = 268;       // the strip they are drawn in; both mods pin it to the sidebar's right edge
export const GUTTER = 34;       // free room to the right of the rows
export const FLOOR_MS = 420;    // the way from the floor to the list
const OUTER = 263, STEP = 4.5;  // lanes, from the strip's left edge
export const laneX = q => OUTER - q * STEP;

// How far along its way a wire is, in ms. Growing and going back mirror each other.
export function reach(wire, now) {
  const total = FLOOR_MS + wire.len;
  return wire.off != null ? Math.max(0, total - (now - wire.off)) : Math.min(total, Math.max(0, now - wire.at));
}
export const moving = (wire, now) => wire.off != null || reach(wire, now) < FLOOR_MS + wire.len;

// Lanes glide when a wire comes or goes. True while one still moves.
export function glide(places, wires, delta) {
  let busy = false;
  for (const key of Object.keys(places)) if (!wires[key]) delete places[key];
  for (const [key, { q }] of Object.entries(wires)) {
    const from = places[key] ?? q, left = q - from;
    places[key] = Math.abs(left) < 0.02 ? q : from + left * Math.min(1, delta / 120);
    if (places[key] !== q) busy = true;
  }
  return busy;
}

// The first part (0 to 1) of a line through points.
export function part(points, share) {
  if (share >= 1) return points;
  const size = points.slice(1).map((p, i) => Math.hypot(p[0] - points[i][0], p[1] - points[i][1]));
  let left = size.reduce((a, b) => a + b, 0) * Math.max(0, share);
  const out = [points[0]];
  for (let i = 0; i < size.length; i++) {
    if (size[i] >= left) {
      const f = size[i] ? left / size[i] : 0, [a, b] = [points[i], points[i + 1]];
      out.push([a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f]);
      break;
    }
    out.push(points[i + 1]);
    left -= size[i];
  }
  return out;
}
export function bezier([ax, ay], [bx, by], [cx, cy], [dx, dy], n = 12) {
  return Array.from({ length: n + 1 }, (_, i) => {
    const t = i / n, u = 1 - t;
    return [u * u * u * ax + 3 * u * u * t * bx + 3 * u * t * t * cx + t * t * t * dx,
      u * u * u * ay + 3 * u * u * t * by + 3 * u * t * t * cy + t * t * t * dy];
  });
}
