local support = dofile("tests/support/vimtex.lua")
local fixture = support.write_fixture()

local notify = vim.notify
local ok, err = pcall(function()
	support.open_fixture(fixture)
	local imselect = require("imselect")
	local inspect = require("imselect.inspector.vimtex")
	assert(type(inspect) == "function")
	local buffer = vim.api.nvim_get_current_buf()
	local preamble = vim.api.nvim_buf_get_lines(buffer, 0, 3, false)
	local document_end = vim.api.nvim_buf_get_lines(buffer, -2, -1, false)[1]
	local notifications = {}
	vim.notify = function(message, level)
		notifications[#notifications + 1] = { message = message, level = level }
	end

	local function check(text, expected, preamble_line)
		local lines = vim.split(text, "\n", { plain = true })
		local start = preamble_line or #preamble + 1
		local caret
		for row, line in ipairs(lines) do
			local col = line:find("▏", 1, true)
			if col then
				caret = { start + row - 1, col - 1 }
				lines[row] = line:gsub("▏", "")
				break
			end
		end
		local document = vim.deepcopy(preamble)
		if preamble_line then
			table.remove(document, preamble_line)
		end
		for i, line in ipairs(lines) do
			table.insert(document, start + i - 1, line)
		end
		document[#document + 1] = document_end
		vim.api.nvim_buf_set_lines(buffer, 0, -1, false, document)
		-- Replacing the document between multiline cases can leave cached syntax state.
		if #lines > 1 then
			vim.cmd("syntax sync fromstart")
		end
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

	-- Dedicated groups override prose or math independently of the command text.
	check([[\begin{▏}]], false)
	check([[\begin{figure}▏]], true)
	check([=[\bibitem[显示▏标签]{key}]=], true)
	check([=[\bibitem[显示标签]{▏}]=], false)
	check([[\crefrange{sec:a}▏{sec:b}]], true)
	check([[\crefrange{sec:a}{▏}]], false)
	check([=[\hyperref[▏]{说明}]=], false)
	check([=[\hyperref[key]{▏}]=], true)
	check([[\url{▏}]], false)
	check([[\texorpdfstring{标题}{▏}]], true)
	check([[\title{▏}]], true)
	check([[\footnote{▏}]], true)
	check([[\todo{▏}]], true)
	check([[\gls{▏}]], false)
	check([[\acrfull{▏}]], false)
	check([[\newacronym{▏}{简称}{全称}]], false)
	check([[\newacronym{ime}{▏}{全称}]], true)
	check([[\newacronym{ime}{IME}{▏}]], true)
	check([[\newcommand{▏}]], false)
	check([[\newenvironment{▏}{}{}]], false)
	check([[\newtheorem{▏}{标题}]], false)
	check([=[\newtheorem{lemma}[▏]{引理}]=], false)
	check([=[\newtheorem{lemma}{引理}[▏]]=], false)
	check([[\newtheorem{lemma}{▏}]], true)
	check([=[\parbox[t][▏]{2em}{正文}]=], false)
	check([[\parbox{▏}{正文}]], false)
	check([[\parbox{2em}{▏}]], true)
	check([=[\begin{minipage}[t][▏]{2em}]=], false)
	check([[\begin{tabular}{@{▏}p{2em}}]], false)
	check([[\begin{tabularx}{▏}{X}]], false)
	check([[\begin{tabularx}{2em}{▏}]], false)
	check([[\num{▏}]], false)
	check([[\qtyrange{1}{2}{▏}]], false)
	check([[\numrange{1}{▏}]], true)
	check([[\begin{minted}{▏}]], false)
	check([[\mintinline{▏}{pass}]], false)
	check([[\mintinline{python}{▏}]], true)

	-- File groups distinguish identifiers from names only when their owner is known.
	check([[\usepackage{amsmath,▏]], false)
	check([[\usepackage{amsmath}▏]], true)
	check([=[\documentclass[12pt]{▏}]=], false, 1)
	check([=[\documentclass[▏]=], false, 1)
	check("\\documentclass[12pt]\n{▏}", false, 1)
	check("\\usepackage[pdftitle={甲,乙}]\n  {hyperref,▏}", false, 2)
	check([=[\usepackage[pdftitle={甲]乙}]{▏}]=], false)
	check([[\includeonly{章节,▏}]], true)
	check([[\bibliography{文献,▏}]], true)
	check([[\input{文▏件.tex}]], true)
	check([=[\includegraphics[width=2cm]{示▏意图.pdf}]=], true)
	check([[\import{章▏节/}{正文}]], true)
	check([[\import{章节/}{正▏文}]], true)

	-- The entire recognized option list uses ASCII until its closing bracket.
	check([=[\includegraphics[▏]{}]=], false)
	check([=[\includegraphics[width=▏]=], false)
	check([=[\includegraphics[width= ▏]{图}]=], false)
	check([=[\includegraphics[width={▏}]{图}]=], false)
	check([=[\includegraphics[width={2▏cm}]{图}]=], false)
	check([=[\includegraphics[width={2cm}▏]{图}]=], false)
	check([=[\includegraphics[width={2cm}]▏{图}]=], true)
	check([=[\includegraphics[keepaspectratio,▏]{图}]=], false)
	check([=[\includegraphics[width=2cm]▏{图}]=], true)
	check([=[\usepackage[pdftitle={甲,▏乙}]{hyperref}]=], false)
	check([=[\usepackage[pdftitle={{甲}▏乙}]{hyperref}]=], false)
	check([=[\usepackage[pdftitle={甲[乙],▏丙}]{hyperref}]=], false)
	check([=[\usepackage[pdftitle={甲]乙,▏丙}]{hyperref}]=], false)
	check([=[\usepackage[pdftitle={甲\}乙,▏丙}]{hyperref}]=], false)
	check([=[\usepackage[pdftitle={甲\%乙,▏丙}]{hyperref}]=], false)
	check([=[\usepackage[pdftitle={甲}\,▏]{hyperref}]=], false)
	check([=[\usepackage[pdftitle\={甲▏}]{hyperref}]=], false)
	check([=[\usepackage[pdftitle={甲}▏]{hyperref}]=], false)
	check([=[\usepackage[pdftitle={甲} ,▏]{hyperref}]=], false)
	check("\\usepackage[pdftitle={甲,\n▏乙}]{hyperref}", false)
	check("\\usepackage[pdftitle={甲} % } , ]\n ▏]{hyperref}", false)
	check("\\usepackage[pdftitle={甲} % } , ]\n ,▏]{hyperref}", false)
	check([=[\usepackage[pdftitle={见\ref{▏}}]{hyperref}]=], false)
	check([=[\usepackage[pdftitle={\href{https://x}{文字▏}}]{hyperref}]=], false)
	check([=[\unknown[width=▏]{}]=], true)

	check([=[\section[短题]{▏]=], true)
	check([[\rule{▏]], true)
	check([[\hspace{2cm▏}]], true)
	check([[\setlength{\parindent}{▏}]], true)
	check([[\setcounter{section}{▏}]], true)
	check([[\textcolor{red}{▏}]], true)
	check([[$\setlength{\parindent}{▏}$]], false)

	local synmaxcol = vim.bo.synmaxcol
	vim.bo.synmaxcol = 0
	check("\\usepackage{" .. ("x"):rep(4096) .. "▏}", true)
	vim.bo.synmaxcol = synmaxcol
	assert(#notifications == 0, "normal inspection must not report fallback warnings")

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
