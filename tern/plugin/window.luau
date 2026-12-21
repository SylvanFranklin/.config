--!strict
-- Herdr's workflow in Tern: spaces are sessions, agents are listed under them.
local HOME = tern.getenv("HOME") or ""

local AGENTS: { [string]: string } = {
	claude = "Claude Code", codex = "Codex", omp = "omp", hermes = "Hermes", gemini = "Gemini",
	copilot = "Copilot", ["cursor-agent"] = "Cursor", opencode = "opencode", agy = "Antigravity", pi = "Pi",
}
local NAMES: { [string]: string } = {
	bun = "Bun", node = "Node", deno = "Deno",
	nvim = "Neovim", vim = "Vim", python = "Python", python3 = "Python", cargo = "Cargo", go = "Go",
}

local function display(path: string?): string
	local p = path or ""
	if p == "" or p == HOME then
		return "~"
	end
	if string.sub(p, 1, #HOME + 1) == HOME .. "/" then
		return "~" .. string.sub(p, #HOME + 1)
	end
	return p
end

local function agent(program: string?): string?
	return AGENTS[string.lower(program or "")]
end

---------------------------------------------------------------- state
local numbers: { [number]: number } = {} -- agent tab -> its number in the sidebar
local done: { [number]: boolean } = {} -- agent tabs that finished unseen
local order: { number } = {} -- agent panes, in sidebar order
local states: { [number]: string } = {} -- pane -> "working" | "blocked" | "done"
local current: number? = nil
local last: number? = nil
local closed: { { cwd: string, command: string? } } = {}
local seen: { [number]: { cwd: string, program: string } } = {}

-- Agents write their state in their title: a spinner glyph while they work.
local function working(title: string): boolean
	local cp = utf8.codepoint(title .. " ", 1)
	return cp >= 0x2800 and cp <= 0x28FF
end

local function clean(title: string): string
	local t = string.gsub(title, "^[^%w%p]+%s*", "")
	t = string.gsub(t, "^[%*·]%s+", "")
	return t
end

-- Zero-width marks before an agent's title: herdr.css reads its program (its place in
-- ORDER) and whether it finished unseen from them. Tern's rows say neither.
local ORDER = { "claude", "codex", "omp", "hermes", "gemini", "copilot", "cursor-agent", "opencode", "agy", "pi" }
local DONE = utf8.char(0x200B)
local function mark(program: string): string
	local at = table.find(ORDER, string.lower(program)) or 1
	return string.rep(utf8.char(0x200C), at) .. utf8.char(0x200D)
end

tern.chrome.tab_title(function(tab)
	local a = agent(tab.program)
	if a then
		local t = clean(tab.title or "")
		if t == "" or string.match(t, "^%x+%-%x+%-%x+%-%x+%-%x+$") or string.sub(t, 1, 1) == "~" or string.sub(t, 1, 1) == "/" or string.lower(t) == string.lower(tab.program) then
			t = a
		end
		return `{mark(tab.program)}{done[tab.id] and DONE or ""}{numbers[tab.id] or "?"}:{tab.name or t}`
	end
	return tab.name or NAMES[string.lower(tab.program)] or tab.program
end)

---------------------------------------------------------------- collie
local COATS = { "black", "brown", "both" }
local coat = tern.kv.get("coat") or "both"
local pose, shown = "lie", "lie"
local patting = false

tern.chrome.widget("collie", {
	name = "Border collie",
	render = function()
		return { text = "collie", tone = `{coat}-{shown}`, command = "plugin.herdr.go" }
	end,
})
tern.chrome.widget("spaces", { name = "Spaces title", render = function()
	return { text = "Spaces" }
end })
tern.chrome.widget("new-space", { name = "New space", render = function()
	return { text = "+", command = "plugin.herdr.new_space" }
end })

local function show(name: string)
	if shown ~= name then
		shown = name
		tern.chrome.refresh()
	end
end

-- Lying down is the hub: a pose plays back to it before the next one starts.
local moving = false
local function settle(want: string)
	if moving or patting or want == pose then
		return
	end
	moving = true
	local function rise()
		pose = want
		show(want)
		tern.timer(want == "lie" and 1 or 800, function()
			moving = false
		end)
	end
	if pose == "lie" then
		rise()
	else
		show("un" .. pose)
		tern.timer(800, rise)
	end
end

local function pat()
	if patting or moving then
		return
	end
	patting = true
	show("pat-" .. pose)
	tern.timer(520, function()
		patting = false
		show(pose)
	end)
end

---------------------------------------------------------------- looking
local named: { [number]: string } = {} -- session -> the name given here; another name is the user's own
local function look(cx)
	local nums: { [number]: number }, panes: { number } = {}, {}
	local tabs = cx.session:tabs()
	local by: { [number]: { any } } = {}
	for _, t in tabs do
		by[t.session] = by[t.session] or {}
		table.insert(by[t.session], t)
	end
	local info: { [number]: any } = {}
	for _, p in cx.session:panes() do
		info[p.pane] = p
		seen[p.pane] = { cwd = p.cwd or "", program = p.program or "" }
	end
	local pending = {}
	for _, a in cx.agents:list() do
		states[a.pane] = a.state
		pending[a.pane] = true
	end
	local want, n = "lie", 0
	local finished: { [number]: boolean } = {}
	for _, s in cx.session:sessions() do
		local list = by[s.id] or {}
		table.sort(list, function(a, b)
			return a.position < b.position
		end)
		if s.current and s.id ~= current then
			last, current = current, s.id
		end
		if list[1] then
			local name = display(list[1].cwd)
			local given = named[s.id]
			local own = given and s.name ~= given or not given and tern.kv.get("own:" .. s.id) == s.name
			if own then
				if tern.kv.get("own:" .. s.id) ~= s.name then
					tern.kv.set("own:" .. s.id, s.name)
				end
			elseif name ~= s.name then
				cx.layout:rename_session(s.id, name)
				named[s.id] = name
			else
				named[s.id] = name
			end
		end
		for _, t in list do
			if agent(t.program) then
				n += 1
				nums[t.id] = n
				table.insert(panes, t.pane)
				local p = info[t.pane]
				if p and p.alert then
					finished[t.id] = true
					want = "sit"
				elseif want ~= "sit" and (working(t.title) or (pending[t.pane] and states[t.pane] == "working")) then
					want = "crouch"
				end
			end
		end
	end
	order = panes
	local changed = false
	for id in nums do
		changed = changed or done[id] ~= finished[id]
	end
	done = finished
	for id, i in nums do
		changed = changed or numbers[id] ~= i
	end
	for id in numbers do
		changed = changed or nums[id] == nil
	end
	numbers = nums
	if changed then
		tern.chrome.refresh()
	end
	settle(want)
end

for _, ev in { "focus", "pane_created", "tab_created", "tab_closed", "cwd", "title", "command_started", "command_finished", "agent_state", "agent_finished", "session_ended" } do
	tern.on(ev, function(_, cx)
		look(cx)
	end)
end
tern.on("window_start", function(cx)
	look(cx)
end)
local function tick(cx)
	if cx then
		look(cx)
	end
	tern.timer(1000, tick)
end
tern.timer(200, tick)

---------------------------------------------------------------- commands
local function cwd(cx): string
	local id = cx.session:focused()
	for _, p in cx.session:panes() do
		if p.pane == id and p.cwd and p.cwd ~= "" then
			return p.cwd
		end
	end
	return HOME
end

local function command(id: string, title: string, run)
	tern.command({ id = id, title = title, group = "Herdr", run = run })
end

local function space(cx, folder: string)
	local name = display(folder)
	for _, s in cx.session:sessions() do
		if s.name == name then
			cx.sessions:switch(s.id)
			return
		end
	end
	cx.sessions:create({ name = name, cwd = folder })
end

local function go_agent(cx, i: number)
	local pane = order[i]
	if pane then
		cx.layout:focus(pane)
	end
end

local function step_agent(cx, by: number)
	if #order == 0 then
		return
	end
	local at = table.find(order, cx.session:focused() or -1)
	go_agent(cx, at and (at - 1 + by) % #order + 1 or 1)
end

local function step_space(cx, by: number)
	local list = cx.session:sessions()
	for i, s in list do
		if s.current then
			cx.sessions:switch(list[(i - 1 + by) % #list + 1].id)
			return
		end
	end
end

local function tab(id: string, title: string, line: string, name: string?)
	command(id, title, function(cx)
		local made = cx.layout:tab({ cwd = cwd(cx), name = name, launch = { command = line } })
		if not made then
			cx:toast("error", "Could not open " .. title)
		end
	end)
end

tab("lazygit", "Lazygit", "lazygit", "lazygit")
tab("codex", "Codex", "codex --no-alt-screen")
tab("claude", "Claude Code", "claude")
tab("pi", "Pi", "pi", "pi")
tab("vim", "Neovim", "nvim")
tab("yazi", "Yazi", "yazi", "yazi")
command("codex_split", "Codex in a split", function(cx)
	local id = cx.session:focused()
	if id then
		cx.layout:split(id, "right", { command = "codex --no-alt-screen" })
	end
end)

command("zoom_reset", "Reset zoom", function(cx)
	cx.settings:set_many({ font_size = 25, ui_font_size = 13 })
end)
command("go", "Go to the agent that needs you", function(cx)
	for _, p in cx.session:panes() do
		if p.alert and agent(p.program) then
			cx.layout:focus(p.pane)
			break
		end
	end
	pat()
end)
command("coat", "Change the collie's coat", function()
	coat = COATS[(table.find(COATS, coat) or 0) % #COATS + 1]
	tern.kv.set("coat", coat)
	tern.chrome.refresh()
end)

command("new_space", "New space", function(cx)
	cx.sessions:create({ name = "~", cwd = HOME })
end)
command("home", "Space: home", function(cx) space(cx, HOME) end)
command("config", "Space: ~/.config", function(cx) space(cx, HOME .. "/.config") end)
command("stormyseas", "Space: stormyseas", function(cx) space(cx, HOME .. "/stormyseas") end)
command("last_space", "Last space", function(cx)
	if last then
		pcall(function() cx.sessions:switch(last) end)
	end
end)
command("next_space", "Next space", function(cx) step_space(cx, 1) end)
command("prev_space", "Previous space", function(cx) step_space(cx, -1) end)
command("next_agent", "Next agent", function(cx) step_agent(cx, 1) end)
command("prev_agent", "Previous agent", function(cx) step_agent(cx, -1) end)
for i = 1, 9 do
	command("space_" .. i, "Space " .. i, function(cx)
		local s = cx.session:sessions()[i]
		if s then
			cx.sessions:switch(s.id)
		end
	end)
	command("agent_" .. i, "Agent " .. i, function(cx) go_agent(cx, i) end)
end

command("location", "Choose space…", function(cx)
	local find = 'printf "%s\\n" "$HOME" "$HOME/.config"; find "$HOME" "$HOME/Documents" "$HOME/Movies" -mindepth 1 -maxdepth 1 -type d ! -name ".*" 2>/dev/null'
	tern.process.run({ "/bin/sh", "-c", find }, {}, function(result, cx)
		if not cx then
			return
		end
		local items = {}
		for line in string.gmatch(result.stdout, "[^\n]+") do
			table.insert(items, { label = display(line), path = line })
		end
		cx:pick({ placeholder = "Choose space", icon = "folder", action = "open", items = items }):next(function(item, _, cx)
			if item and cx then
				space(cx, item.path)
			end
		end)
	end)
end)

command("github", "Open the repository on GitHub", function(cx)
	tern.process.run({ "git", "remote", "get-url", "origin" }, { cwd = cwd(cx) }, function(result)
		local repo = string.match(result.stdout, "github%.com[:/]([^%s]+)")
		if repo then
			repo = string.gsub(repo, "%.git$", "")
			tern.process.run({ "open", "https://github.com/" .. repo }, {}, function() end)
		end
	end)
end)
