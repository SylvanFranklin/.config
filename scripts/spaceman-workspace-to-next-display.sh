#!/bin/sh
# Move the focused workspace to the next display. Workspace numbers stay the same, so ⌥ 1–0 still works.
exec /opt/homebrew/bin/spaceman ctl move-workspace next
