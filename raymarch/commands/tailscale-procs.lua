--[[raymarch
name = "tailscale:procs"
description = "List the dev servers and web services running on your Tailscale machines. Open one or copy its link."
symbol = "network"
argument = "Filter servers"
output = "items"
refresh = 60
favicons = true
]]
-- Each row shows the page title and its machine. Links stay out of the list.

-- Machines that answer SSH give their exact Tailscale Serve list: DNS label = SSH host.
local ssh = {["sylvans-mac-mini"] = "mini"}
-- Names for pages whose own title is wrong or not clear: "DNS label:port".
local names = {["sylvans-mac-mini:5056"] = "Seerr"}
-- Ports to try on every online machine, for servers that Tailscale Serve does not list.
local ports = {80, 443, 1234, 1313, 1420, 3000, 3001, 3002, 3003, 3010, 3012, 3333, 4000, 4173, 4200, 4321,
    5000, 5001, 5173, 5174, 5175, 5176, 5317, 5500, 6006, 7860, 8000, 8001, 8080, 8081, 8085, 8443, 8787,
    8888, 9000, 9090, 9443}

local function find(paths)
    for _, path in ipairs(paths) do
        local f = io.open(path)
        if f then f:close() return path end
    end
    error("Not found: " .. paths[1])
end

local function quote(s) return "'" .. s:gsub("'", "'\\''") .. "'" end

local tailscale = find {"/opt/homebrew/bin/tailscale", "/usr/local/bin/tailscale",
    "/Applications/Tailscale.app/Contents/MacOS/Tailscale"}
local jq = find {"/usr/bin/jq", "/opt/homebrew/bin/jq"}

local function query(command, filter)
    return raymarch.exec({"/bin/sh", "-c", command .. " 2>/dev/null | " .. quote(jq) .. " -r " .. quote(filter)}) or ""
end

-- Online computers. Phones do not run servers.
local machines, hosts = {}, {}
local status = query(quote(tailscale) .. " status --json",
    [[.Self as $me | ($me, (.Peer // {} | .[])) | select(.Online and .OS != "iOS" and .OS != "android")
      | [(.DNSName | rtrimstr(".")), .HostName, (.DNSName == $me.DNSName)] | @tsv]])
for host, name, me in status:gmatch("([^\t\n]+)\t([^\t\n]*)\t(%a+)") do
    machines[host] = name
    hosts[#hosts + 1] = {host = host, label = host:match("^[^.]+"), me = me == "true"}
end
if #hosts == 0 then error("Tailscale is not running") end

local urls, known = {}, {}
local function add(url)
    if not known[url] then
        known[url] = true
        urls[#urls + 1] = url
    end
end

-- Foreground holds the servers of a "tailscale serve" that runs in a terminal.
local served = [[., (.Foreground // {} | .[]) | .TCP as $tcp | .Web // {} | to_entries[]
    | .key as $at | ($at | split(":") | last) as $port
    | (if $tcp[$port].HTTPS then "https://" else "http://" end) as $scheme
    | .value.Handlers // {} | keys[] | $scheme + $at + .]]
for _, h in ipairs(hosts) do
    local command
    if h.me then command = quote(tailscale) .. " serve status --json"
    elseif ssh[h.label] then
        command = "/usr/bin/ssh -n -o BatchMode=yes -o ConnectTimeout=2 " .. quote(ssh[h.label])
            .. " /opt/homebrew/bin/tailscale serve status --json"
    end
    if command then for url in query(command, served):gmatch("[^\n]+") do add(url) end end
    for _, port in ipairs(ports) do
        add("https://" .. h.host .. ":" .. port .. "/")
        add("http://" .. h.host .. ":" .. port .. "/")
    end
end

-- Get all pages at the same time. Ports with no server fail immediately.
local dir = assert(raymarch.exec({"/usr/bin/mktemp", "-d"})):gsub("%s+$", "")
local config = assert(io.open(dir .. "/config", "w"))
for i, url in ipairs(urls) do
    config:write(('url = "%s"\noutput = "%s/%d"\n'):format(url, dir, i))
end
config:close()
local curl = assert(io.popen("/usr/bin/curl -q -sLZ --parallel-immediate --parallel-max 300 --connect-timeout 1.5 -m 4"
    .. " -w '%{urlnum}\\t%{http_code}\\t%header{server}\\n' -K " .. quote(dir .. "/config") .. " 2>/dev/null"))
local replies = curl:read("a")
curl:close()

local entities = {amp = "&", lt = "<", gt = ">", quot = '"', apos = "'", nbsp = " ", mdash = "—", ndash = "–", middot = "·"}
local function decode(s)
    s = s:gsub("&#(%d+);", function(n) return utf8.char(tonumber(n)) end)
    s = s:gsub("&#[xX](%x+);", function(n) return utf8.char(tonumber(n, 16)) end)
    return (s:gsub("&(%a+);", entities):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

local function page(i)
    local f = io.open(dir .. "/" .. i, "rb")
    if not f then return "" end
    local html = f:read(262144) or ""
    f:close()
    return html
end

local function title(i)
    local text = page(i):match("<[tT][iI][tT][lL][eE][^>]*>(.-)</")
    text = text and decode(text)
    if text ~= "" then return text end
end

-- A Serve port also answers plain HTTP with an error, so HTTPS wins.
local found = {}
for num, code, server in replies:gmatch("(%d+)\t(%d+)\t([^\n]*)\n") do
    local i, status = math.tointeger(num) + 1, math.tointeger(code)
    -- 5xx: Serve is on but the server behind it is not running. AirTunes is the macOS AirPlay receiver.
    local scheme, host, port, path = urls[i]:match("^(https?)://([^:/]+):(%d+)(.*)$")
    -- Serve gives this page when it is on but has nothing at this path.
    local blank = status == 404 and scheme == "https" and page(i) == "404 page not found\n"
    if status >= 200 and status < 500 and status ~= 400 and not blank and not server:find("AirTunes", 1, true) then
        local key = host .. ":" .. port .. path
        if not found[key] or scheme == "https" then
            local short = host:match("^[^.]+") .. ":" .. port
            found[key] = {
                title = names[short] or title(i) or "Port " .. port,
                label = machines[host],
                url = urls[i]:gsub("^(https://[^:/]+):443/", "%1/"):gsub("^(http://[^:/]+):80/", "%1/"),
            }
        end
    end
end
raymarch.exec({"/bin/rm", "-rf", dir})

local rows = {}
for _, row in pairs(found) do
    row.actions = {{title = "Open", url = row.url}, {title = "Copy Link", copy = row.url}}
    rows[#rows + 1] = row
end
table.sort(rows, function(a, b)
    if a.label ~= b.label then return a.label < b.label end
    if a.title:lower() ~= b.title:lower() then return a.title:lower() < b.title:lower() end
    return a.url < b.url
end)
if #rows == 0 then return {{title = "No servers are running", label = "Tailscale"}} end
return rows
