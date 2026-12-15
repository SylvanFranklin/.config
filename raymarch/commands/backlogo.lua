--[[raymarch
name = "macos:proled:backlogo"
description = "Toggle the glowing Apple logo on the back of the MacBook Pro display. Turn the lid light off or restore automatic illumination."
symbol = "apple.logo"
output = "notify"
timeout = 120
]]
-- Use the optional sudoers rule when installed, otherwise ask macOS for approval.
-- https://support.apple.com/en-us/149248
local task = assert(io.popen([=[
if [ -f /private/etc/sudoers.d/raymarch-backlogo ]; then
    logo_defaults() {
        /usr/bin/sudo -kn /usr/bin/defaults "$@"
    }
    if mode=$(logo_defaults read com.apple.CoreBrightness LEBacklightMode 2>/dev/null) && [ "$mode" = 0 ]; then
        logo_defaults delete com.apple.CoreBrightness LEBacklightMode || exit 1
        echo 'Apple logo lighting restored'
    else
        logo_defaults write com.apple.CoreBrightness LEBacklightMode -int 0 || exit 1
        echo 'Apple logo lighting off'
    fi
    exit 0
fi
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
assert(task:close(), result ~= "" and result or "Could not change logo lighting. Check the raymarch-backlogo sudoers rule.")
return result
