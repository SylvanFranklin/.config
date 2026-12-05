-- Groups Rex tabs by folder, as Herdr groups them in spaces: each session is
-- named by a path, and a new tab moves to the session of the folder its first
-- terminal starts in. A tab stays put when you cd in it later. Runs all the time:
--   rex do --all ~/.config/rex/path-spaces.lua
-- (started at login, and again if it stops, by the launchd agent in
-- ~/.config/rex/com.superlogical.rex.path-spaces.plist, linked from ~/Library/LaunchAgents).

local HOME = os.getenv("HOME")
local TERMINAL = "com.superlogical.terminal"

-- "file:///Users/x/a" or "/Users/x/a" -> "~/a".
local function short(path)
  if not path or path == "" then return nil end
  path = path:gsub("^file://[^/]*", ""):gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
  path = path:gsub("/+$", "")
  if path == "" then return "/" end
  if path == HOME then return "~" end
  if path:sub(1, #HOME + 1) == HOME .. "/" then return "~" .. path:sub(#HOME + 1) end
  return path
end

-- The first block of a window's tiled layout, left to right.
local function first(window)
  local node
  for _, l in ipairs(window.layers or {}) do if l.kind == "tiled" then node = l.layout end end
  while node and not node.block_id do
    local s = node.split or node
    node = s.before
  end
  return node and node.block_id
end

-- A script sees a session only once attached to it.
local function view(sid)
  local v = rex.call("session.view", { session_id = sid })
  if v then return v end
  local a = rex.session.attach{ session_id = sid }
  return a and a.view
end

local function where(sid, bid)
  local p = rex.block.call(TERMINAL, "pwd", { session_id = sid, block_id = bid })
  if p and p.pwd and p.pwd ~= "" then return short(p.pwd) end
  local pr = rex.block.call(TERMINAL, "process", { session_id = sid, block_id = bid })
  return short(pr and ((pr.foreground and pr.foreground.cwd) or (pr.child and pr.child.cwd)))
end

local placed = {} -- window ID -> the path it was grouped under
local named = {} -- session ID -> its path, kept when an agent renames its session

local function group()
  local list = rex.call("session.list", {})
  local sessions, host = {}, {}
  for _, s in ipairs(list and list.sessions or {}) do
    local v = view(s.session_id)
    if v then
      local label = named[s.session_id] or s.label
      if label ~= s.label then rex.session.set_label{ session_id = s.session_id, label = label } end
      sessions[#sessions + 1] = { id = s.session_id, label = label, windows = v.windows or {} }
      if not host[label] then host[label] = s.session_id end
      if label:match("^[~/]") then named[s.session_id] = label end
    end
  end
  for _, s in ipairs(sessions) do
    local left = #s.windows
    for _, w in ipairs(s.windows) do
      if not placed[w.window_id] then
        local bid = first(w)
        local path = bid and where(s.id, bid)
        if path then
          placed[w.window_id] = path
          local to = host[path]
          if to and to ~= s.id then
            rex.call("session.transfer_window", { session_id = s.id, window_id = w.window_id, to_session_id = to })
            left = left - 1
          elseif not to and s.label ~= path and left == 1 then
            -- A session of its own tab: it becomes that folder's space.
            rex.session.set_label{ session_id = s.id, label = path }
            host[path] = s.id
            named[s.id] = path
          end
        end
      end
    end
    if left == 0 and #s.windows > 0 then rex.call("session.destroy", { session_id = s.id }) end
  end
end

group()
rex.every(2, group)
for _, e in ipairs({ "session_created", "window_created", "terminal.pwd_changed", "session_label_changed" }) do
  rex.on(e, function() rex.after(0.3, group) end)
end
