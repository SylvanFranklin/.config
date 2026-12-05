-- Rex config migrated from tmux (~/.config/tmux/tmux.conf, prefix ctrl+space) and Ghostty.

-- Prefix pass-through: send ctrl+space to the program when you push it twice.
rex.bind("ctrl+space>ctrl+space", "pane.send_key", { key = "ctrl+space" })

-- tmux
rex.bind("ctrl+space>r", "client.config.reload")
rex.bind("ctrl+space>x", "client.tab.close")
rex.bind("alt+backspace", "pane.send_key", { key = "ctrl+w" })
rex.bind("ctrl+space>shift+g", "client.tab.new")
rex.bind("ctrl+space>y", "client.tab.new")
rex.bind("ctrl+space>e", "client.tab.new")

-- Herdr (~/.config/herdr-app/keys.json and settings.json)

local HOME = os.getenv("HOME")
local SHELL = "com.superlogical.terminal.shell"
local TERMINAL = "com.superlogical.terminal"

-- Return the working directory of the focused pane, or nil.
local function focused_cwd(ctx)
  if not ctx.block_id then return nil end
  local r = rex.block.call(TERMINAL, "pwd", { block_id = ctx.block_id })
  if r and r.pwd and r.pwd ~= "" then return r.pwd end
  local p = rex.block.call(TERMINAL, "process", { block_id = ctx.block_id })
  return p and ((p.foreground and p.foreground.cwd) or (p.child and p.child.cwd)) or nil
end

local function terminal(command, cwd)
  return rex.layout.block{ flavor = SHELL, options = { command = command, cwd = cwd } }
end

-- Open a new tab that runs a program, and show it in the app that pressed the key.
-- The app ignores a select queued before it hears of the new window, so a short
-- background job asks the app to show the tab once the window exists.
local REX_BIN_PATH -- set below, after REX_BIN is known

local function app_client(ctx)
  if ctx.client_id then return ctx.client_id end
  local list = rex.call("client.list", {})
  for _, c in ipairs((list and list.clients) or {}) do
    if c.info and c.info.kind == "app" then return c.client_id end
  end
end

local function show_window(ctx, session_id, window_id)
  rex.session.focus_window{ session_id = session_id, window_id = window_id }
  rex.client.queue("session.select", { session_id = session_id, window_id = window_id })
  local client = app_client(ctx)
  if not client then return end
  local script = [[
for d in 0.15 0.4; do
  sleep "$d"
  "$1" -C "$2" do session.select session_id="$3" window_id="$4"
done
]]
  rex.exec({ "sh", "-c", "(" .. script .. ") >/dev/null 2>&1 </dev/null &", "sh",
    REX_BIN_PATH, client, session_id, window_id }, { timeout = 5 })
end

rex.action{
  name  = "open_program_tab",
  title = "Open Program in New Tab",
  args  = { argv = "array", label = "string?", here = "boolean?" },
  run   = function(ctx, args)
    local cwd = args.here and focused_cwd(ctx) or nil
    local w, err = rex.session.new_window{ layout = terminal(args.argv, cwd), window_label = args.label, focus = true }
    if err ~= nil then error(err, 0) end
    local sid = ctx.session_id
    if not sid then
      local v = rex.session.view{}
      sid = v and v.session_id
    end
    if sid and w and w.window_id then show_window(ctx, sid, w.window_id) end
    return { session_id = sid, window_id = w and w.window_id }
  end,
}

-- Split the focused pane to the right and run a program in the new pane.
rex.action{
  name  = "split_program_right",
  title = "Open Program in Split to the Right",
  args  = { argv = "array" },
  run   = function(ctx, args)
    local _, err = rex.session.new_split{
      anchor_id = ctx.block_id, direction = "horizontal", side = "after", focus = true,
      layout = terminal(args.argv, focused_cwd(ctx)),
    }
    if err ~= nil then error(err, 0) end
  end,
}

