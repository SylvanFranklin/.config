#!/bin/sh
# Move the focused workspace to the next display. Workspace numbers stay the same, so ⌥ 1–0 still works.
set -eu
wm=$("$(dirname "$0")/active-window-manager.sh")
exec "$wm" ctl move-workspace next
