--[[raymarch
name = "cursor:effects"
symbol = "cursorarrow.rays"
choices = ["Tentacle", "Coral Snake", "Green Tree Python", "Milk Snake", "California Kingsnake", "Copperhead", "None"]
output = "silent"
]]
local effect = raymarch.query:gsub(" ", "-")
assert(effect:match("^[A-Za-z-]+$"), "Invalid cursor effect")
local ok = os.execute([[/usr/bin/open -g -a "$HOME/tentacle/Tentacle.app" sylvan-tentacle://effects/]] .. effect)
if not ok then error("Could not set cursor effect") end
