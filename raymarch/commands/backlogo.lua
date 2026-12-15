--[[raymarch
name = "macos:proled:backlogo"
description = "Toggle the glowing Apple logo on the back of the MacBook Pro display. Turn the lid light off or restore automatic illumination."
symbol = "apple.logo"
output = "notify"
timeout = 120
]]
-- Apple documents this as a system-wide preference. Read and change it
-- under the same administrator account in one authorization prompt.
-- https://support.apple.com/en-us/149248
local task = assert(io.popen([=[
/usr/bin/osascript -s o <<'APPLESCRIPT'
try
    do shell script "set -e
domain=com.apple.CoreBrightness
key=LEBacklightMode
if mode=$(/usr/bin/defaults read $domain $key 2>/dev/null) && [ \"$mode\" = 0 ]; then
    /usr/bin/defaults delete $domain $key
    echo 'Apple logo lighting restored'
else
    /usr/bin/defaults write $domain $key -int 0
    echo 'Apple logo lighting off'
fi" with administrator privileges
on error number -128
    return "Apple logo unchanged"
end try
APPLESCRIPT
]=]))
local result = task:read("a")
assert(task:close(), result)
return result
