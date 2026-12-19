#!/bin/sh
# Move every app with a Spaceman route rule back to its home workspace.
# Skips title rules: move-app moves all of an app's windows. The first rule per app wins.
set -eu
sm=/opt/homebrew/bin/spaceman
"$sm" rules list --json | /opt/homebrew/bin/jq -r '
  [.rules[] | select(.action == "route" and .bundle_id != null and .title == null and .title_contains == null)]
  | unique_by(.bundle_id) | .[] | "\(.bundle_id) \(.workspace)"' |
while read -r app ws; do
  "$sm" ctl move-app "$app" "$ws" >/dev/null
done
