#!/bin/bash
# Log each change of the process that holds macOS secure keyboard input.
# Log: ~/Library/Logs/secure-input.log
log="$HOME/Library/Logs/secure-input.log"
last=""
while :; do
  pid=$(ioreg -l -d 1 -w 0 | sed -n 's/.*"kCGSSessionSecureInputPID"=\([0-9]*\).*/\1/p' | head -1)
  if [ "$pid" != "$last" ]; then
    if [ -n "$pid" ]; then
      holder=$(ps -o comm= -p "$pid")
      front=$(lsappinfo info -only name "$(lsappinfo front)" | cut -d'"' -f4)
      echo "$(date '+%F %T') ON  pid=$pid holder=$holder front=$front" >> "$log"
    else
      echo "$(date '+%F %T') OFF" >> "$log"
    fi
    last=$pid
  fi
  sleep 2
done
