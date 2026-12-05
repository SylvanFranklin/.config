#!/bin/sh
# Runs sidebar.lua in this pane and hands it the pane's clicks: a script that
# rex do runs can't read its terminal, so this shell reads it (raw, with the
# mouse reports that sidebar.lua asks for) and passes it on through a FIFO,
# one report per line.
dir=$(dirname "$0")
rex="$HOME/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
[ -x "$rex" ] || rex=rex
fifo="${TMPDIR:-/tmp}/rex-sidebar-$$"
mkfifo "$fifo" || exit 1
trap 'rm -f "$fifo"' EXIT
"$rex" do --all "$dir/sidebar.lua" "fifo=$fifo" </dev/null &
sleep 0.3
stty raw -echo
perl -e '$|=1; while (sysread(STDIN, $b, 256)) { $b =~ s/([Mm])/$1\n/g; print $b }' > "$fifo"
