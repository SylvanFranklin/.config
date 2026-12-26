#!/bin/sh
# Raymarch can run during a switch. Never send moves to a paused manager.
set -eu
for cli in "$HOME/.local/bin/bloodcirculation" /opt/homebrew/bin/spaceman; do
  [ -x "$cli" ] || continue
  status=$("$cli" ctl status 2>/dev/null) || continue
  if printf '%s\n' "$status" | /opt/homebrew/bin/jq -e '.mode == "automatic"' >/dev/null; then
    printf '%s\n' "$cli"
    exit 0
  fi
done
echo "Neither Spaceman nor bloodcirculation is tiling." >&2
exit 1
