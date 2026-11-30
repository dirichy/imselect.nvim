vim.opt.rtp:prepend(vim.fn.getcwd())
vim.opt.virtualedit = "onemore"
local syntax = require("imselect.syntax")

local function check(lines, row, needle, expected, message)
	local buffer = vim.api.nvim_create_buf(true, false)
	vim.api.nvim_set_current_buf(buffer)
	vim.bo[buffer].filetype = "tex"
	vim.api.nvim_buf_set_lines(buffer, 0, -1, false, lines)
	-- Require a real LaTeX parser so fallback-to-text cannot hide failures.
	assert(vim.treesitter.get_parser(buffer, "latex"))
	local col = needle == "" and #lines[row] or assert(lines[row]:find(needle, 1, true)) - 1
	vim.api.nvim_win_set_cursor(0, { row, col })
	assert(syntax.in_text(buffer) == expected, message)
end
check({ "Some prose" }, 1, "prose", true, "LaTeX prose is text")
check({ "% a comment" }, 1, "comment", true, "LaTeX comments are text")
check({ "% a comment" }, 1, "", true, "LaTeX line comments extend at EOL")
check({ "" }, 1, "", true, "empty lines are text")
check({ [[\]] }, 1, "", false, "a backslash starts an ASCII command")
check({ [[\foo]] }, 1, "", false, "command names extend at EOL")
check({ [[\foo bar]] }, 1, " bar", false, "command names extend before whitespace")
check({ [[\foo{}]] }, 1, "{}", false, "command names extend before arguments")
check({ [[\foo ]] }, 1, "", true, "whitespace ends command names")
check({ [[\section{标题}]] }, 1, "{", false, "built-in command names extend before arguments")
check({ [[\section*{标题}]] }, 1, "{", false, "starred command names extend before arguments")
check({ [[\text{文本}]] }, 1, "{", false, "text mode command names select ASCII")
check({ [[\begin{equation}]] }, 1, "{", false, "environment command names select ASCII")
check({ [[\todo{事项}]] }, 1, "{", false, "todo command names select ASCII")
check({ [[\addbibresource{a.bib}]] }, 1, "{", false, "commands without a command field select ASCII")
check({ [[\item 内容]] }, 1, " 内容", false, "item command names extend before whitespace")
check({ [[\section{标题}]] }, 1, "标题", true, "built-in command arguments remain text")
check({ [[\section 内容]] }, 1, "内容", true, "whitespace ends built-in command names")
check({ [[\label{sec:intro}]] }, 1, "sec:intro", false, "label names select ASCII")
check({ [[\ref{sec:intro}]] }, 1, "sec:intro", false, "reference keys select ASCII")
check({ [[\ref{}]] }, 1, "}", false, "empty reference arguments select ASCII")
check({ [[\ref{sec:intro}]] }, 1, "", true, "closing reference arguments restores text immediately")
check({ [[\ref{sec:intro}正文]] }, 1, "正文", true, "prose after references restores input without whitespace")
check({ [[\cite[参见][第12页]{knuth1984}]] }, 1, "参见", true, "citation prenotes are text")
check({ [[\cite[参见][第12页]{knuth1984}]] }, 1, "第12页", true, "citation postnotes are text")
check({ [[\cite[参见][第12页]{knuth1984}]] }, 1, "knuth1984", false, "citation keys select ASCII")
check({ [[\cite[参见][第12页]{}]] }, 1, "}", false, "empty citation keys select ASCII")
check({ [[$\cite[参见]{key}$]] }, 1, "参见", true, "citation notes inside math remain text")
check({ [[\href{https://example.org}{参考资料}]] }, 1, "https", false, "hyperlink URLs select ASCII")
check({ [[\href{https://example.org}{参考资料}]] }, 1, "参考资料", true, "hyperlink labels restore input")
check(
	{ [[\href{https://example.org}{参考资料}]] },
	1,
	"{参考资料",
	true,
	"after URLs follows the next argument context"
)
check(
	{ [[$\href{https://example.org}{参考资料}$]] },
	1,
	"参考资料",
	true,
	"hyperlink labels inside math remain text"
)
check({ [[\href{https://example.org}{参考资料}]] }, 1, "", true, "closing hyperlinks restores text immediately")
check(
	{ [[\includegraphics[width=0.8\linewidth]{示意图.png}]] },
	1,
	"width",
	false,
	"graphics option keys select ASCII"
)
check(
	{ [[\includegraphics[width=0.8\linewidth]{示意图.png}]] },
	1,
	"0.8",
	false,
	"graphics option values select ASCII"
)
check({ [[\includegraphics[]{示意图.png}]] }, 1, "]", false, "empty graphics options select ASCII")
check(
	{ [[\includegraphics[width=0.8]{示意图.png}]] },
	1,
	"{示意图",
	true,
	"closing options follows the filename context"
)
check(
	{ [[\includegraphics[width=0.8\linewidth]{示意图.png}]] },
	1,
	"示意图",
	true,
	"filenames inherit prose context"
)
check({ [[$\includegraphics{示意图.png}$]] }, 1, "示意图", false, "filenames inherit math context")
check({ [[\usepackage{hyperref,natbib}]] }, 1, "hyperref", false, "package names select ASCII")
check({ [[\bibliography{参考文献}]] }, 1, "参考文献", true, "bibliography filenames inherit prose context")
check({ [[\setlength{\parindent}{2em}]] }, 1, "2em", true, "unclassified arguments inherit prose context")
check({ [[\unknown[width=0.8]{内容}]] }, 1, "width", true, "unknown options inherit prose context")
check({ [[$\unknown[width=0.8]{x}$]] }, 1, "width", false, "unknown options inherit math context")
check({ [[普通[方括号]正文]] }, 1, "方括号", true, "plain brackets remain text")
check({ [[% \ref{sec:intro}]] }, 1, "sec:intro", true, "references inside comments remain text")
check({ [[% \foo]] }, 1, "", true, "commands inside comments remain text")
check({ [[% \section]] }, 1, "", true, "built-in commands inside comments remain text")
check({ [[$x$]] }, 1, "", true, "closing inline math restores text immediately")
check({ [[\(x\)]] }, 1, "", true, "closing parenthesized math restores text immediately")
check({ [=[\[x\]]=] }, 1, "", true, "closing display math restores text immediately")
check({ [[$\text{x}$]] }, 1, "}$", true, "text arguments remain text before their closing brace")
check({ [[$\text{x}$ tail]] }, 1, "$ tail", false, "closing text arguments returns to math immediately")
check({ [[Some $x + y$ prose]] }, 1, "x", false, "inline math selects ASCII")
check({ [[Some \(x + y\) prose]] }, 1, "x", false, "parenthesized math selects ASCII")
check({ [=[\[x + y\]]=] }, 1, "x", false, "display math selects ASCII")
check({ [[\begin{equation}]], "x + y", [[\end{equation}]] }, 2, "x", false, "math environments select ASCII")
check({ [[$x + \text{some prose}$]] }, 1, "prose", true, "text inside math restores input")
check({ [[\begin{verbatim}]], "some code", [[\end{verbatim}]] }, 2, "code", true, "verbatim follows its comment node")
check({ [[\begin{verbatim}]], "some code", [[\end{verbatim}]] }, 2, "", true, "verbatim remains text at EOL")
check({ [[\begin{comment}]], "some text", [[\end{comment}]] }, 2, "text", true, "comment environments are text")
check({ [[\begin{lstlisting}]], "some code", [[\end{lstlisting}]] }, 2, "code", false, "listings select ASCII")
print("LaTeX syntax: OK")
