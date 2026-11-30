#!/bin/bash
# Remove unused Homebrew packages from the Mac mini server.
# Audit date: 2026-11-30. Run from this Mac:
#   ssh sylvan@Sylvans-mac-mini.local 'bash -s' < ~/.config/scripts/mac-mini-brew-prune.sh
#
# Keep: node, typst, webp, tailscale CLI (StormySeas
# studio install.sh needs it on PATH), cloudflared, colima, docker*, navidrome.
set -euo pipefail
export PATH=/opt/homebrew/bin:$PATH HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1

df -h /System/Volumes/Data | tail -1

# The tailscaled LaunchAgent fails with exit 1 and KeepAlive restarts it again and again.
# Tailscale.app supplies the daemon. Keep the formula only for its CLI.
brew services stop tailscale || true

# No user and no dependent formula. Nothing on the server calls these.
#   go, pyenv (no versions), pipx (no apps), python@3.14 and python@3.12 (no venv; ComfyUI removed),
#   helm/stern/kubernetes-cli (the k3s "default" Colima profile is stopped),
#   libnghttp3/libngtcp2 (libraries marked as "on request" by mistake).
brew uninstall go pyenv pipx python@3.14 python@3.12 helm stern kubernetes-cli libnghttp3 libngtcp2 || true
brew autoremove

# Taps with no installed package.
brew untap derailed/k9s oven-sh/bun || true

brew upgrade navidrome
launchctl kickstart -k "gui/$(id -u)/com.navidrome.server"

brew cleanup -s --prune=all

df -h /System/Volumes/Data | tail -1
echo "Leaves: $(brew leaves -r | tr '\n' ' ')"
