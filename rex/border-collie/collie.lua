-- The Herdr border collie, ported to Rex. Run it in a pane with:
--   rex do --all ~/.config/rex/border-collie/collie.lua
-- It draws the frames with the kitty graphics protocol. It lies down when no
-- agent works, crouches while agents work, and sits when an agent finished
-- unseen. Command Y (border_collie_go in init.lua) pats it.

local DIR = os.getenv("HOME") .. "/.config/rex/border-collie"
local agents = dofile(DIR .. "/agents.lua")
local TERMINAL = "com.superlogical.terminal"
local SELF = os.getenv("REX_BLOCK")

-- Timing from the Herdr mod, in milliseconds.
local TICK = 45
local transitionMs, frameMs = 800, 135
local patHoldMs, patMs, patFrameMs = 420, 520, 50
local clips = { sit = "rise-to-sit", crouch = "crouch" }

local function patFrame(t)
  if t < patFrameMs then return 1 end
  if t < 2 * patFrameMs then return 2 end
  if t < patHoldMs then return 3 end
  if t < patHoldMs + patFrameMs then return 2 end
  if t < patMs then return 1 end
  return nil
end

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

local out = io.stdout
local function emit(s) out:write(s); out:flush() end
local function gfx(keys, payload)
  emit("\27_G" .. keys .. (payload and (";" .. payload) or "") .. "\27\\")
end

-- Send every frame to the terminal once; the terminal reads each PNG file.
local ids, nextId = {}, 100
local function load(clip, count)
  for i = 0, count - 1 do
    local name = string.format("%s/%03d", clip, i)
    nextId = nextId + 1
    ids[name] = nextId
    gfx("a=t,q=2,f=100,t=f,i=" .. nextId, b64(DIR .. "/" .. name .. ".png"))
  end
end
load("alert-rest", 20); load("crouch", 10); load("rise-to-sit", 10)
load("pat-lie", 4); load("pat-sit", 4); load("pat-crouch", 4)

-- Fit a square image in the pane, centered.
local cols, rows, col0, row0 = 1, 1, 1, 1
local function measure()
  local s = rex.block.call(TERMINAL, "size", { block_id = SELF })
  if not s or not s.columns then return end
  local cw, ch = s.cell_width_px or 1, s.cell_height_px or 2
  local side = math.min(s.columns * cw, s.rows * ch)
  cols = math.max(1, math.floor(side / cw))
  rows = math.max(1, math.floor(side / ch))
  col0 = math.floor((s.columns - cols) / 2) + 1
  row0 = math.floor((s.rows - rows) / 2) + 1
end

local shown, shownSize
local function show(name)
  local id = ids[name]
  local size = cols .. "x" .. rows .. "@" .. col0 .. "," .. row0
  if not id or (id == shown and size == shownSize) then return end
  if shown and size ~= shownSize then -- also after a forced redraw
    -- A new size or place: remove every placement and start again.
    gfx("a=d,d=a,q=2")
    emit("\27[2J")
    shown = nil
  end
  emit(string.format("\27[%d;%dH", row0, col0))
  gfx(string.format("a=p,q=2,i=%d,p=1,c=%d,r=%d,C=1", id, cols, rows))
  -- Remove the previous frame after the new one is up, so nothing flashes.
  if shown and shown ~= id then gfx("a=d,d=i,q=2,i=" .. shown) end
  shown, shownSize = id, size
end

-- Pose state, as in the Herdr mod.
local now = 0
local pose, amount = "lie", 0
local wanted = "lie"
local patAt

local function refresh()
  wanted = agents.wanted_pose(agents.scan())
end

local function step()
  local delta = TICK / transitionMs
  if amount == 0 then pose = wanted end
  local goal = (pose ~= "lie" and pose == wanted) and 1 or 0
  if amount < goal then amount = math.min(goal, amount + delta)
  elseif amount > goal then amount = math.max(goal, amount - delta) end
  if amount == 0 then pose = wanted end
end

local function render()
  local still = amount <= 0 and "lie" or (amount >= 1 and pose or nil)
  local pat = patAt and patFrame(now - patAt) or nil
  if pat and still then
    show(string.format("pat-%s/%03d", still, pat))
  elseif pose == "lie" or amount <= 0 then
    show(string.format("alert-rest/%03d", math.floor(now / frameMs) % 20))
  else
    show(string.format("%s/%03d", clips[pose], math.min(9, math.floor(amount * 10))))
  end
end

emit("\27[?25l\27[2J")
measure()
refresh()

local ticks = 0
rex.every(TICK / 1000, function()
  now = now + TICK
  ticks = ticks + 1
  if ticks == 2 then
    -- rex do prints a "listening" line after the top level ends: clear it.
    emit("\27[2J"); shownSize = nil
  end
  local f = io.open(agents.PAT_FILE, "r")
  if f then f:close(); os.remove(agents.PAT_FILE); patAt = now end
  if ticks % 22 == 0 then measure(); refresh() end
  step()
  render()
end)

-- Change pose as soon as an agent reports a new status.
rex.on("terminal.program_status_changed", function() refresh() end)
rex.on("terminal.program_status_removed", function() refresh() end)
