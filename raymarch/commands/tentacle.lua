--[[raymarch
name = "cursor:effects"
description = "Choose a candy cane, whip, snake, octopus, flock, or tentacle that follows the pointer, or turn cursor effects off."
symbol = "cursorarrow.rays"
choices = ["Tentacle", "Octopus", "Flock", "Coral Snake", "Whip", "Candy Cane", "None"]
choice_preference = "local.sylvan.Tentacle:SelectedEffect"
output = "silent"
]]
local effect = raymarch.query:gsub(" ", "-")
assert(effect:match("^[A-Za-z-]+$"), "Invalid cursor effect")
local ok = os.execute([[/usr/bin/open -g -a "$HOME/tentacle/Tentacle.app" sylvan-tentacle://effects/]] .. effect)
if not ok then error("Could not set cursor effect") end
