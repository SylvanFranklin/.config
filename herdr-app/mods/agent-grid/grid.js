// The grid as data: which agents it shows and where they sit in the layout.

export const MAX = 4;
const HIDES = ["tabs", "work-body"]; // the tabs view
const RANK = { blocked: 0, done: 1, idle: 2, working: 3 };

const find = (node, id) => node?.id === id ? node
  : (node?.children ?? []).reduce((hit, child) => hit ?? find(child, id), null);

// Herdr takes a dead terminal's block out of the layout and folds what is left
// into its parent, so go by the ids' prefix and by what the blocks show.
const ours = (node) => /^agent-grid(-(row|slot|head|term|halo)-\d+)?$/.test(node.id);
const empty = () => Array(MAX).fill(null);

// Read by id so closing a terminal never renumbers the remaining slots.
export function slotsOf(root) {
  if (!find(root, "work-body")?.hidden) return null;
  return empty().map((_, i) => find(root, `agent-grid-term-${i}`)?.content?.terminal ?? null);
}

// Herdr collapses rows when a terminal exits. Also upgrade the old header layout.
export function whole(root, done) {
  const rows = find(root, "agent-grid")?.children;
  return rows?.length === 2 && rows.every((row, r) =>
    row.children?.length === 2 && row.children.every((cell, c) => {
      const i = 2 * r + c;
      const block = cell.id === `agent-grid-halo-${i}` ? cell.children?.[0] : cell;
      return block?.id === `agent-grid-term-${i}` &&
        (cell !== block) === done.has(block.content?.terminal);
    }));
}

export function withoutGrid(root) {
  const tree = JSON.parse(JSON.stringify(root));
  const work = find(tree, "work");
  work.children = work.children.filter((c) => !ours(c));
  for (const id of HIDES) delete find(tree, id).hidden;
  return tree;
}

export const doneAgents = (list) => new Set(list.filter((a) => a.status === "done").map((a) => a.address));

// A bright rim fading inward. Keep both strokes inside the quadrant.
function cellFor(terminal, i, done) {
  const block = {
    id: `agent-grid-term-${i}`, type: "block",
    content: terminal ? { terminal } : { mod: "agent-grid-empty", props: { number: i + 1 } },
  };
  if (!done.has(terminal)) return block;
  return {
    id: `agent-grid-halo-${i}`, type: "column", gap: 0, resizable: false,
    border: { width: 1, color: "#44FAFF" },
    children: [{ ...block, border: { width: 1, color: "#087E88" } }],
  };
}

export function withGrid(root, slots, done) {
  const tree = withoutGrid(root);
  for (const id of HIDES) find(tree, id).hidden = true;
  const work = find(tree, "work");
  const cells = empty().map((_, i) => cellFor(slots[i], i, done));
  work.children.splice(work.children.findIndex((c) => c.id === "work-body") + 1, 0, {
    id: "agent-grid", type: "column", gap: 0, resizable: false,
    children: [cells.slice(0, 2), cells.slice(2)].map((row, r) => ({
      id: `agent-grid-row-${r}`, type: "row", gap: 0, resizable: false,
      children: row,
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
  // Fill holes before considering any rotation of a working agent.
  const next = empty().map((_, i) => status[slots[i]] ? slots[i] : queue.shift()?.address ?? null);
  return next.map((s) => s && status[s] === "working" && waiting() && free(s) ? queue.shift().address : s);
}

// Adds a new agent in the first empty slot. In a full grid it replaces a working agent, so that you
// always have one to prompt: the longest first, the one you are in last. With none
// working it takes the oldest idle, then done, then blocked one, never the one you are in.
export function withNew(slots, list, address, holder) {
  const hole = slots.indexOf(null);
  if (hole >= 0) return slots.map((s, i) => i === hole ? address : s);
  const by = Object.fromEntries(list.map((a) => [a.address, a]));
  const rank = (s) => by[s] ? RANK[by[s].status] : 4;
  const [out] = slots.filter((s) => s !== holder || rank(s) >= RANK.working)
    .sort((a, b) => rank(b) - rank(a) || (a === holder) - (b === holder) || (by[a]?.since ?? 0) - (by[b]?.since ?? 0));
  return slots.map((s) => s === out ? address : s);
}

export function neighbor(slots, index, direction) {
  if (index < 0) return slots.find(Boolean);
  if (direction === "left") return index % 2 ? slots[index - 1] : null;
  if (direction === "right") return index % 2 ? null : slots[index + 1];
  return slots[index + (direction === "up" ? -2 : 2)];
}
