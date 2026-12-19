#!/bin/sh
# Move the focused window to the visible workspace of the next display.
set -eu
sm=/opt/homebrew/bin/spaceman
ws=$("$sm" ctl debug | /opt/homebrew/bin/jq -r '
  .focused.window_id as $w
  | ([.. | objects | select(.window?.window_id? == $w) | .workspace?] | map(select(. != null)) | first) as $cur
  | .displays as $d
  | ([$d[].workspace] | index($cur)) as $i
  | if $i == null or ($d | length) < 2 then empty else $d[($i + 1) % ($d | length)].workspace end')
[ -n "$ws" ] || exit 0
exec "$sm" ctl move "$ws" --follow
