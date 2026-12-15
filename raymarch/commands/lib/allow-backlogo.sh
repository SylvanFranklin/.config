#!/bin/sh
# Run as your normal account. Only installation of the rule needs sudo.
set -eu
user=$(/usr/bin/id -un)
case "$user" in
    root|[!a-zA-Z_]*|*[!a-zA-Z0-9_-]*) echo "Run as your normal macOS account" >&2; exit 1 ;;
esac
rule=/private/etc/sudoers.d/raymarch-backlogo
tmp=$(/usr/bin/mktemp)
trap 'rm -f "$tmp"' EXIT
cat > "$tmp" <<RULE
$user ALL=(root) NOPASSWD: /usr/bin/defaults read com.apple.CoreBrightness LEBacklightMode, /usr/bin/defaults write com.apple.CoreBrightness LEBacklightMode -int 0, /usr/bin/defaults delete com.apple.CoreBrightness LEBacklightMode
RULE
/usr/sbin/visudo -cf "$tmp"
if [ -e "$rule" ]; then
    echo "$rule already exists. Leaving it unchanged." >&2
    exit 1
fi
/usr/bin/sudo /usr/bin/install -o root -g wheel -m 0440 "$tmp" "$rule"
if ! /usr/bin/sudo /usr/sbin/visudo -c | /usr/bin/grep -F 'sudoers.d/raymarch-backlogo: parsed OK'; then
    /usr/bin/sudo /bin/rm -f "$rule"
    echo "Could not verify the sudoers include. Removed the rule." >&2
    exit 1
fi
echo "Password-free Apple logo control enabled for $user."
