local M = {}

function M.write_fixture()
	local fixture = vim.fn.tempname() .. ".tex"
	assert(
		vim.fn.writefile({
			[[\documentclass{article}]],
			[[\usepackage{amsmath,array,cleveref,glossaries,graphicx,hyperref,import,minted,siunitx,tabularx,todonotes}]],
			[[\begin{document}]],
			"",
			[[\end{document}]],
		}, fixture) == 0
	)
	return fixture
end

function M.open_fixture(fixture)
	local vimtex = assert(vim.env.VIMTEX_RTP, "Set VIMTEX_RTP to the VimTeX checkout")
	vim.opt.rtp:prepend(vim.fn.getcwd())
	vim.opt.rtp:prepend(vimtex)
	vim.opt.virtualedit = "onemore"
	vim.g.vimtex_compiler_enabled = 0
	vim.g.vimtex_view_enabled = 0
	vim.cmd("filetype plugin on")
	vim.cmd("syntax on")
	vim.cmd.edit(fixture)
	assert(vim.fn.exists("b:vimtex_syntax") == 1)
	assert(vim.treesitter.get_parser(0, "latex"))
end

return M
