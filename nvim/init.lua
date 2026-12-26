-- Load trusted project-local Neovim configuration.
vim.opt.exrc = true
vim.cmd([[set mouse=]])
vim.cmd([[set noswapfile]])
vim.cmd([[hi @lsp.type.number gui=bold]])
vim.opt.winborder = "rounded"
vim.opt.tabstop = 2
vim.opt.shiftwidth = 2
vim.opt.showtabline = 2
vim.opt.signcolumn = "yes"
vim.opt.wrap = false
vim.opt.cursorcolumn = false
vim.opt.ignorecase = true
vim.opt.smartindent = true
vim.opt.termguicolors = true
vim.opt.undofile = true
vim.opt.number = true

-- Raylib .vs and .fs files contain GLSL shaders.
vim.filetype.add({ extension = { vs = "glsl", fs = "glsl" } })
vim.filetype.add({ extension = { blood = "blood" } })

local function source_local_session()
	if vim.g.local_session_loaded or vim.fn.argc() ~= 0 then
		return
	end

	local cwd = vim.uv.cwd()
	if not cwd then
		return
	end

	local session = vim.fs.joinpath(cwd, "Session.vim")
	if vim.fn.filereadable(session) == 1 then
		vim.g.local_session_loaded = true
		vim.cmd.source(vim.fn.fnameescape(session))
	end
end

vim.api.nvim_create_autocmd("VimEnter", {
	group = vim.api.nvim_create_augroup("local_session_auto_source", { clear = true }),
	once = true,
	callback = source_local_session,
})

vim.pack.add({
	{ src = "https://github.com/sainnhe/everforest" },
	{ src = "https://github.com/chentoast/marks.nvim" },
	{ src = "https://github.com/stevearc/oil.nvim" },
	{ src = "https://github.com/nvim-tree/nvim-web-devicons" },
	{ src = "https://github.com/nvim-treesitter/nvim-treesitter",            version = "main" },
	{ src = "https://github.com/aznhe21/actions-preview.nvim" },
	{ src = "https://github.com/nvim-treesitter/nvim-treesitter-textobjects" },
	{ src = "https://github.com/nvim-telescope/telescope.nvim" },
	{ src = "https://github.com/nvim-telescope/telescope-ui-select.nvim" },
	{ src = "https://github.com/nvim-lua/plenary.nvim" },
	{ src = "https://github.com/chomosuke/typst-preview.nvim" },
	{ src = "https://github.com/hat0uma/csvview.nvim" },
	{ src = "https://github.com/neovim/nvim-lspconfig" },
	{ src = "https://github.com/mason-org/mason.nvim" },
	{ src = "https://github.com/L3MON4D3/LuaSnip" },
	{ src = "https://github.com/mfussenegger/nvim-dap" },
	{ src = "https://github.com/rcarriga/nvim-dap-ui" },
	{ src = "https://github.com/theHamsta/nvim-dap-virtual-text" },
	{ src = "https://github.com/julianolf/nvim-dap-lldb" },
	{ src = "https://github.com/nvim-neotest/nvim-nio" }
})



local custom_tinymist = vim.fn.expand("~/tinymist-preview-custom/target/release/tinymist")
local installed_tinymist = vim.fn.exepath("tinymist")
require("typst-preview").setup({
	dependencies_bin = {
		tinymist = vim.fn.executable(custom_tinymist) == 1 and custom_tinymist
			or installed_tinymist ~= "" and installed_tinymist
			or nil,
	},
	-- Use the repository as the Typst root, so that imports above the file's directory work.
	get_root = function(path)
		return os.getenv("TYPST_ROOT") or vim.fs.root(path, ".git") or vim.fn.fnamemodify(path, ":p:h")
	end,
})

require("csvview").setup({
	parser = {
		comments = { "#", "//" },
	},
	keymaps = {
		textobject_field_inner = { "if", mode = { "o", "x" } },
		textobject_field_outer = { "af", mode = { "o", "x" } },
		jump_next_field_end = { "<Tab>", mode = { "n", "v" } },
		jump_prev_field_end = { "<S-Tab>", mode = { "n", "v" } },
		jump_next_row = { "<Enter>", mode = { "n", "v" } },
		jump_prev_row = { "<S-Enter>", mode = { "n", "v" } },
	},
})

