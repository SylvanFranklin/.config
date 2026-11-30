-- Option-D: show the macOS Dictionary definition of the selected text in a
-- popup by the pointer. Escape or a click outside closes it.
-- The lookup runs in ./define (built from define.swift on first load).

local M = {}
local dir = os.getenv("HOME") .. "/.config/hammerspoon"
local helper = dir .. "/define"
local WIDTH, MAX_HEIGHT = 440, 460

if not hs.fs.attributes(helper) then
  hs.execute(string.format("/usr/bin/swiftc -O %q -o %q", dir .. "/define.swift", helper))
end

-- One webview, made once and reused, so the popup appears at once.
local view = hs.webview.new({ x = 0, y = 0, w = WIDTH, h = 200 })
  :windowStyle({ "borderless", "nonactivating" })
  :transparent(true)
  :shadow(true)
  :level(hs.drawing.windowLevels.popUpMenu)
  :allowTextEntry(false)

local escape, clicks

local function close()
  view:hide()
  if escape then escape:disable() end
  if clicks then clicks:stop() end
end

local function place(height)
  local mouse = hs.mouse.absolutePosition()
  local screen = hs.mouse.getCurrentScreen():frame()
  local x = math.max(screen.x + 8, math.min(mouse.x - WIDTH / 2, screen.x + screen.w - WIDTH - 8))
  local y = mouse.y + 18
  if y + height > screen.y + screen.h - 8 then y = math.max(screen.y + 8, mouse.y - height - 18) end
  view:frame({ x = x, y = y, w = WIDTH, h = height })
end

local function show(html)
  view:html(html)
  place(MAX_HEIGHT)
  view:show()
  escape:enable()
  clicks:start()
  -- Shrink to the content once it has laid out.
  view:evaluateJavaScript("document.getElementById('card').offsetHeight", function(h)
    if type(h) == "number" and h > 0 then place(math.min(h + 2, MAX_HEIGHT)) end
  end)
end

local function lookup(text)
  text = text and text:gsub("^%s+", ""):gsub("%s+$", "")
  if not text or text == "" or #text > 120 then
    hs.alert.show("Select a word first", 0.8)
    return
  end
  hs.task.new(helper, function(code, out)
    if code == 0 and out ~= "" then show(out) else hs.alert.show("No definition for “" .. text .. "”", 1) end
  end, { text }):start()
end

-- The selection: from accessibility when the app gives it, else copy it
-- (and put the clipboard back afterwards).
local function withSelection(callback)
  local element = hs.uielement.focusedElement()
  local ok, selected = pcall(function() return element and element:selectedText() end)
  if ok and selected and selected:match("%S") then return callback(selected) end
  local saved, count = hs.pasteboard.readAllData(), hs.pasteboard.changeCount()
  hs.eventtap.keyStroke({ "cmd" }, "c", 0)
  local started = hs.timer.secondsSinceEpoch()
  local poll
  poll = hs.timer.doEvery(0.01, function()
    local changed = hs.pasteboard.changeCount() ~= count
    if changed or hs.timer.secondsSinceEpoch() - started > 0.3 then
      poll:stop()
      local text = changed and hs.pasteboard.getContents() or nil
      if changed and saved then hs.pasteboard.writeAllData(saved) end
      callback(text)
    end
  end)
end

escape = hs.hotkey.new({}, "escape", close)
clicks = hs.eventtap.new({ hs.eventtap.event.types.leftMouseDown, hs.eventtap.event.types.rightMouseDown }, function()
  local p, f = hs.mouse.absolutePosition(), view:frame()
  if p.x < f.x or p.x > f.x + f.w or p.y < f.y or p.y > f.y + f.h then close() end
  return false
end)

M.hotkey = hs.hotkey.bind({ "alt" }, "d", function() withSelection(lookup) end)

-- Load the dictionary now, so the first lookup is as quick as the rest.
hs.task.new(helper, nil, { "a" }):start()

return M
