--[[raymarch
name = "piracy:search"
description = "Filter saved media links by title and open a selected website."
symbol = "link"
argument = "Search media links"
output = "items"
]]
-- Keep private addresses out of the public dotfiles. One title and URL per line, tab-separated.
local rows = {}
for line in io.lines(raymarch.directory .. "/lib/piracy.local.tsv") do
    local title, url = line:match("^([^\t]+)\t(.+)$")
    assert(title and url, "Expected a title, tab, and URL")
    rows[#rows + 1] = {title = title, url = url}
end
return rows
