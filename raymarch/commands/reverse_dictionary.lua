--[[raymarch
name = "words:reverse_dictionary"
description = "Find a forgotten word by describing its meaning or definition."
symbol = "text.magnifyingglass"
argument = "Describe a word  /  filter spellings"
output = "search"
timeout = 600
]]
if utf8.len(raymarch.query) < 3 then return {} end

-- The helper reads RAYMARCH_QUERY directly and writes a JSON array of matches.
-- Use the environment for the path as well, so neither value becomes shell code.
local ok = os.execute([[/bin/sh "$(dirname "$RAYMARCH_LUA_FILE")/lib/reverse/run.sh"]])
if not ok then error("Reverse dictionary lookup failed") end
