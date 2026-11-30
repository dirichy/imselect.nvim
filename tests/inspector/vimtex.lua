local support = dofile("tests/support/vimtex.lua")
local fixture = support.write_fixture()

local notify = vim.notify
local ok, err = pcall(function()
	support.open_fixture(fixture)
	local imselect = require("imselect")
	local inspect = require("imselect.inspector.vimtex")
	assert(type(inspect) == "function")
	local buffer = vim.api.nvim_get_current_buf()
	local notifications = {}
	vim.notify = function(message, level)
		notifications[#notifications + 1] = { message = message, level = level }
	end

	local function check(text, expected)
		local lines = vim.split(text, "\n", { plain = true })
		local caret
		for row, line in ipairs(lines) do
			local col = line:find("▏", 1, true)
			if col then
				caret = { row + 3, col - 1 }
				lines[row] = line:gsub("▏", "")
				break
			end
		end
		vim.api.nvim_buf_set_lines(buffer, 3, -2, false, lines)
		vim.api.nvim_win_set_cursor(0, assert(caret))
		local actual = imselect.inspect()
		assert(actual == expected, ("%s (expected %s, got %s)"):format(text, tostring(expected), tostring(actual)))
	end
	check([[\href{▏}{}]], true)
	imselect.set_inspector(inspect, { filetype = "tex" })
	check([[\ref{▏]], false)
	check([[\ref{▏}]], false)
	check([[\ref{key▏}]], false)
	check([[\ref{key}▏]], true)
	check([[\ref{key}▏后文]], true)
	check([[\ref{key} ▏后文]], true)
	check("\\ref{key}\n▏后文", true)
	check("\\ref{\n▏\n}", false)
	check("\\ref{key\n▏}", false)
	check("\\ref\n▏{key}", true)
	check([[\section{参见\ref{key}▏}]], true)
	check([[\section{参见\ref{key} ▏}]], true)
	check([[\section{{分组}▏后文}]], true)
	check([[\ref{key▏% 注释]], false)
	check([[\ref{key% }▏]], true)
	check("\\ref{\nkey % }\n}▏", true)
	check([[\section{转义的 \}▏ 字符}]], true)
	check([[\cite{key}▏]], true)
	check([[\cite[]▏{key}]], true)
	check([[\cite[]{▏key}]], false)
	check([[$x+\cite[]▏{key}$]], false)
	check([[\cite[参见][▏]{key}]], true)
	check([[\cite[参见][第12页]{▏}]], false)
	check([[\cite[参见] ▏{key}]], true)
	check([[\cite[附注{括]号}]{▏}]], false)
	check([[\cite[附注{括]▏号}]{key}]], true)
	check([[\cite[附注{括]号}]▏{key}]], true)
	check([[\href{▏]], false)
	check([[\href{▏}{}]], false)
	check([[\href{}▏{}]], true)
	check([[\href{https://example.org}{▏]], true)
	check([[\href{}{▏}]], true)
	check([[\href{https://example.org}{参考▏资料}]], true)
	check([[\href{https://example.org}{👩中▏文}]], true)
	check([[\href{https://example.org}{参考资料}▏]], true)
	check([[\href{https://example.org}{见\cite{key}▏}]], true)
	check([[\href{https://example.org}{A\}▏B}]], true)
	check([[\href{https://example.org}{前▏$x$}]], true)
	check([[\href{https://example.org}{$▏x$}]], false)
	check([[\href{https://example.org}{$x▏+y$}]], false)
	check([[\href{https://example.org}{$x$▏}]], true)
	check([[\href{https://example.org}{$x+\text{单位▏}$}]], true)
	check([[\href{https://example.org}{$x+\text{单位{字}▏}$}]], true)
	check([[$x+\cite[附注{字}▏]{key}$]], true)
	check([[\href{https://example.org}{$x+\text{单位}▏$}]], false)
	check([[$x+\text{单位}▏+y$]], false)
	check([[\href{https://example.org}{\foo▏}]], false)
	check([[\section*▏{标题}]], false)
	check("\\begin{lstlisting}\n▏{x}\n\\end{lstlisting}", false)
	assert(#notifications == 0, "normal inspection must not report fallback warnings")

	local synmaxcol = vim.bo.synmaxcol
	vim.bo.synmaxcol = 7
	check([[\cite[]▏{key}]], false)
	check([[\cite[]▏{key}]], false)
	vim.bo.synmaxcol = synmaxcol
	assert(#notifications == 1 and notifications[1].message:find("synmaxcol", 1, true))
	assert(notifications[1].level == vim.log.levels.WARN)

	vim.cmd("syntax off")
	check([[\href{▏}{}]], true)
	check([[\href{▏}{}]], true)
	assert(#notifications == 2 and notifications[2].message:find("VimTeX syntax is unavailable", 1, true))
	assert(notifications[2].level == vim.log.levels.WARN)
	vim.cmd("syntax on")
	check([[\href{▏}{}]], false)
	assert(#notifications == 2, "restoring VimTeX syntax must resume inspection without a warning")

	local vimtex_syntax = vim.b[buffer].vimtex_syntax
	vim.b[buffer].vimtex_syntax = nil
	check([[\href{▏}{}]], true)
	assert(#notifications == 2, "missing VimTeX must share the unavailable-syntax warning")
	vim.b[buffer].vimtex_syntax = vimtex_syntax
	imselect.set_inspector(nil, { filetype = "tex" })
	check([[\href{▏}{}]], true)
end)
vim.notify = notify
vim.fn.delete(fixture)
assert(ok, err)
print("VimTeX inspector positions: OK")
