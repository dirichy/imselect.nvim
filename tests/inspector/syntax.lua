vim.opt.rtp:prepend(vim.fn.getcwd())
require("imselect").setup({ driver = false })
local syntax = require("imselect.syntax")
vim.opt.virtualedit = "onemore"
vim.bo.filetype = "text"
vim.api.nvim_set_current_line("plain text")
vim.api.nvim_win_set_cursor(0, { 1, 5 })
assert(syntax.in_text(0), "without a parser preserve mode-only switching")
vim.bo.filetype = "lua"

-- Reparse edits in place, rather than retaining a stale text classification.
local buffer = vim.api.nvim_get_current_buf()
vim.api.nvim_buf_set_lines(buffer, 0, -1, false, { "-- hello" })
vim.api.nvim_win_set_cursor(0, { 1, 5 })
assert(syntax.in_text(buffer))
vim.api.nvim_buf_set_lines(buffer, 0, -1, false, { "local value = 1" })
assert(not syntax.in_text(buffer))
print("syntax: OK")

-- Reparse document boundaries in place, including an unfinished document body.
vim.bo.filetype = "tex"
vim.api.nvim_buf_set_lines(buffer, 0, -1, false, { [[\documentclass{article}]], [[\unknown{value}]] })
vim.api.nvim_win_set_cursor(0, { 2, 10 })
assert(not require("imselect.inspector").inspect(buffer), "a class identifies an unfinished preamble")
vim.api.nvim_buf_set_lines(buffer, 1, 1, false, { [[\begin{document}]] })
vim.api.nvim_win_set_cursor(0, { 3, 10 })
assert(
	require("imselect.inspector").inspect(buffer),
	"inserting document begin restores body text without document end"
)
vim.api.nvim_buf_set_lines(buffer, 1, 2, false, {})
vim.api.nvim_win_set_cursor(0, { 2, 10 })
assert(not require("imselect.inspector").inspect(buffer), "removing document begin restores the preamble default")
vim.api.nvim_buf_set_lines(buffer, 0, 1, false, {})
vim.api.nvim_win_set_cursor(0, { 1, 10 })
assert(require("imselect.inspector").inspect(buffer), "removing the class preserves fragment text behavior")
print("preamble reparsing: OK")
