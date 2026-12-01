vim.opt.rtp:prepend(vim.fn.getcwd())
require("imselect").setup({ driver = false })
local util = require("imselect.inspector.util")
local global = require("imselect.inspector.builtin.global")
vim.opt.virtualedit = "onemore"
vim.bo.filetype = "text"
vim.api.nvim_set_current_line("plain text")
vim.api.nvim_win_set_cursor(0, { 1, 5 })
assert(global.in_text(0), "without a parser preserve mode-only switching")
vim.bo.filetype = "lua"

-- Reparse edits in place, rather than retaining a stale text classification.
local buffer = vim.api.nvim_get_current_buf()
vim.api.nvim_buf_set_lines(buffer, 0, -1, false, { "-- hello" })
vim.api.nvim_win_set_cursor(0, { 1, 5 })
assert(global.in_text(buffer))
vim.api.nvim_buf_set_lines(buffer, 0, -1, false, { "local value = 1" })
assert(not global.in_text(buffer))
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

-- Both paths converge without revisiting their shared ancestors.
vim.bo.filetype = "lua"
for _, case in ipairs({
	{ { [[local s = "aa"]] }, 1, 10 },
	{ { [[local s = "aa"]] }, 1, 11 },
	{ { [[local s = "aa"]] }, 1, 13 },
	{ { [[local s = "aa"]] }, 1, 14 },
	{ { [[local s = "aa]] }, 1, 13 },
	{ { "--" }, 1, 2 },
	{ { "--[[aa]]" }, 1, 8 },
	{ { "-- comment", "local x=1" }, 2, 0 },
	{ { "local x=a+1" }, 1, 9 },
}) do
	vim.api.nvim_buf_set_lines(buffer, 0, -1, false, case[1])
	vim.api.nvim_win_set_cursor(0, { case[2], case[3] })
	local context = util.context(buffer)
	local root = assert(context.root)
	local seen = {}
	for node, child in util.nodes_at_cursor(context, util.left_node(context)) do
		assert(not seen[node:id()], "shared ancestors must only be visited once")
		seen[node:id()] = true
		assert(not child or child:parent() == node, "child must describe the actual traversal path")
	end
	assert(seen[root:id()], "the traversal reaches ambient file context")
end

-- An explicit closed right edge wins over the next node's default closed left edge.
local context = util.context(buffer)
local left = util.left_node(context)
local default_nodes = util.nodes_at_cursor(context, left)
assert(assert(default_nodes()):type() == "+", "a default open right edge selects the right node")
local closed_nodes = util.nodes_at_cursor(context, left, function(node)
	if node:type() == "identifier" then
		return true
	end
end)
assert(assert(closed_nodes()):type() == "identifier", "an explicit closed right edge selects the left node")
print("insertion boundaries: OK")
