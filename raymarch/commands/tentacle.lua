--[[raymarch
name = "cursor:tentacle_toggle"
symbol = "cursorarrow.rays"
output = "silent"
]]
-- Opening a running Tentacle sends its reopen event and toggles the overlay.
local ok = os.execute([[/usr/bin/open -g "$HOME/tentacle/Tentacle.app"]])
if not ok then error("Could not open ~/tentacle/Tentacle.app") end
