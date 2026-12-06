#!/bin/bash
# Move each open window to the workspace its [[rules]] entry in dinky.toml gives.
# dinky runs rules only on new windows, so this runs at dinky startup.
# Rules with a title are skipped.

set -euo pipefail
export PATH="$HOME/.local/bin:/opt/homebrew/bin:$PATH"

config="${DINKY_CONFIG:-$HOME/.config/dinky/dinky.toml}"

rules="$(awk '
    function flush() { if (id != "" && ws != "" && !skip) print id "\t" ws; id = ""; ws = ""; skip = 0 }
    /^\[/ { flush(); in_rule = ($0 == "[[rules]]") }
    !in_rule { next }
    /^app-id *=/ { split($0, q, "\047"); id = q[2] }
    /^title *=/ { skip = 1 }
    /^run *=/ && match($0, /move-window-to-workspace [0-9]+/) { ws = substr($0, RSTART + 25, RLENGTH - 25) }
    END { flush() }
' "$config")"

[[ "${1:-}" == "--print" ]] && { printf '%s\n' "$rules"; exit 0; }

dinky list-windows --all --format '%{window-id}%{tab}%{app-bundle-id}%{tab}%{workspace}' 2>/dev/null \
    | while IFS=$'\t' read -r window_id bundle_id current; do
        [[ -z "$window_id" ]] && continue
        want="$(awk -F'\t' -v b="$bundle_id" '$1 == b { print $2; exit }' <<<"$rules")"
        [[ -z "$want" || "$want" == "$current" ]] && continue
        dinky move-window-to-workspace "$want" --window-id "$window_id" >/dev/null 2>&1 || true
    done
