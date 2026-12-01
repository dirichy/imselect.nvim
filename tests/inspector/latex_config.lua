vim.opt.rtp:prepend(vim.fn.getcwd())
vim.opt.virtualedit = "onemore"

local function check(lines, row, needle, expected, message)
	local buffer = vim.api.nvim_create_buf(true, false)
	vim.api.nvim_set_current_buf(buffer)
	vim.bo[buffer].filetype = "tex"
	vim.api.nvim_buf_set_lines(buffer, 0, -1, false, lines)
	-- Require a real LaTeX parser so fallback-to-text cannot hide failures.
	assert(vim.treesitter.get_parser(buffer, "latex"))
	local col = needle == "" and #lines[row] or assert(lines[row]:find(needle, 1, true)) - 1
	vim.api.nvim_win_set_cursor(0, { row, col })
	assert(require("imselect").inspect() == expected, message)
end
-- Exercise the public configuration without selecting a native input-method driver.
local imselect = require("imselect")
local syntax = require("imselect.syntax")
local builtin = require("imselect.inspector.builtin.latex")
local in_text = builtin.in_text
local options = { filename_ascii = false }
assert(not pcall(imselect.setup, {
	driver = false,
	inspectors = { language = { latex = options, unsupported = {} } },
}), "invalid setup must not partially change built-in options")
check({ [[\input{chapter.tex}]] }, 1, "chapter", false, "invalid setup preserves the built-in filename policy")
imselect.setup({ driver = false, inspectors = { language = { latex = options } } })
assert(builtin.in_text == in_text, "setup configures the existing classifier without creating a new function")
options.filename_ascii = true -- Changing the caller's table must not change the configured inspector.
check({ [[\input{}]] }, 1, "}", true, "empty filename recovery respects the configured input policy")
check({ [[\input{]] }, 1, "", true, "unfinished filename recovery respects the configured input policy")
check({ [[\import{dir/}{} tail]] }, 1, "} tail", true, "empty imported filenames respect the configured input policy")
check({ [[\documentclass{}]] }, 1, "}", false, "empty class names stay ASCII with text filenames")
check({ [[\href{}{}]] }, 1, "}", false, "empty URLs stay ASCII with text filenames")
check(
	{ [[\begin{lstlisting}]], [[\input{}]], [[\end{lstlisting}]] },
	2,
	"}",
	false,
	"code does not restore input for apparent file commands"
)
check({ [[\input{章节.tex}]] }, 1, "章节", true, "filename_ascii=false restores input for filenames")
assert(syntax.in_text(vim.api.nvim_get_current_buf()), "direct syntax calls share the configured options")
assert(
	builtin.in_text(syntax.context(vim.api.nvim_get_current_buf())),
	"direct language calls share the configured options"
)
imselect.set_inspector(function()
	return false
end)
check({ [[\input{章节.tex}]] }, 1, "章节", true, "explicit built-in selection takes precedence over global")
imselect.set_inspector(nil)
check({ [[\includegraphics{示意图.pdf}]] }, 1, "示意图", true, "configured image paths restore input")
check({ [[\includegraphics*{示意图.pdf}]] }, 1, "示意图", true, "configured starred image paths restore input")
check({ [[\bibliography{参考文献}]] }, 1, "参考文献", true, "configured bibliography paths restore input")
check({ [[\addbibresource{文献.bib}]] }, 1, "文献", true, "configured bibliography patterns restore input")
check({ [[\import{章节/}{正文.tex}]] }, 1, "章节", true, "configured directories restore input")
check({ [[$\includegraphics{示意图.pdf}$]] }, 1, "示意图", true, "filename setting applies inside math too")
check({ [[\usepackage{hyperref}]] }, 1, "hyperref", false, "filename setting does not change package identifiers")
check({ [[\documentclass{article}]] }, 1, "article", false, "filename setting does not change class identifiers")
check(
	{ [[\includegraphics[width={2cm}]{示意图.pdf}]] },
	1,
	"2cm",
	false,
	"filename setting does not change dimensions"
)
-- The same built-in options apply to an injected tree, including after removing an override.
local markdown = vim.api.nvim_create_buf(true, false)
vim.api.nvim_set_current_buf(markdown)
vim.bo.filetype = "markdown"
vim.api.nvim_buf_set_lines(markdown, 0, -1, false, { "```latex", [[\input{章节.tex}]], "```" })
vim.api.nvim_win_set_cursor(0, { 2, 7 })
assert(require("imselect.syntax").context(markdown).language == "latex", "require a real injected LaTeX tree")
assert(require("imselect").inspect(), "LaTeX settings apply inside Markdown injections")
vim.api.nvim_buf_set_lines(markdown, 1, 2, false, { [[\input{}]] })
vim.api.nvim_win_set_cursor(0, { 2, 7 })
assert(require("imselect").inspect(), "empty injected filenames respect configured text input")
imselect.set_inspector(function()
	return false
end, { language = "latex" })
assert(not imselect.inspect(), "a custom language inspector still overrides the configured built-in")

require("imselect").set_inspector(nil, { language = "latex" })
assert(require("imselect").inspect(), "removing a language override preserves configured built-in options")
assert(syntax.in_text(markdown), "injected syntax calls use the shared configuration")
check({ [[\input{章节.tex}]] }, 1, "章节", true, "the built-in filename setting survives removal of the override")
vim.bo.filetype = "plaintex"
assert(require("imselect").inspect(), "plaintex uses the same latex configuration")
print("LaTeX configuration: OK")
