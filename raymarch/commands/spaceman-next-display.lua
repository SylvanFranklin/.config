--[[raymarch
name = "spaceman:window_to_next_display"
description = "Move the focused window to the next monitor with Spaceman."
symbol = "rectangle.2.swap"
output = "silent"
]]
local ok = os.execute([[/bin/sh "$HOME/.config/scripts/spaceman-window-to-next-display.sh"]])
if not ok then error("Could not move window to next display") end
