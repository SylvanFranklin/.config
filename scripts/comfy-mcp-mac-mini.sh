#!/bin/bash
set -euo pipefail
exec /usr/bin/ssh -T -o BatchMode=yes -o ConnectTimeout=10 -o ServerAliveInterval=30 -o ServerAliveCountMax=3 mini /Users/sylvan/.config/comfy-mcp/start.sh
