-- Herdr's sidebar (the spaces and spaces-agents mods), drawn in a Rex pane:
-- the border collie, then every session as a space named by its folder, with its
-- agents numbered under it. Click a row to go there. Run it with sidebar.sh,
-- which passes it the pane's clicks; init.lua's herdr_sidebar action opens it
-- at the left of the tab.

local HOME = os.getenv("HOME")
local model = dofile(HOME .. "/.config/rex/sidebar/model.lua")
local collie = dofile(HOME .. "/.config/rex/border-collie/agents.lua")
local COLLIE = HOME .. "/.config/rex/border-collie"
local TERMINAL = "com.superlogical.terminal"
local SELF = os.getenv("REX_BLOCK")
local REX = HOME .. "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"

local out = io.stdout
local function emit(s) out:write(s); out:flush() end

-- Herdr's colors: dim headers, yellow while working, blue when done, white else.
local DIM, MUTED, RESET, BOLD = "\27[38;5;245m", "\27[38;5;250m", "\27[0m", "\27[1m"
local SELECTED = "\27[48;5;236m"
local STATE = { working = "\27[33m", done = "\27[34m", blocked = "\27[31m", error = "\27[31m" }
local ICON = { ["claude-code"] = "\27[38;5;173m✳", claude = "\27[38;5;173m✳", codex = "\27[38;5;111m◎" }
local SPIN = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }

