vim.opt.rtp:prepend(vim.fn.getcwd())

local imselect = require("imselect")
local first = vim.api.nvim_get_current_buf()
local second = vim.api.nvim_create_buf(true, false)
vim.bo[first].filetype = "lua"
vim.bo[second].filetype = "lua"
local selected
local function inspector(scope, result)
	return function(buffer)
		assert(buffer == vim.api.nvim_get_current_buf())
		selected = scope
		return result
	end
end
local function expect(scope, result)
	assert(imselect.inspect() == result)
	assert(selected == scope, tostring(selected))
end

imselect.set_inspector(inspector("global", true))
expect("global", true)
imselect.set_inspector(inspector("language", false), { language = { "lua", "text" } })
expect("language", false)
imselect.set_inspector(inspector("buffer", true), { buffer = true })
expect("buffer", true)
vim.bo[first].filetype = "text"
expect("buffer", true)
vim.api.nvim_set_current_buf(second)
expect("language", false)
imselect.set_inspector(inspector("second", true), { buffer = 0 })
expect("second", true)
imselect.set_inspector(nil, { buffer = second })
expect("language", false)
vim.bo[second].filetype = "text"
expect("language", false)
vim.bo[second].filetype = "python"
expect("global", true)
imselect.set_inspector(inspector("replacement", false))
expect("replacement", false)
vim.api.nvim_set_current_buf(first)
expect("buffer", true)
imselect.set_inspector(nil, { buffer = first })
expect("language", false)
imselect.set_inspector(nil, { language = { "lua", "text" } })
expect("replacement", false)
imselect.set_inspector(nil)
assert(
	imselect.inspect() == require("imselect.inspector.builtin.global").in_text(first),
	"removing global restores syntax detection"
)

-- Reject an invalid scope without partially changing valid registrations.
imselect.set_inspector(inspector("language", false), { language = "text" })
local fn = inspector("invalid", true)
for _, scope in ipairs({
	{ buffer = true, language = "text" },
	{ buffer = -1 },
	{ buffer = 1.5 },
	{ buffer = "current" },
	{ language = {} },
	{ language = "" },
	{ language = false },
	{ language = { "text", false } },
}) do
	assert(not pcall(imselect.set_inspector, fn, scope), vim.inspect(scope))
end
expect("language", false)

-- An inspector closure must live as long as its buffer, including :bdelete,
-- and become collectible on :bwipeout, even before setup() is called.
local weak = setmetatable({}, { __mode = "v" })
-- Keep temporary strong references in a separate stack frame for the GC check.
local function register_retained_inspector()
	local captured = {}
	local retained = function()
		return captured ~= nil
	end
	weak[1] = retained
	imselect.set_inspector(retained, { buffer = second })
end
register_retained_inspector()
vim.api.nvim_set_current_buf(second)
vim.api.nvim_set_current_buf(first)
vim.cmd("bdelete " .. second)
collectgarbage("collect")
assert(weak[1], "bdelete preserves buffer-local registrations")
vim.api.nvim_set_current_buf(second)
assert(imselect.inspect() == true)
vim.api.nvim_set_current_buf(first)
vim.api.nvim_buf_delete(second, { force = true })
collectgarbage("collect")
collectgarbage("collect")
assert(weak[1] == nil, "wipeout releases the inspector and its captured state")
expect("language", false)

-- The active injected language, rather than the buffer filetype, selects the scope.
local util = require("imselect.inspector.util")
vim.bo[first].filetype = "markdown"
vim.api.nvim_buf_set_lines(first, 0, -1, false, { "Host prose", "```lua", "local x = 1", "```" })
local context_seen
imselect.set_inspector(function(buffer, context)
	assert(buffer == first)
	context_seen = context
	return true
end, { language = "lua" })
imselect.set_inspector(function()
	return false
end, { language = { "markdown", "markdown_inline" } })
vim.api.nvim_win_set_cursor(0, { 3, 6 })
assert(util.context(first).language == "lua", "require a real injected Lua tree")
assert(imselect.inspect(), "injected Lua overrides the host Markdown inspector")
assert(context_seen and context_seen.root and context_seen.language == "lua")
vim.api.nvim_win_set_cursor(0, { 1, 4 })
assert(not imselect.inspect(), "host prose selects the Markdown inspector")
imselect.set_inspector(nil, { language = "lua" })
imselect.set_inspector(function()
	return true
end)
vim.api.nvim_win_set_cursor(0, { 3, 6 })
assert(imselect.inspect(), "unregistered injected languages fall back to global, not the host scope")

-- Language aliases remain usable without an installed parser and update immediately.
vim.bo[first].filetype = "imselect_alias"
vim.treesitter.language.register("imselect_missing", "imselect_alias")
imselect.set_inspector(function(_, context)
	assert(context and context.language == "imselect_missing" and context.root == nil)
	return false
end, { language = "imselect_missing" })
assert(not imselect.inspect(), "missing parsers still select a registered host-language inspector")
vim.treesitter.language.register("imselect_other_missing", "imselect_alias")
assert(imselect.inspect(), "changing the alias immediately selects global instead")
vim.treesitter.language.register("imselect_missing", "tex")
vim.bo[first].filetype = "tex"
assert(not imselect.inspect(), "explicit user mappings take precedence over the tex alias")
imselect.set_inspector(nil)
imselect.set_inspector(nil, { language = "imselect_missing" })
assert(imselect.inspect(), "without a parser or overrides, preserve mode-only switching")
assert(not pcall(imselect.set_inspector, function()
	return true
end, { filetype = "tex" }))
print("inspector: OK")
