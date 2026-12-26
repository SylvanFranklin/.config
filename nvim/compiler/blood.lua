-- :make runs `blood check`; :make test, :make lint, etc. run other verbs.
vim.g.current_compiler = "blood"

-- Blood prints paths relative to the project root, not to the working directory.
local root = vim.fs.root(0, "workspace.blood") or vim.fs.root(0, "package.blood") or vim.fn.getcwd()
local dir = vim.fn.escape(vim.fn.shellescape(root), "%#")

vim.bo.makeprg = ("(cd %s && echo 'Blood root:' %s && set -- $* && blood ${@:-check})"):format(dir, dir)
vim.bo.errorformat = table.concat({
	"%DBlood root: %f",
	"[%*[a-z]] rejected %m at %f:%l:%c",
	"[%*[a-z]] rejected %m at %f:%l:%c %.%#",
	"%f:%l:%c: %tarning %m",
	"%f:%l:%c: %trror %m",
	"%f:%l:%c: %m",
	"%.%#blood failure: %m (%f:%l)",
	-- Hide the source excerpts.
	"%-G%*[ ]--> %.%#",
	"%-G%*[ ]|%.%#",
	"%-G%*[0-9] |%.%#",
}, ",")
