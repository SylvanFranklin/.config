--[[raymarch
name = "cursor:effects"
description = "Choose a snake, octopus, flock, or tentacle animation that follows the mouse pointer, or turn cursor effects off."
symbol = "cursorarrow.rays"
choices = ["Tentacle", "Octopus", "Flock", "Coral Snake", "Green Tree Python", "Milk Snake", "California Kingsnake", "Copperhead", "None"]
choice_preference = "local.sylvan.Tentacle:SelectedEffect"
output = "silent"
]]
local effect = raymarch.query:gsub(" ", "-")
assert(effect:match("^[A-Za-z-]+$"), "Invalid cursor effect")
local ok = os.execute([[/usr/bin/open -g -a "$HOME/tentacle/Tentacle.app" sylvan-tentacle://effects/]] .. effect)
if not ok then error("Could not set cursor effect") end
