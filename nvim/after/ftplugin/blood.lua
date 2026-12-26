vim.bo.commentstring = "// %s"
vim.bo.comments = ":///,://"
vim.bo.expandtab = true
vim.bo.shiftwidth = 4
vim.bo.tabstop = 4
vim.cmd.compiler("blood")

if vim.bo.buftype == "" and pcall(vim.treesitter.language.add, "blood") then
	vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
end
