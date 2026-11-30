#!/bin/bash
# Set macOS power and update settings for maximum uptime on the Mac mini server.
# These settings need root. Run from this Mac (it asks for the sudo password):
#   ssh -t sylvan@Sylvans-mac-mini.local 'sudo bash -s' < ~/.config/scripts/mac-mini-server-settings.sh
# Set SPOTLIGHT_OFF=1 to also stop Spotlight indexing (less CPU, disk and memory use):
#   ssh -t sylvan@Sylvans-mac-mini.local 'sudo SPOTLIGHT_OFF=1 bash -s' < ...
set -euo pipefail

# Never sleep. Start again after a power failure or a freeze. Keep wake-on-LAN and TCP keepalive.
# The display setting does not change, because the theatre player uses the display.
pmset -a sleep 0 disksleep 0 standby 0 powernap 0 autorestart 1 womp 1 tcpkeepalive 1 ttyskeepawake 1
systemsetup -setrestartfreeze on
systemsetup -setremotelogin on >/dev/null 2>&1 || true

# Do not install macOS updates (and restart) automatically. Download them, and keep
# security data and critical updates on. Install macOS updates at a time you choose.
defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticDownload -bool true
defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticallyInstallMacOSUpdates -bool false
defaults write /Library/Preferences/com.apple.SoftwareUpdate CriticalUpdateInstall -bool true
defaults write /Library/Preferences/com.apple.SoftwareUpdate ConfigDataInstall -bool true
defaults write /Library/Preferences/com.apple.commerce AutoUpdate -bool false

if [[ "${SPOTLIGHT_OFF:-0}" == 1 ]]; then
  mdutil -a -i off
fi

echo "== pmset"; pmset -g custom
echo "== restart after freeze"; systemsetup -getrestartfreeze
echo "== last shutdown causes (0/5 = normal, negative = power loss, panic or forced)"
log show --style compact --predicate 'eventMessage contains "Previous shutdown cause"' --last 45d 2>/dev/null | tail -10