vim.api.nvim_create_autocmd("FileType", {
	pattern = { "csv", "tsv" },
	group = vim.api.nvim_create_augroup("csvview_auto_enable", { clear = true }),
	callback = function(args)
		vim.schedule(function()
			if vim.api.nvim_buf_is_valid(args.buf) then
				vim.cmd.CsvViewEnable()
			end
		end)
	end,
})

require("dap-lldb").setup()
local dap, dapui = require("dap"), require("dapui")
dapui.setup()

-- Blood debug builds contain line tables, but no local variables.
dap.adapters.blood = { type = "executable", command = "xcrun", args = { "lldb-dap" } }
dap.configurations.blood = { {
	name = "Debug package entry",
	type = "blood",
	request = "launch",
	cwd = "${workspaceFolder}",
	program = function()
		local root = vim.fs.root(0, "package.blood") or vim.fn.getcwd()
		local out = vim.fs.joinpath(vim.fn.stdpath("cache"), "blood-debug", vim.fs.basename(root))
		vim.fn.mkdir(vim.fs.dirname(out), "p")
		local result = vim.system({ "blood", "build", "--dev", "--symbols", "-o", out }, { cwd = root, text = true }):wait()
		if result.code == 0 then return out end
		vim.notify(result.stdout .. result.stderr, vim.log.levels.ERROR)
		return dap.ABORT
	end,
} }

dap.listeners.after.event_initialized["dapui_config"] = function()
	dapui.open()
end
dap.listeners.before.event_terminated["dapui_config"] = function()
	dapui.close()
end
dap.listeners.before.event_exited["dapui_config"] = function()
	dapui.close()
end

require "marks".setup {
	builtin_marks = { "<", ">", "^" },
}

require("nvim-web-devicons").set_icon({
	blood = { icon = "", color = "#dc1f3a", cterm_color = "161", name = "Blood" },
})

-- nvim-treesitter does not include Blood; use the official grammar.
vim.api.nvim_create_autocmd("User", {
	pattern = "TSUpdate",
	group = vim.api.nvim_create_augroup("blood_parser", { clear = true }),
	callback = function()
		require("nvim-treesitter.parsers").blood = {
			install_info = {
				url = "https://github.com/anomalyco/tree-sitter-blood",
				revision = "53868306130cb4039580b2d12bf9d57684f93ab8",
				queries = "queries",
			},
		}
	end,
})

-- Install supported parsers only when a file needs them. Keep failed installs
-- from retrying repeatedly during the same session.
local treesitter = require("nvim-treesitter")
local available_parsers = nil
local parser_attempts = {}
local max_highlight_bytes = 1024 * 1024

local function start_highlighting(buf)
	if not vim.api.nvim_buf_is_valid(buf) or not vim.api.nvim_buf_is_loaded(buf) then return end
	local ok = pcall(vim.treesitter.start, buf)
	return ok
end

vim.api.nvim_create_autocmd("FileType", {
	group = vim.api.nvim_create_augroup("treesitter_auto", { clear = true }),
	callback = function(args)
		if vim.bo[args.buf].buftype ~= "" or not vim.bo[args.buf].buflisted then return end
		local stat = vim.uv.fs_stat(vim.api.nvim_buf_get_name(args.buf))
		if stat and stat.size > max_highlight_bytes then return end
		local lang = vim.treesitter.language.get_lang(vim.bo[args.buf].filetype)
		if not lang then return end
		local query_ok, query = pcall(vim.treesitter.query.get, lang, "highlights")
		if query_ok and query and start_highlighting(args.buf) then return end
		if parser_attempts[lang] then return end
		if not available_parsers then
			available_parsers = {}
			for _, parser in ipairs(treesitter.get_available()) do available_parsers[parser] = true end
		end
		if not available_parsers[lang] then return end
		parser_attempts[lang] = true
		treesitter.install({ lang }):await(function()
			vim.schedule(function()
				for _, buf in ipairs(vim.api.nvim_list_bufs()) do
					if vim.api.nvim_buf_is_loaded(buf)
						and vim.treesitter.language.get_lang(vim.bo[buf].filetype) == lang then
						local file = vim.uv.fs_stat(vim.api.nvim_buf_get_name(buf))
						if not file or file.size <= max_highlight_bytes then start_highlighting(buf) end
					end
				end
			end)
		end)
	end,
})

