import { layout, layoutOptions, run, setShared, shared, window } from "herdr";

export const SIDEBAR = { id: "sidebar" };
export const DEFAULT_SIDEBAR_WIDTH = 268;
export const expanded = width => typeof width === "number" && width >= 160;
export const railWidth = () => window()?.platform === "macos" ? 76 : 44;
export const sidebarMode = () => layoutOptions().sidebar_button === "hide" ? "hide" : "rail";
export const sidebarWidthKey = (name = shared("layout")) => JSON.stringify(["sidebar.width", name]);
export const resizeSidebar = px => run("layout.resize", { ...SIDEBAR, px });
// A hidden sidebar leaves the sheet at the window's edge, so a margin takes its place.
// Both changes go out together: one resize for the terminals, not two.
const MARGIN = { id: "sheet-left-margin" };
export const hideSidebar = () => { run("layout.hide", SIDEBAR); run("layout.show", MARGIN); };
export const showSidebar = () => { run("layout.show", SIDEBAR); run("layout.hide", MARGIN); };

export function rememberWidth(root, sidebar) {
  if (!sidebar || (!sidebar.hidden && expanded(sidebar.size?.px))) return;
  const key = sidebarWidthKey();
  if (expanded(shared(key))) return;
  const source = root?.cloned_from?.name;
  const inherited = [
    sidebar.size?.px,
    source ? shared(sidebarWidthKey(source)) : null,
    shared("sidebar.width"),
  ].find(expanded);
  if (inherited !== undefined) setShared(key, inherited);
}

export function findNode(node, id) {
  if (node?.id === id) return node;
  for (const child of node?.children ?? []) {
    const found = findNode(child, id);
    if (found) return found;
  }
  return null;
}

export function toggleSidebar() {
  const root = layout();
  const sidebar = findNode(root, SIDEBAR.id);
  if (!sidebar) return;
  const width = sidebar.size?.px ?? DEFAULT_SIDEBAR_WIDTH;
  if (sidebar.hidden || !expanded(width)) {
    rememberWidth(root, sidebar);
    const remembered = shared(sidebarWidthKey());
    resizeSidebar(expanded(width) ? width : expanded(remembered) ? remembered : DEFAULT_SIDEBAR_WIDTH);
    if (sidebar.hidden) showSidebar();
    return;
  }
  setShared(sidebarWidthKey(), width);
  if (sidebarMode() === "hide") hideSidebar();
  else resizeSidebar(railWidth());
}
