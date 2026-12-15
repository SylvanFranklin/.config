--[[raymarch
name = "Copy ISO Date"
description = "Copy today’s date to the clipboard in ISO format, YYYY-MM-DD."
symbol = "calendar"
output = "copy"
]]
return os.date("%Y-%m-%d")
