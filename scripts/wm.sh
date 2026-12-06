#!/bin/bash
# Switch the window manager between AeroSpace and dinky. Only one runs at a time.
#   wm.sh toggle | aerospace | dinky | status
#   wm.sh boot     AeroSpace runs this at startup: it gives control to dinky if dinky was last.
# The last choice is in ~/.local/state/wm, so it survives a login.

set -uo pipefail
export PATH="$HOME/.local/bin:/opt/homebrew/bin:$PATH"

state_file="${XDG_STATE_HOME:-$HOME/.local/state}/wm"
dinky_app="${DINKY_APP:-$HOME/Dinky/build/dinky.app}"
dinky_proc='dinky\.app/Contents/MacOS/dinky$'

aerospace_running() { pgrep -xq AeroSpace; }
dinky_running() { pgrep -qf "$dinky_proc"; }

current() {
    if dinky_running; then echo dinky
    elif aerospace_running; then echo aerospace
    else echo none
    fi
}

wait_gone() {
    for _ in {1..50}; do
        "$1" || return 0
        sleep 0.1
    done
    return 1
}

stop_aerospace() {
    aerospace_running || return 0
    aerospace enable off >/dev/null 2>&1 || true   # brings hidden windows back on screen
    pkill -x AeroSpace
    wait_gone aerospace_running || pkill -9 -x AeroSpace
}

stop_dinky() {
    dinky_running || return 0
    pkill -f "$dinky_proc"                          # on TERM, dinky restores frames and Spaces
    wait_gone dinky_running || pkill -9 -f "$dinky_proc"
}

start_dinky() {
    [[ -d "$dinky_app" ]] || { echo "wm: $dinky_app not found; run 'just install' in ~/Dinky" >&2; return 1; }

    # dinky needs a fixed Space order.
    if [[ "$(defaults read com.apple.dock mru-spaces 2>/dev/null)" != 0 ]]; then
        defaults write com.apple.dock mru-spaces -bool false
        killall Dock
        sleep 2
    fi

    stop_aerospace
    open -g "$dinky_app"
}

start_aerospace() {
    stop_dinky
    open -g -a AeroSpace
}

switch_to() {
    mkdir -p "$(dirname "$state_file")"
    case "$1" in
        dinky) start_dinky && echo dinky >"$state_file" ;;
        aerospace) echo aerospace >"$state_file"; start_aerospace ;;
    esac
}

cmd="${1:-status}"

# A switch stops the window manager that started this script. Run apart from it.
if [[ "$cmd" != status && -z "${WM_DETACHED:-}" ]]; then
    WM_DETACHED=1 nohup "$0" "$@" >/dev/null 2>&1 &
    exit 0
fi

case "$cmd" in
    status)
        echo "running: $(current), last: $(cat "$state_file" 2>/dev/null || echo aerospace)"
        ;;
    dinky | aerospace)
        switch_to "$cmd"
        ;;
    toggle)
        if [[ "$(current)" == dinky ]]; then switch_to aerospace; else switch_to dinky; fi
        ;;
    boot)
        [[ "$(cat "$state_file" 2>/dev/null)" == dinky ]] && switch_to dinky
        ;;
    *)
        echo "usage: wm.sh toggle | aerospace | dinky | status | boot" >&2
        exit 1
        ;;
esac