-- The collie, drawn with the kitty graphics protocol (as collie.lua does).
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function b64(s)
  return ((s:gsub(".", function(c)
    local r, b = "", c:byte()
    for i = 8, 1, -1 do r = r .. (b % 2 ^ i - b % 2 ^ (i - 1) > 0 and "1" or "0") end
    return r
  end) .. "0000"):gsub("%d%d%d?%d?%d?%d?", function(x)
    if #x < 6 then return "" end
    local c = 0
    for i = 1, 6 do c = c + (x:sub(i, i) == "1" and 2 ^ (6 - i) or 0) end
    return B64:sub(c + 1, c + 1)
  end) .. ({ "", "==", "=" })[#s % 3 + 1])
end
local function gfx(keys, payload) emit("\27_G" .. keys .. (payload and (";" .. payload) or "") .. "\27\\") end
-- Herdr's pair: the brown dog behind, offset right; the black one in front, offset down.
local POSES = { lie = "alert-rest/000", crouch = "crouch/009", sit = "rise-to-sit/009" }
local SIZE, BACK_X, FRONT_Y = 175, 48, 12

local cols, rows, art, cw, ch = 30, 40, 5, 10, 20
local shownPose, shownArt
local function measure()
  local s = rex.block.call(TERMINAL, "size", { block_id = SELF })
  if s and s.columns then
    if s.columns ~= cols or s.rows ~= rows then
      -- The terminal reflows old text on a resize: start from a clear screen.
      emit("\27[2J"); shownPose = nil
    end
    cols, rows = s.columns, s.rows
    cw, ch = s.cell_width_px or 10, s.cell_height_px or 20
    -- The pair is at most 60% of the pane's width and a fifth of its height.
    local px = math.min(cols * cw * 0.6 / (1 + BACK_X / SIZE), rows * ch / 5)
    art = math.max(2, math.floor(px / ch))
  end
end

-- Draw the pair. The terminal drops images with no place on screen when it
-- clears, so each dog is sent again (a=T) every time it is placed.
local function dogs(pose)
  gfx("a=d,d=A,q=2")
  local side = art * ch -- one dog's side in pixels
  local back, front = math.floor(side * BACK_X / SIZE), math.floor(side * FRONT_Y / SIZE)
  local left = math.max(0, math.floor((cols * cw - side - back) / 2))
  local function put(file, x, y, id, z)
    emit(string.format("\27[%d;%dH", math.floor(y / ch) + 1, math.floor(x / cw) + 1))
    gfx(string.format("a=T,q=2,f=100,t=f,i=%d,p=1,X=%d,Y=%d,c=%d,r=%d,z=%d,C=1",
      id, x % cw, y % ch, math.floor(side / cw), art, z), b64(file))
  end
  put(COLLIE .. "/brown/" .. POSES[pose] .. ".png", left + back, 0, 211, 0)
  put(COLLIE .. "/" .. POSES[pose] .. ".png", left, front, 212, 1)
end

-- Cut to the pane's width, counting characters, not bytes.
local function fit(text, width)
  if width <= 0 then return "" end
  local n, out = 0, {}
  for ch in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    n = n + 1
    if n > width then out[#out] = "…"; break end
    out[#out + 1] = ch
  end
  return table.concat(out), math.min(n, width)
end

local spaces, mine, tick = {}, nil, 0
local targets = {} -- screen row -> what a click there opens

local function scan()
  spaces = model.scan(SELF)
  mine = rex.session_id
end

local function render()
  local lines = {}
  targets = {}
  local function line(text, target, bg)
    lines[#lines + 1] = (bg or "") .. text .. "\27[K" .. RESET
    if target then targets[art + 1 + #lines] = target end
  end
  local function row(left, right, color, target, bg)
    local rw = right and 2 or 0
    local text, used = fit(left, cols - 1 - rw)
    line((bg or "") .. color .. " " .. text .. string.rep(" ", math.max(0, cols - 1 - rw - used))
      .. (right and (right .. " ") or ""), target, bg)
  end
  row("Spaces", nil, DIM)
  row("▭ This computer", nil, DIM)
  for _, s in ipairs(spaces) do
    local on = s.session_id == mine
    -- A long path wraps, as in Herdr, instead of losing its end.
    local name, width = s.path or s.label, math.max(1, cols - 2)
    local chars = {}
    for ch in name:gmatch("[%z\1-\127\194-\244][\128-\191]*") do chars[#chars + 1] = ch end
    for i = 1, math.max(1, #chars), width do
      row(table.concat(chars, "", i, math.min(#chars, i + width - 1)), nil, on and (BOLD .. "\27[37m") or MUTED,
        { session_id = s.session_id, window_id = s.active_window_id }, on and SELECTED or nil)
    end
    for _, a in ipairs(s.agents) do
      local mark = a.state == "working" and (STATE.working .. SPIN[tick % #SPIN + 1]) or " "
      line(" " .. mark .. " " .. (STATE[a.state] or "\27[37m") .. fit(a.n .. ":" .. a.title, cols - 6)
        .. "\27[" .. (cols - 1) .. "G" .. (ICON[a.app] or ""), a)
    end
  end
  -- The collie: its pose from the agents' states, centered above the list.
  local found = {}
  for _, s in ipairs(spaces) do for _, a in ipairs(s.agents) do found[#found + 1] = a end end
  local pose = collie.wanted_pose(found)
  if pose ~= shownPose or art ~= shownArt then
    dogs(pose)
    shownPose, shownArt = pose, art
  end
  local top = art + 2 -- the art's rows, then one blank
  local buf = { string.format("\27[%d;1H", top) }
  local room = math.max(0, rows - top)
  for i = 1, room + 1 do
    buf[#buf + 1] = (lines[i] or "\27[K") .. (i <= room and "\r\n" or "")
  end
  emit(table.concat(buf))
end

-- Go to what was clicked, in the Rex app.
local function app_client()
  local list = rex.call("client.list", {})
  for _, c in ipairs((list and list.clients) or {}) do
    if c.info and c.info.kind == "app" then return c.client_id end
  end
end
local function open(t)
  if t.block_id then rex.session.focus_block{ session_id = t.session_id, block_id = t.block_id } end
  local client = app_client()
  if not client then return end
  local args = { REX, "-C", client, "do", "session.select", "session_id=" .. t.session_id }
  if t.window_id then args[#args + 1] = "window_id=" .. t.window_id end
  rex.exec(args, { timeout = 5 })
end

-- Clicks: the terminal reports them (SGR mouse mode); sidebar.sh passes them on.
emit("\27[?25l\27[2J\27[?1000h\27[?1006h")
if rex.args.fifo then
  rex.exec.start({ "cat", rex.args.fifo }, {
    stdout = function(data)
      for b, y in data:gmatch("\27%[<(%d+);%d+;(%d+)M") do
        if b == "0" and targets[tonumber(y)] then open(targets[tonumber(y)]) end
      end
    end,
  })
end

measure(); scan(); render()
local ticks = 0
rex.every(0.12, function()
  ticks = ticks + 1
  tick = tick + 1
  if ticks == 2 then emit("\27[2J"); shownPose = nil end -- rex do prints a line after the top level ends
  if ticks % 25 == 0 then measure(); scan() end
  render()
end)
local function rescan() scan() end
for _, e in ipairs({ "terminal.program_status_changed", "terminal.program_status_removed", "terminal.title_changed",
  "terminal.pwd_changed", "session_created", "session_destroyed", "session_label_changed", "window_created",
  "window_closed", "terminal.size_changed" }) do
  rex.on(e, function() if e == "terminal.size_changed" then measure(); shownPose = nil end; rescan() end)
end
