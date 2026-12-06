#!/bin/bash
# dinky version of aerospace-home.sh: go to a workspace, then open or focus its app.
# With --repair, windows of the app on other workspaces come back first.
# With more than one bundle ID, the first one that has a window wins.

set -euo pipefail
export PATH="$HOME/.local/bin:/opt/homebrew/bin:$PATH"

repair=0

if [[ "${1:-}" == "--repair" ]]; then
    repair=1
    shift
fi

if [[ $# -lt 2 ]]; then
    echo "usage: dinky-home.sh [--repair] <workspace-number> <bundle-id>..." >&2
    exit 1
fi

workspace="$1"
shift

dinky workspace "$workspace" >/dev/null 2>&1 || true

if (( repair )); then
    scope=(--all)
else
    scope=(--workspace "$workspace")
fi

found=""

for bundle_id in "$@"; do
    while IFS=$'\t' read -r window_id current_workspace; do
        [[ -z "$window_id" ]] && continue
        found="$bundle_id"

        if [[ "$current_workspace" != "$workspace" ]]; then
            dinky move-window-to-workspace "$workspace" --window-id "$window_id" >/dev/null 2>&1 || true
        fi
    done < <(
        dinky list-windows "${scope[@]}" \
            --app-bundle-id "$bundle_id" \
            --format '%{window-id}%{tab}%{workspace}' 2>/dev/null || true
    )

    [[ -n "$found" ]] && break
done

if [[ -n "$found" ]]; then
    open -b "$found" >/dev/null 2>&1 || true
else
    for bundle_id in "$@"; do
        open -b "$bundle_id" >/dev/null 2>&1 && break
    done
fi