-- Go to the session for a folder, or make one there (Herdr's goFolder spaces).
rex.action{
  name  = "go_folder",
  title = "Go to Folder Session",
  args  = { path = "string" },
  run   = function(ctx, args)
    local path = args.path:gsub("^~", HOME):gsub("/+$", "")
    local label = path:match("([^/]+)$") or path
    local list, err = rex.call("session.list", {})
    if err ~= nil then error(err, 0) end
    for _, s in ipairs(list.sessions or {}) do
      if s.label == label then
        rex.client.queue("session.select", { session_id = s.session_id })
        return
      end
    end
    local made, err2 = rex.call("session.create", {
      label = label,
      initial_windows = { { layout = terminal(nil, path) } },
    })
    if err2 ~= nil then error(err2, 0) end
    rex.client.queue("session.select", { session_id = made.session_id })
  end,
}

-- Go to the session at a position in the session list (Herdr's space.select).
rex.action{
  name  = "go_session",
  title = "Go to Session by Number",
  args  = { index = "integer" },
  run   = function(ctx, args)
    local list, err = rex.call("session.list", {})
    if err ~= nil then error(err, 0) end
    local s = (list.sessions or {})[args.index]
    if s then rex.client.queue("session.select", { session_id = s.session_id }) end
  end,
}

-- Open the GitHub page of the focused pane's repository.
rex.action{
  name  = "open_github",
  title = "Open Repository on GitHub",
  run   = function(ctx, args)
    local cwd = focused_cwd(ctx) or HOME
    local r, err = rex.exec({ "git", "remote", "-v" }, { cwd = cwd, timeout = 10 })
    if r == nil then error(err, 0) end
    local repo = r.stdout:match("github%.com[:/]([%w%._%-]+/[%w%._%-]+)")
    if not repo then error("No GitHub remote in " .. cwd, 0) end
    repo = repo:gsub("%.git$", "")
    rex.client.queue("client.url.open", { url = "https://github.com/" .. repo })
  end,
}

-- Hide the toolbar, make the interface compact, and apply Herdr's settings.json.
rex.action{
  name  = "minimal_interface",
  title = "Minimal Interface (Herdr Style)",
  run   = function(ctx, args)
    -- Tabs in one row above the panes, like tmux. Rex has no sessions sidebar
    -- with this layout: switch sessions with cmd+k or ctrl+1-9.
    rex.client.queue("client.setting.interface.toolbar.layout", { value = "above" })
    rex.client.queue("client.setting.interface.toolbar.auto_hide_toolbar", { value = "always_show" })
    rex.client.queue("client.setting.interface.tab_behavior.fill", { value = false })
    rex.client.queue("client.setting.interface.tabs.count", { value = 0 })
    rex.client.queue("client.setting.interface.tabs.color", { value = "never" })
    rex.client.queue("client.setting.interface.tabs.shell_icon_theme", { value = "theme" })
    rex.client.queue("client.setting.interface.window.window_width", { value = true })
    rex.client.queue("client.setting.interface.appearance.glass", { value = false })
    rex.client.queue("client.setting.interface.animation.style", { value = "off" })
    rex.client.queue("client.setting.interface.panes.density", { value = "compact" })
    rex.client.queue("client.setting.interface.panes.headers", { value = "hidden" })
    rex.client.queue("client.setting.terminal.advanced_fonts.ligatures", { value = false })
    rex.client.queue("client.setting.terminal.colors.contrast", { value = false })
    rex.client.queue("client.setting.notifications.activity.sounds", { value = true })
    -- Herdr's minimal layout: ghostty-black theme, Menlo 25, no padding, black chrome.
    rex.client.queue("client.setting.interface.appearance.scheme", { value = "dark" })
    rex.client.queue("client.theme.import", { path = HOME .. "/.config/rex/themes/Herdr Black" })
    rex.client.queue("client.setting.interface.appearance.style", { value = "classic" })
    rex.client.queue("client.setting.interface.appearance.tint", { value = true })
    rex.client.queue("client.setting.terminal.typography.font", { value = "Menlo" })
    rex.client.queue("client.setting.terminal.typography.style", { value = "Regular" })
    rex.client.queue("client.setting.terminal.typography.size", { value = 25 })
    rex.client.queue("client.setting.terminal.typography.line_height", { reset = true })
    rex.client.queue("client.setting.interface.pane_padding.horizontal", { value = 0 })
    rex.client.queue("client.setting.interface.pane_padding.vertical", { value = 0 })
    rex.client.queue("client.setting.interface.active_panes.active_border", { value = false })
    rex.client.queue("client.setting.interface.active_panes.fade", { value = "off" })
    rex.client.queue("client.setting.interface.active_panes.inactive_window", { value = false })
  end,
}

-- The Herdr border collie: a floating pane in the bottom-right corner of the tab.
local COLLIE = HOME .. "/.config/rex/border-collie"
local collie_agents = dofile(COLLIE .. "/agents.lua")
local REX_BIN = HOME .. "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
REX_BIN_PATH = REX_BIN

rex.action{
  name  = "border_collie",
  title = "Show Border Collie",
  run   = function(ctx, args)
    local _, err = rex.session.new_layer{
      bounds = { 0.84, 0.70, 0.15, 0.28 },
      focus  = false,
      layout = rex.layout.block{
        flavor = SHELL,
        label  = "border collie",
        options = { shell = "none", command = { REX_BIN, "do", "--all", COLLIE .. "/collie.lua" } },
      },
    }
    if err ~= nil then error(err, 0) end
  end,
}

-- Pat the collie and show the agent that needs you most (Herdr's border-collie.go).
rex.action{
  name  = "border_collie_go",
  title = "Pat Border Collie",
  run   = function(ctx, args)
    local f = io.open(collie_agents.PAT_FILE, "w")
    if f then f:close() end
    local a = collie_agents.neediest(collie_agents.scan())
    if a then
      rex.session.focus_block{ session_id = a.session_id, block_id = a.block_id }
      rex.client.queue("session.select", { session_id = a.session_id, window_id = a.window_id })
    end
  end,
}

-- Herdr's sidebar (spaces and their numbered agents, the border collie on top),
-- as a pane at the left of the tab. See ~/.config/rex/sidebar.
local SIDEBAR = HOME .. "/.config/rex/sidebar"
local SIDEBAR_LABEL = "herdr sidebar"
local sidebar_model = dofile(SIDEBAR .. "/model.lua")

rex.action{
  name  = "herdr_sidebar",
  title = "Toggle Herdr Sidebar",
  run   = function(ctx, args)
    local view = rex.session.view{}
    local wid = view and view.active_window_id
    local win
    for _, w in ipairs(view and view.windows or {}) do if w.window_id == wid then win = w end end
    if not win then return end
    local tiled
    for _, l in ipairs(win.layers or {}) do
      for _, b in ipairs(l.blocks or {}) do
        if b.label == SIDEBAR_LABEL then
          rex.call("block.close", { session_id = view.session_id, block_id = b.block_id })
          return
        end
      end
      if l.kind == "tiled" then tiled = l end
    end
    local root = tiled and tiled.layout and (tiled.layout.split and tiled.layout.split.split_id or tiled.layout.block_id)
    -- The leftmost block, which will sit right of the sidebar.
    local node = tiled and tiled.layout
    while node and not node.block_id do
      local s = node.split or node
      node = s.before
    end
    local made, err = rex.session.new_split{
      anchor_id = root, direction = "horizontal", side = "before", ratio = 0.25, focus = false,
      layout = rex.layout.block{ flavor = SHELL, label = SIDEBAR_LABEL,
        options = { shell = "none", command = { SIDEBAR .. "/sidebar.sh" } } },
    }
    if err ~= nil then error(err, 0) end
    -- The app balances splits as they are made: narrow the sidebar after that.
    local sidebar = made and made.block_ids and made.block_ids[1]
    if sidebar and node then
      local resize = rex.json.encode{ session_id = view.session_id, direction = "horizontal",
        before_block_id = sidebar, after_block_id = node.block_id, ratio = 0.25 }
      rex.exec({ "sh", "-c", "(sleep 0.4; \"$1\" api call session.resize_pane \"$2\") >/dev/null 2>&1 </dev/null &",
        "sh", REX_BIN_PATH, resize }, { timeout = 5 })
    end
  end,
}

-- Go to the agent with this number in the Herdr sidebar (Herdr's agent.select).
rex.action{
  name  = "go_agent",
  title = "Go to Agent by Number",
  args  = { index = "integer" },
  run   = function(ctx, args)
    local a = sidebar_model.agent(sidebar_model.scan(), args.index)
    if not a then return end
    rex.session.focus_block{ session_id = a.session_id, block_id = a.block_id }
    rex.client.queue("session.select", { session_id = a.session_id, window_id = a.window_id })
  end,
}

rex.bind("cmd+g", "open_github")
rex.bind("shift+cmd+g", "open_program_tab", { argv = { "lazygit" }, label = "lazygit" })
rex.bind("cmd+s", "go_folder", { path = "~/Documents/projects/StormySeas" })
rex.bind("shift+cmd+s", "herdr_sidebar")
rex.bind("ctrl+space>s", "client.sidebar.toggle")
rex.bind("cmd+e", "open_program_tab", { argv = { "codex", "--no-alt-screen" } })
rex.bind("shift+cmd+e", "split_program_right", { argv = { "codex", "--no-alt-screen" } })
rex.bind("shift+cmd+v", "open_program_tab", { argv = { "nvim" }, here = true })
rex.bind("alt+cmd+]", "session.next")
rex.bind("alt+cmd+[", "session.previous")
rex.bind("cmd+p", "open_program_tab", { argv = { "bash", HOME .. "/.config/scripts/open-pdf.sh" }, label = "pdf" })
rex.bind("shift+cmd+y", "open_program_tab", { argv = { "yazi" }, label = "yazi", here = true })
rex.bind("cmd+d", "go_folder", { path = "~/.config" })
-- Sessionizer (tmux prefix+f / Herdr cmd+f): skim picker in a new tab, sessions via the rex CLI.
local SESSIONIZER = { argv = { "bash", HOME .. "/.config/scripts/rex-sessionizer.sh" }, label = "sessionizer" }
rex.bind("cmd+f", "open_program_tab", SESSIONIZER)
rex.bind("ctrl+space>f", "open_program_tab", SESSIONIZER)
rex.bind("shift+cmd+w", "pane.close")
rex.bind("f2", "client.tab.rename")
rex.bind("shift+f2", "session.rename")
rex.bind("cmd+b", "open_program_tab", { argv = { "claude" } })
rex.bind("cmd+l", "pane.focus_next")
rex.bind("cmd+y", "border_collie_go")
for i = 1, 9 do
  rex.bind("ctrl+" .. i, "go_session", { index = i })
  rex.bind("cmd+ctrl+alt+shift+" .. i, "go_agent", { index = i })
end
rex.bind("cmd+c", "pane.copy")
rex.bind("cmd+v", "pane.paste")
