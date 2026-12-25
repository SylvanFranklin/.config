#!/bin/sh

# Herdr inherits the active pane's directory when opening the tab.
PATH="$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
export PATH

dir=$PWD
while :; do
  if [ -e "$dir/.jj" ]; then
    exec lazyjj
  fi
  if [ -e "$dir/.git" ]; then
    exec lazygit
  fi
  [ "$dir" = / ] && break
  dir=${dir%/*}
  [ -n "$dir" ] || dir=/
done

printf '%s\n' 'No Jujutsu or Git repository found in this directory.' >&2
exit 1
