// The grid as data: which agents it shows and where they sit in the layout.

export const MAX = 4;
const HIDES = ["tabs", "work-body"]; // the tabs view
const RANK = { blocked: 0, done: 1, idle: 2, working: 3 };

const find = (node, id) => node?.id === id ? node
  : (node?.children ?? []).reduce((hit, child) => hit ?? find(child, id), null);

// Herdr takes a dead terminal's block out of the layout and folds what is left
// into its parent, so go by the ids' prefix and by what the blocks show.
const ours = (node) => /^agent-grid(-(row|slot|head|term)-\d+)?$/.test(node.id);
const terminalsIn = (node) => node.content?.terminal ? [node.content.terminal] : (node.children ?? []).flatMap(terminalsIn);

// The agents in the grid, in order, or null when the tabs view shows.
export function slotsOf(root) {
  if (!find(root, "work-body")?.hidden) return null;
  return find(root, "work").children.filter(ours).flatMap(terminalsIn);
}

// False when Herdr took a dead terminal out and left its header behind.
export const whole = (root, slots) => JSON.stringify(root).split('"agent-grid-head"').length - 1 === slots.length;

const rowsOf = (slots) => slots.length < 3 ? [slots] : [slots.slice(0, 2), slots.slice(2)];

export function withoutGrid(root) {
  const tree = JSON.parse(JSON.stringify(root));
  const work = find(tree, "work");
  work.children = work.children.filter((c) => !ours(c));
  for (const id of HIDES) delete find(tree, id).hidden;
  return tree;
}

export function withGrid(root, slots) {
  const tree = withoutGrid(root);
  for (const id of HIDES) find(tree, id).hidden = true;
  const work = find(tree, "work");
  let n = 0;
  work.children.splice(work.children.findIndex((c) => c.id === "work-body") + 1, 0, {
    id: "agent-grid", type: "column", gap: 16, resizable: false,
    children: rowsOf(slots).map((row, r) => ({
      id: `agent-grid-row-${r}`, type: "row", gap: 16, resizable: false,
      children: row.map((terminal) => {
        const i = n++;
        return {
          id: `agent-grid-slot-${i}`, type: "column", gap: 0, resizable: false,
          children: [
            { id: `agent-grid-head-${i}`, type: "block", size: { px: 34 }, content: { mod: "agent-grid-head", props: { terminal, number: i + 1 } } },
            { id: `agent-grid-term-${i}`, type: "block", content: { terminal } },
          ],
        };
      }),
    })),
  });
  return tree;
}

// Keeps every agent in its place. Working agents that are `free` give their slot to
// the next waiting one: blocked, done, idle. Empty slots take any agent.
export function nextSlots(slots, list, free) {
  const status = Object.fromEntries(list.map((a) => [a.address, a.status]));
  const age = (a) => a.status === "idle" ? -(a.since ?? 0) : a.since ?? 0; // idle: newest first
  const queue = list.filter((a) => !slots.includes(a.address))
    .sort((a, b) => RANK[a.status] - RANK[b.status] || age(a) - age(b));
  const waiting = () => queue.length && queue[0].status !== "working";
  const next = slots.flatMap((s) => {
    if (!(s in status)) return queue.length ? [queue.shift().address] : [];
    return status[s] === "working" && free(s) && waiting() ? [queue.shift().address] : [s];
  });
  while (next.length < MAX && queue.length) next.push(queue.shift().address);
  return next;
}

// Adds a new agent at the end. In a full grid it replaces a working agent, so that you
// always have one to prompt: the longest first, the one you are in last. With none
// working it takes the oldest idle, then done, then blocked one, never the one you are in.
export function withNew(slots, list, address, holder) {
  if (slots.length < MAX) return [...slots, address];
  const by = Object.fromEntries(list.map((a) => [a.address, a]));
  const rank = (s) => by[s] ? RANK[by[s].status] : 4;
  const [out] = slots.filter((s) => s !== holder || rank(s) >= RANK.working)
    .sort((a, b) => rank(b) - rank(a) || (a === holder) - (b === holder) || (by[a]?.since ?? 0) - (by[b]?.since ?? 0));
  return slots.map((s) => s === out ? address : s);
}

export function neighbor(slots, index, direction) {
  if (index < 0) return slots[0];
  const rows = rowsOf(slots), r = index < 2 ? 0 : 1, c = index % 2;
  if (direction === "left" || direction === "right") return rows[r][c + (direction === "left" ? -1 : 1)];
  const row = rows[r + (direction === "up" ? -1 : 1)];
  return row?.[Math.min(c, row.length - 1)];
}
