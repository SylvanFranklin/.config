#!/bin/bash
# Sets the terminal title to a short form of the latest prompt.
# Claude Code and Codex call this from their UserPromptSubmit hooks.
# Write nothing to stdout: hook stdout can become model context.

export LC_ALL=en_US.UTF-8
input=$(cat)
prompt=$(printf '%s' "$input" | /usr/bin/env jq -r '.prompt // empty' 2>/dev/null) || exit 0
[[ -n "$prompt" ]] || exit 0

# Claude also sends background task results through UserPromptSubmit. Keep the
# current task title when those machine-generated messages arrive.
first_line=${prompt%%$'\n'*}
if [[ "$first_line" =~ ^[[:space:]]*\<task-notification\>[[:space:]]*$ ]]; then
    exit 0
fi

# First non-empty line, control characters removed, spaces collapsed.
title=$(printf '%s\n' "$prompt" | LC_ALL=C tr -d '\000-\010\013-\037\177' | awk 'NF { $1 = $1; print; exit }')
[[ -n "$title" ]] || exit 0

max=48
if (( ${#title} > max )); then
    cut=${title:0:max}
    [[ "${cut% *}" != "$cut" ]] && cut=${cut% *}
    title="${cut}…"
fi

# Hooks run without a controlling terminal, so find the tty of the agent process.
pid=$$
tty=
while [[ -n "$pid" && "$pid" -gt 1 ]]; do
    t=$(ps -o tty= -p "$pid" 2>/dev/null | tr -d ' ')
    if [[ -n "$t" && "$t" != "??" ]]; then tty=/dev/$t; break; fi
    pid=$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')
done
[[ -n "$tty" && -w "$tty" ]] || exit 0

printf '\033]0;%s\007' "$title" > "$tty" 2>/dev/null || true
exit 0