require "mason".setup()
vim.lsp.config("ols", dofile(vim.fs.joinpath(vim.fn.stdpath("config"), "lsp", "ols.lua")))
vim.lsp.config("ocamllsp", { cmd = { "opam", "exec", "--", "ocamllsp" } })

-- Avoid making the umbrella projects repository the workspace for unrelated
-- Python files; use a Python project marker or the file's directory instead.
local function python_root(bufnr, on_dir)
	local name = vim.api.nvim_buf_get_name(bufnr)
	local root = vim.fs.root(bufnr, {
		"pyrightconfig.json", "pyproject.toml", "setup.py", "setup.cfg",
		"requirements.txt", "Pipfile", "ruff.toml", ".ruff.toml",
	}) or vim.fs.root(bufnr, ".git")
	local projects = vim.fs.normalize(vim.fn.expand("~"))
	if not root or vim.fs.normalize(root) == projects then root = vim.fs.dirname(name) end
	if root and root ~= "" then on_dir(root) end
end
vim.lsp.config("pyright", { root_dir = python_root })
vim.lsp.config("ruff", { root_dir = python_root })

local telescope = require("telescope")
local default_color = "everforest"
-- Keep binary assets out of the file picker, including uppercase extensions.
local binary_file_patterns = {}
for _, extension in ipairs({
	"pdf", "png", "jpg", "jpeg", "gif", "webp", "avif", "bmp", "ico", "tif", "tiff", "heic",
	"mp3", "wav", "flac", "ogg", "m4a", "mp4", "mov", "mkv", "avi", "webm",
	"zip", "gz", "bz2", "xz", "7z", "rar", "tar",
	"woff", "woff2", "ttf", "otf",
	"exe", "dll", "so", "dylib", "o", "a", "class", "pyc",
	"sqlite", "sqlite3", "db", "doc", "docx", "xls", "xlsx", "ppt", "pptx",
}) do
	local pattern = extension:gsub("%a", function(char)
		return "[" .. char:lower() .. char:upper() .. "]"
	end)
	table.insert(binary_file_patterns, "%." .. pattern .. "$")
end
telescope.setup({
	pickers = {
		find_files = { file_ignore_patterns = binary_file_patterns },
	},
	defaults = {
		preview = { treesitter = true },
		color_devicons = true,
		sorting_strategy = "ascending",
		borderchars = {
			"", -- top
			"", -- right
			"", -- bottom
			"", -- left
			"", -- top-left
			"", -- top-right
			"", -- bottom-right
			"", -- bottom-left
		},
		path_displays = { "smart" },
		layout_config = {
			height = 100,
			width = 400,
			prompt_position = "top",
			preview_cutoff = 40,
		}
	}
})
telescope.load_extension("ui-select")

require("actions-preview").setup {
	backend = { "telescope" },
	telescope = vim.tbl_extend(
		"force",
		require("telescope.themes").get_dropdown(), {}
	)
}




vim.api.nvim_create_autocmd('LspAttach', {
	group = vim.api.nvim_create_augroup('my.lsp', {}),
	callback = function(args)
		local client = assert(vim.lsp.get_client_by_id(args.data.client_id))
		if client:supports_method('textDocument/completion') then
			if client.name == "ols" then
				local chars = client.server_capabilities.completionProvider.triggerCharacters or {}
				local seen = {}

				for _, char in ipairs(chars) do
					seen[char] = true
				end

				for char in ("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_"):gmatch(".") do
					if not seen[char] then
						table.insert(chars, char)
						seen[char] = true
					end
				end

				client.server_capabilities.completionProvider.triggerCharacters = chars
			end

			vim.lsp.completion.enable(true, client.id, args.buf, { autotrigger = true })
		end
	end,
})

vim.opt.autocomplete = true
vim.opt.completeopt = { "menuone", "noselect", "popup" }
vim.keymap.set("i", "<C-Space>", function()
	vim.lsp.completion.get()
end, { desc = "Trigger LSP completion" })
vim.keymap.set("i", "<CR>", function()
	return vim.fn.pumvisible() == 1 and "<C-y>" or "<CR>"
end, { expr = true, desc = "Accept completion or insert newline" })

