--[[raymarch
name = "Screen Overload"
description = "Pile up cursor effects, open Hemogram, then resume Spotify in Bloodrop theater. Escape or run again to stop the buildup."
symbol = "fireworks"
output = "silent"
timeout = 120
]]

-- Seconds per entrance. Hemogram gets one more beat before Spotify and Bloodrop.
local beat = 6
assert(raymarch.exec({
    "/bin/bash", raymarch.directory .. "/lib/overload/run.sh", tostring(beat),
    "Octopus", "Coral Snake", "Candy Cane", "Tentacle", "Whip", "Flock"
}))
