#!/bin/bash
# Set macOS power and update settings for maximum uptime on the Mac mini server.
# These settings need root and ask for passwords, so sudo needs a terminal.
# Do not pipe the script into ssh (then ssh cannot give sudo a terminal). Copy it, then run it:
#   scp ~/.config/scripts/mac-mini-server-settings.sh sylvan@Sylvans-mac-mini.local:/tmp/
#   ssh -t sylvan@Sylvans-mac-mini.local 'sudo bash /tmp/mac-mini-server-settings.sh'
# Set SPOTLIGHT_OFF=1 to also stop Spotlight indexing (less CPU, disk and memory use):
#   ssh -t sylvan@Sylvans-mac-mini.local 'sudo SPOTLIGHT_OFF=1 bash /tmp/mac-mini-server-settings.sh'
# The script is safe to run again. Run it again after FileVault decryption completes
# if the automatic login step fails the first time.
set -euo pipefail
SERVER_USER="${SERVER_USER:-sylvan}"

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

# Turn FileVault off. With FileVault on, the Mac stops at the unlock screen after a restart
# and no user service starts. Decryption continues in the background.
if fdesetup status | grep -q "FileVault is On"; then
  echo "== Turn FileVault off (type the password for $SERVER_USER)"
  fdesetup disable -user "$SERVER_USER"
fi
fdesetup status

# Log in automatically after a restart, so the LaunchAgents (game, tunnel, runner) start.
echo "== Turn automatic login on for $SERVER_USER (type the password for $SERVER_USER)"
if ! sysadminctl -autologin set -userName "$SERVER_USER" -password -; then
  echo "Automatic login failed. Wait for FileVault decryption to complete (fdesetup status), then run this script again."
fi
echo "Automatic login user: $(defaults read /Library/Preferences/com.apple.loginwindow autoLoginUser 2>/dev/null || echo none)"

echo "== pmset"; pmset -g custom
echo "== restart after freeze"; systemsetup -getrestartfreeze
echo "== last shutdown causes (0/5 = normal, negative = power loss, panic or forced)"
log show --style compact --predicate 'eventMessage contains "Previous shutdown cause"' --last 45d 2>/dev/null | tail -10