vim.lsp.enable({
	"lua_ls", "cssls", "svelte", "tinymist",
	"tclint",
	"rust_analyzer", "clangd", "ruff",
	"ols", "ocamllsp", "blood",
	"glsl_analyzer", "haskell-language-server", "hlint",
	"intelephense", "tailwindcss", "ts_ls",
	"emmet_language_server", "emmet_ls", "solargraph", "zls", "pyright"
})

require("oil").setup({
	lsp_file_methods = {
		enabled = true,
		timeout_ms = 1000,
		autosave_changes = true,
	},
	columns = {
		"icon",
	},
	float = {
		max_width = 0.3,
		max_height = 0.6,
		border = "rounded",
	},
})

vim.o.background = "dark"
vim.g.everforest_background = "medium"
vim.g.everforest_transparent_background = 2
vim.g.everforest_better_performance = 1
vim.g.everforest_enable_italic = 1
vim.cmd.colorscheme(default_color)
require("luasnip").setup({ enable_autosnippets = true })
require("luasnip.loaders.from_lua").load({ paths = "~/.config/nvim/snippets/" })

-- ~/.config/nvim/init.lua

local function pack_clean()
	local active_plugins = {}
	local unused_plugins = {}

	for _, plugin in ipairs(vim.pack.get()) do
		active_plugins[plugin.spec.name] = plugin.active
	end

	for _, plugin in ipairs(vim.pack.get()) do
		if not active_plugins[plugin.spec.name] then
			table.insert(unused_plugins, plugin.spec.name)
		end
	end

	if #unused_plugins == 0 then
		print("No unused plugins.")
		return
	end

	local choice = vim.fn.confirm("Remove unused plugins?", "&Yes\n&No", 2)
	if choice == 1 then
		vim.pack.del(unused_plugins)
	end
end

vim.keymap.set("n", "<leader>pc", pack_clean)
local colors = {}
local ls = require("luasnip")
local builtin = require("telescope.builtin")
local map = vim.keymap.set
local current = 1

vim.g.mapleader = " "

local function open_current_html()
	local path = vim.api.nvim_buf_get_name(0)
	if path == "" then
		vim.notify("Preview requires a saved HTML file", vim.log.levels.ERROR)
		return
	end

	vim.cmd.update()

	local result = vim.system({ "open", path }, { text = true }):wait()
	if result.code ~= 0 then
		local output = result.stderr ~= "" and result.stderr or result.stdout
		if output == "" then
			output = "Failed to open " .. path
		end
		vim.notify(output, vim.log.levels.ERROR)
	end
end

-- Render Markdown to HTML with pandoc and open it in the browser.
-- Rerender on save; reload the browser tab to see changes.
local markdown_previews = {}

local function render_markdown(path, open_after)
	local out = vim.fs.joinpath(vim.fn.stdpath("cache"), "md-preview", vim.fn.sha256(path):sub(1, 16) .. ".html")
	vim.fn.mkdir(vim.fs.dirname(out), "p")
	vim.system({
		"pandoc", path, "-s", "--mathml", "--embed-resources",
		"--resource-path", vim.fs.dirname(path),
		"--metadata", "pagetitle=" .. vim.fs.basename(path),
		"-o", out,
	}, { text = true }, vim.schedule_wrap(function(result)
		if result.code ~= 0 then
			vim.notify(result.stderr, vim.log.levels.ERROR)
		elseif open_after then
			vim.system({ "open", out })
		end
	end))
end

local function preview_markdown()
	local path = vim.api.nvim_buf_get_name(0)
	if path == "" then
		vim.notify("Preview requires a saved Markdown file", vim.log.levels.ERROR)
		return
	end
	vim.cmd.update()
	markdown_previews[path] = true
	render_markdown(path, true)
end

vim.api.nvim_create_autocmd("BufWritePost", {
	pattern = { "*.md", "*.markdown" },
	group = vim.api.nvim_create_augroup("markdown_preview_rerender", { clear = true }),
	callback = function(args)
		local path = vim.api.nvim_buf_get_name(args.buf)
		if markdown_previews[path] then render_markdown(path, false) end
	end,
})

