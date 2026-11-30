#!/usr/bin/env bash
# Run the session factory's directory search in a Herdr terminal.
set -uo pipefail
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/skim-themes.sh"
if [[ $# -ge 2 ]]; then
    selected="$(sk "${SKIM_THEME_SESSION[@]}" < "$2")" || selected=""
else
    selected="$( { printf '%s\n' ".config/"; "$script_dir/tmux-session-dispensary.sh" --list; } | sk "${SKIM_THEME_SESSION[@]}")" || selected=""
fi
printf '%s' "$selected" > "$1.tmp"
mv "$1.tmp" "$1"
# Tell the workflow as soon as the result is ready. Keep the terminal alive
# until Herdr closes its tab, so the shell cannot flash through first.
herdr-app do workflow.location-finished >/dev/null
while :; do sleep 60; done
