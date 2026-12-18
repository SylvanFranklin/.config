#!/bin/bash
set -e
# Spaceman restores parked windows before reporting a successful pause.
if pgrep -x spaceman-agent >/dev/null; then
  /opt/homebrew/bin/spaceman ctl pause
  /opt/homebrew/bin/spaceman ctl quit
fi
open -a AeroSpace
/opt/homebrew/bin/aerospace enable on