local function preview_current_file()
	local filetype = vim.bo.filetype
	if filetype == "typst" then
		vim.cmd.TypstPreviewToggle()
	elseif filetype == "markdown" then
		preview_markdown()
	elseif filetype == "html" then
		open_current_html()
	else
		vim.notify("No preview action configured for filetype: " .. filetype, vim.log.levels.WARN)
	end
end

map({ "n", "x" }, "<leader>y", '"+y')
-- map({ "n", "x" }, "<leader>d", '"+d')
map({ "i", "s" }, "<C-e>", function() ls.expand_or_jump(1) end, { silent = true })
map({ "i", "s" }, "<C-J>", function() ls.jump(1) end, { silent = true })
map({ "i", "s" }, "<C-K>", function() ls.jump(-1) end, { silent = true })
map({ "n", "t" }, "<Leader>t", "<Cmd>split<CR> <Cmd>term<CR>i")
map({ "n", "t" }, "<Leader>x", "<Cmd>tabclose<CR>")
map("n", "<C-c>", "<Cmd>qa!<CR>", { desc = "Quit Neovim" })

vim.cmd([[
	nnoremap g= g+| " g=g=g= is less awkward than g+g+g+
	nnoremap gK @='ddkPJ'<cr>| " join lines but reversed. `@=` so [count] works
	xnoremap gK <esc><cmd>keeppatterns '<,'>-global/$/normal! ddpkJ<cr>
	noremap! <c-r><c-d> <c-r>=strftime('%F')<cr>
	noremap! <c-r><c-t> <c-r>=strftime('%T')<cr>
	noremap! <c-r><c-f> <c-r>=expand('%:t')<cr>
	noremap! <c-r><c-p> <c-r>=expand('%:p')<cr>
	xnoremap <expr> . "<esc><cmd>'<,'>normal! ".v:count1.'.<cr>'
]])


for i = 1, 8 do
	map({ "n", "t" }, "<Leader>" .. i, "<Cmd>tabnext " .. i .. "<CR>")
end

local opts = { noremap = true, silent = true }
vim.keymap.set("n", "yag", ":%y<CR>", opts)
vim.keymap.set("n", "vag", "ggVG", opts)
vim.keymap.set("n", "<leader>m", "<Cmd>make<CR>", opts)
vim.keymap.set("n", "n", "nzzzv")
vim.keymap.set("n", "N", "Nzzzv")
vim.keymap.set("v", "<", "<gv", opts)
vim.keymap.set("v", ">", ">gv", opts)
vim.keymap.set("n", "<ESC>", ":nohlsearch<CR>", opts)
map("n", "gl", "$", { desc = "Jump: End of line" })

map({ "n", "v", "x" }, "<CR>", ":", { desc = "Self explanatory" })

map({ "n", "v", "x" }, "<leader>r", ":edit!<CR>", { desc = "Reload current file" })
map({ "n", "v", "x" }, "<leader>v", "<Cmd>edit $MYVIMRC<CR>", { desc = "Edit " .. vim.fn.expand("$MYVIMRC") })
map({ "n", "v", "x" }, "<leader>z", "<Cmd>e ~/.config/zsh/.zshrc<CR>", { desc = "Edit .zshrc" })
map({ "n", "v", "x" }, "<leader>n", ":norm ", { desc = "ENTER NORM COMMAND." })
map({ "n", "v", "x" }, "<leader>o", "<Cmd>source %<CR>", { desc = "Source " .. vim.fn.expand("$MYVIMRC") })
map({ "n", "v", "x" }, "<leader>O", "<Cmd>restart<CR>", { desc = "Restart vim." })
map({ "n", "v", "x" }, "<C-s>", [[:s/\V]], { desc = "Enter substitue mode in selection" })
map({ "n", "v", "x" }, "<leader>i", [[<Cmd>tabedit .gitignore<CR>]], { desc = "Enter substitue mode in selection" })
map({ "n", "v", "x" }, "<leader>lf", vim.lsp.buf.format, { desc = "Format current buffer" })
map({ "v", "x", "n" }, "<C-y>", '"+y', { desc = "System clipboard yank." })
map({ "n" }, "<leader>p", preview_current_file, { desc = "Preview current file" })
map({ "n" }, "<leader>f", builtin.find_files, { desc = "Find editable files" })

function git_files() builtin.find_files({ no_ignore = true }) end

