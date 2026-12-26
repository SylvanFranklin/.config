return {
	cmd = { "blood", "lsp" },
	filetypes = { "blood" },
	root_dir = function(bufnr, on_dir)
		local root = vim.fs.root(bufnr, "workspace.blood") or vim.fs.root(bufnr, "package.blood")
		on_dir(root or vim.fs.dirname(vim.api.nvim_buf_get_name(bufnr)))
	end,
}
