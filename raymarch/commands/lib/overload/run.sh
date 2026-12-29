#!/bin/bash
set -eu
cd "$(dirname "$0")"
cache="$HOME/Library/Caches/dev.raymarch.Raymarch/overload"
mkdir -p "$cache"
# A second invocation cancels the first, including during a cold build.
if ! /usr/bin/shlock -f "$cache/lock" -p $$; then
    touch "$cache/stop"
    exit 0
fi
trap 'rm -f "$cache/lock" "$cache/stop" "$cache/show.$$"' EXIT
rm -f "$cache/stop"

fx="$HOME/raymarch/extensions/cursor-fx"
arch="$(uname -m)"
core="$fx/.build/blood/$arch"
if [[ ! -x "$fx/Tools/compile.sh" ]]; then
    echo "Screen Overload needs the Raymarch Cursor FX checkout at $fx." >&2
    exit 1
fi
for file in "$fx"/{package.blood,Core/*.blood,Tools/core.sh}; do
    if [[ ! -f "$core/CursorFX.h" || "$file" -nt "$core/libCursorFX.dylib" ]]; then
        BLOOD="$HOME/.blood/bin/blood" "$fx/Tools/core.sh" "$arch"
        break
    fi
done
sources=(
    "$HOME"/raymarch/Sources/RaymarchCore/{TOML,KeyCombo}.swift
    "$fx"/Sources/{Arm,Blood,CandyCane,Drawing,Flock,Motion,Octopus,Whip}.swift
    *.swift
)
for file in "${sources[@]}" "$core/CursorFX.h" "$core/libCursorFX.dylib" run.sh "$fx/Tools/compile.sh"; do
    if [[ ! -x "$cache/show" || "$file" -nt "$cache/show" ]]; then
        "$fx/Tools/compile.sh" "$arch" "$core" "$core" -O -whole-module-optimization \
            "${sources[@]}" -o "$cache/show.$$"
        mv "$cache/show.$$" "$cache/show"
        break
    fi
done

if [[ ! -e "$cache/stop" ]]; then
    "$cache/show" "$cache/stop" "$@"
fi
