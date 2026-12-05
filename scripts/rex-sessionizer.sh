#!/usr/bin/env bash
# Rex sessionizer: pick a folder with skim, then go to its Rex session or create one.
# Runs in its own Rex tab; the tab closes when this script exits.
set -uo pipefail
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/skim-themes.sh"
REX="${REX_CLI:-$HOME/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex}"

if [[ $# -ge 1 ]]; then
    folder="${1/#\~/$HOME}"
else
    selected="$( { printf '%s\n' ".config/"; "$script_dir/tmux-session-dispensary.sh" --list; } | sk "${SKIM_THEME_SESSION[@]}")" || exit 0
    [[ $selected ]] || exit 0
    folder="$HOME/$selected"
fi
folder="${folder%/}"
label="$(basename "$folder")"

# Reuse a session with the same label (matches go_folder in rex/init.lua), else create one.
session_id="$("$REX" ls --json | jq -r --arg l "$label" '[.sessions[] | select(.label == $l)][0].session_id // empty')"
if [[ -z $session_id ]]; then
    session_id="$("$REX" new "$label" -c "$folder" --window zsh --json | jq -er '.session_id')" || {
        echo "rex new failed for $folder" >&2; sleep 3; exit 1; }
fi

# Show it in the Mac app (REX_CLIENT overrides the choice).
client="${REX_CLIENT:-$("$REX" client ls --json | jq -r '[.clients[] | select(.info.kind == "app" and .info.platform == "macos")][0].client_id // empty')}"
"$REX" ${client:+-C "$client"} do session.select session_id="$session_id"
