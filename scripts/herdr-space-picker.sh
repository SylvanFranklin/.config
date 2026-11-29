#!/usr/bin/env bash
# Run the session factory's directory search in a Herdr terminal.
set -uo pipefail
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/skim-themes.sh"
selected="$("$script_dir/tmux-session-dispensary.sh" --list | sk "${SKIM_THEME_SESSION[@]}")" || selected=""
printf '%s' "$selected" > "$1.tmp"
mv "$1.tmp" "$1"
