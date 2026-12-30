#!/bin/sh
set -eu
umask 077
cd "$(dirname "$0")"
cache="$HOME/Library/Caches/dev.raymarch.Raymarch"
mkdir -p "$cache"
bin="$cache/reverse-dictionary"
# Serialize a cold build and initial index generation across edits in the search box.
lock="$cache/reverse-dictionary.lock"
until /usr/bin/shlock -f "$lock" -p $$; do sleep .1; done
trap 'rm -f "$lock" "$bin.$$"' EXIT
for source in *.swift; do
    if [ ! -x "$bin" ] || [ "$source" -nt "$bin" ]; then
        /usr/bin/xcrun swiftc -O *.swift -o "$bin.$$"
        mv "$bin.$$" "$bin"
        break
    fi
done
"$bin"
