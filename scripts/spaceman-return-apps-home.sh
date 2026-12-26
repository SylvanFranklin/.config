#!/bin/sh
# Move routed apps home using the active manager.
set -eu
wm=$("$(dirname "$0")/active-window-manager.sh")
if [ "${wm##*/}" = bloodcirculation ]; then
  exec "$wm" ctl return-apps-home
fi
# Spaceman's move-app affects every window. Skip title rules and use the first route per app.
"$wm" rules list --json | /opt/homebrew/bin/jq -r '
  [.rules[] | select(.action == "route" and .bundle_id != null and .title == null and .title_contains == null)]
  | unique_by(.bundle_id) | .[] | "\(.bundle_id) \(.workspace)"' |
while read -r app ws; do
  "$wm" ctl move-app "$app" "$ws" >/dev/null
done
