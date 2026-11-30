local M = {}

local default_packages = "amsmath,array,cleveref,glossaries,graphicx,hyperref,import,minted,siunitx,tabularx,todonotes"

function M.write_fixture(profile)
	profile = profile or {}
	local fixture = vim.fn.tempname() .. ".tex"
	local document = {
		[[\documentclass{article}]],
		"\\usepackage{" .. (profile.packages or default_packages) .. "}",
	}
	vim.list_extend(document, profile.preamble or {})
	vim.list_extend(document, { [[\begin{document}]], "", [[\end{document}]] })
	assert(vim.fn.writefile(document, fixture) == 0)
	return fixture, document
end

function M.parse_sample(text)
	local lines, points = {}, {}
	for row, raw in ipairs(vim.split(text, "\n", { plain = true })) do
		local parts, col = {}, 0
		for _, char in ipairs(vim.fn.split(raw, "\\zs")) do
			if char == "▏" or char == "¦" or char == "◇" then
				points[#points + 1] = { row = row, col = col, marker = char }
			else
				parts[#parts + 1] = char
				col = col + #char
			end
		end
		lines[row] = table.concat(parts)
	end
	return lines, points
end

-- Replace either the empty body line or one preamble line in the fixture.
function M.place_sample(buffer, document, lines, preamble_line)
	local row = preamble_line or #document - 1
	local sample = vim.list_slice(document, 1, row - 1)
	vim.list_extend(sample, lines)
	vim.list_extend(sample, document, row + 1)
	vim.api.nvim_buf_set_lines(buffer, 0, -1, false, sample)
	return row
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
