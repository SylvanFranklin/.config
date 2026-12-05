-- What the Herdr-style sidebar lists (shared by init.lua and sidebar.lua): every
-- session as a space, named by the folder its first terminal is in, and under it
-- the agents in its terminals, numbered across all spaces as Herdr does.
local M = {}

local TERMINAL = "com.superlogical.terminal"
local HOME = os.getenv("HOME")

local function call(creator, method, sid, bid)
  return rex.block.call(creator, method, { session_id = sid, block_id = bid })
end

-- "file:///Users/x/a" or "/Users/x/a" -> "~/a".
function M.short(path)
  if not path or path == "" then return nil end
  path = path:gsub("^file://[^/]*", ""):gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
  path = path:gsub("/+$", "")
  if path == HOME then return "~" end
  if path:sub(1, #HOME + 1) == HOME .. "/" then return "~" .. path:sub(#HOME + 1) end
  return path
end

-- The title an agent gave its terminal, without its spinner or status marks.
local function clean(title)
  if not title or title:match("^%s*<") then return nil end
  local t = title:gsub("^[^%w~/]+", ""):gsub("%s+$", "")
  local low = t:lower()
  if t == "" or low == "claude" or low == "claude code" or low == "codex" or t:match("^<") then return nil end
  return t
end

-- Blocks in the order their windows appear, tiled before floating.
local function blocks(view)
  local out = {}
  local function walk(node, w)
    if not node then return end
    if node.block_id then out[#out + 1] = { block_id = node.block_id, window_id = w } end
    for _, k in ipairs({ node.before, node.after, node.first, node.second }) do walk(k, w) end
    for _, k in ipairs(node.children or {}) do walk(k, w) end
    if node.split then walk(node.split, w) end
  end
  for _, w in ipairs(view.windows or {}) do
    for _, layer in ipairs(w.layers or {}) do
      local before = #out
      walk(layer.layout, w.window_id)
      if #out == before then
        for _, b in ipairs(layer.blocks or {}) do out[#out + 1] = { block_id = b.block_id, window_id = w.window_id } end
      end
    end
  end
  return out
end

-- { { session_id, label, path, agents = { { n, title, state, app, block_id, window_id } } } }
function M.scan(skip)
  local spaces, n = {}, 0
  local list = rex.call("session.list", {})
  for _, s in ipairs(list and list.sessions or {}) do
    -- A script sees a session only once attached to it.
    local view = rex.call("session.view", { session_id = s.session_id })
    if not view then
      local a = rex.session.attach{ session_id = s.session_id }
      view = a and a.view or {}
    end
    local space = { session_id = s.session_id, label = s.label or view.label or "", agents = {},
      active_window_id = view.active_window_id }
    for _, b in ipairs(blocks(view)) do
      if b.block_id ~= skip then
        local st = call(TERMINAL, "program_status", s.session_id, b.block_id)
        if not space.path then
          local p = call(TERMINAL, "pwd", s.session_id, b.block_id)
          local pr = (not p or not p.pwd or p.pwd == "") and call(TERMINAL, "process", s.session_id, b.block_id) or nil
          space.path = M.short(p and p.pwd ~= "" and p.pwd or (pr and pr.foreground and pr.foreground.cwd))
        end
        local rec
        for _, r in ipairs(st and st.records or {}) do
          if not rec or (r.updated_at or "") > (rec.updated_at or "") then rec = r end
        end
        if rec then
          n = n + 1
          local t = call(TERMINAL, "title", s.session_id, b.block_id)
          space.agents[#space.agents + 1] = {
            n = n, state = rec.state, app = rec.effective_app or rec.app or "",
            title = clean(t and t.title) or (rec.effective_app or rec.app or "Agent"),
            block_id = b.block_id, window_id = b.window_id, session_id = s.session_id,
          }
        end
      end
    end
    spaces[#spaces + 1] = space
  end
  return spaces
end

function M.agent(spaces, index)
  for _, s in ipairs(spaces) do
    for _, a in ipairs(s.agents) do if a.n == index then return a end end
  end
end

return M