map({ "n" }, "<leader>g", builtin.live_grep)
map({ "n" }, "<leader>sg", git_files)
map({ "n" }, "<leader>sb", builtin.buffers)
map({ "n" }, "<leader>si", builtin.grep_string)
map({ "n" }, "<leader>so", builtin.oldfiles)
map({ "n" }, "<leader>sh", builtin.help_tags)
map({ "n" }, "<leader>sm", builtin.man_pages)
map({ "n" }, "<leader>G", builtin.git_commits)
map({ "n" }, "<leader>sr", builtin.lsp_references)
map({ "n" }, "<leader>sd", builtin.diagnostics)
-- map({ "n" }, "<leader>si", builtin.lsp_implementations)
map({ "n" }, "<leader>sT", builtin.lsp_type_definitions)
map({ "n" }, "<leader>ss", builtin.current_buffer_fuzzy_find)
map({ "n" }, "<leader>st", builtin.builtin)
-- map({ "n" }, "<leader>sc", builtin.git_bcommits)
map({ "n" }, "<leader>sk", builtin.keymaps)
map({ "n" }, "<leader>sa", require("actions-preview").code_actions)
map({ "n" }, "<M-n>", "<cmd>resize +2<CR>")
map({ "n" }, "<M-e>", "<cmd>resize -2<CR>")
map({ "n" }, "<M-i>", "<cmd>vertical resize +5<CR>")
map({ "n" }, "<M-m>", "<cmd>vertical resize -5<CR>")
map({ "n" }, "<leader>e", "<cmd>Oil<CR>")
map({ "n" }, "<leader>c", "1z=")
map({ "n" }, "<C-q>", ":copen<CR>", { silent = true })
map({ "n" }, "<leader>w", "<Cmd>update<CR>", { desc = "Write the current buffer." })
map({ "n" }, "<leader>q", "<Cmd>:quit<CR>", { desc = "Quit the current buffer." })
map({ "n" }, "<leader>Q", "<Cmd>:wqa<CR>", { desc = "Quit all buffers and write." })
map({ "n" }, "<C-f>", "<Cmd>Open .<CR>", { desc = "Open current directory in Finder." })
map({ "n" }, "<leader>a", ":edit #<CR>", { desc = "Switch to the alternate buffer" })
map({ "t" }, "<Esc>", "<C-\\><C-n>", { desc = "Make terminal mode appear normal" })


vim.keymap.set("n", "<C-d>", "<C-d>zz")
vim.keymap.set("n", "<C-u>", "<C-u>zz")
vim.keymap.set("n", "n", "nzzzv")
vim.keymap.set("n", "N", "Nzzzv")

vim.api.nvim_create_autocmd("BufWinEnter", {
	pattern = "*.jsx,*.tsx",
	group = vim.api.nvim_create_augroup("TS", { clear = true }),
	callback = function()
		vim.cmd([[set filetype=typescriptreact]])
	end
})
vim.cmd('colorscheme ' .. default_color)

local function style_completion_menu()
    vim.opt.pumblend = 0
    local hl = vim.api.nvim_set_hl
    local black = "#000000"
    local selected = "#252525"
    hl(0, "Pmenu", { fg = "#d3c6aa", bg = black })
    hl(0, "PmenuSel", { fg = "#ffffff", bg = selected, bold = true })
    hl(0, "PmenuKind", { fg = "#a7c080", bg = black })
    hl(0, "PmenuKindSel", { fg = "#a7c080", bg = selected })
    hl(0, "PmenuExtra", { fg = "#859289", bg = black })
    hl(0, "PmenuExtraSel", { fg = "#a7b0a3", bg = selected })
    hl(0, "PmenuMatch", { fg = "#e69875", bg = black, bold = true })
    hl(0, "PmenuMatchSel", { fg = "#e69875", bg = selected, bold = true })
    hl(0, "PmenuSbar", { bg = black })
    hl(0, "PmenuThumb", { bg = "#555555" })
    hl(0, "PmenuBorder", { fg = "#555555", bg = black })
end

vim.api.nvim_create_autocmd("ColorScheme", {
    group = vim.api.nvim_create_augroup("completion_menu_colors", { clear = true }),
    callback = style_completion_menu,
})
style_completion_menu()
