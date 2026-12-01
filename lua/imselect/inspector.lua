local M = {}

---@alias Imselect.Inspector fun(buffer:integer, context?:Imselect.SyntaxContext):boolean
---@class Imselect.Scope
---@field buffer? boolean|integer True/0 selects the current buffer; mutually exclusive with language.
---@field language? string|string[] Exact languages; nil selects global scope.

local default_global = require("imselect.inspector.builtin.global").in_text
---@type Imselect.Inspector
local global = default_global
---@type table<string, Imselect.Inspector>
local languages = {}
---@type table<integer, Imselect.Inspector>
local buffers = {}

---Set an Insert-mode inspector; nil removes the override at the given scope.
---@param fn? Imselect.Inspector
---@param opts? Imselect.Scope
function M.set(fn, opts)
	assert(fn == nil or type(fn) == "function", "inspector must be a function or nil")
	assert(opts == nil or type(opts) == "table", "scope must be a table")
	assert(not opts or rawget(opts, "filetype") == nil, "filetype scope was replaced by language")
	local buffer, language = opts and opts.buffer, opts and opts.language
	assert(
		buffer == nil or type(buffer) == "boolean" or type(buffer) == "number" and buffer % 1 == 0,
		"buffer must be boolean or integer"
	)
	assert(not (buffer and language), "choose either buffer or language scope")
	if buffer then
		local bufnr = type(buffer) == "number" and buffer ~= 0 and buffer or vim.api.nvim_get_current_buf()
		assert(vim.api.nvim_buf_is_valid(bufnr), "invalid buffer: " .. tostring(bufnr))
		buffers[bufnr] = fn
	elseif language ~= nil then
		assert(
			type(language) == "string" or type(language) == "table" and vim.islist(language),
			"language must be a string or list"
		)
		---@type string[]
		local names
		if type(language) == "string" then
			names = { language }
		else
			names = language
		end
		assert(#names > 0, "language list must not be empty")
		for _, name in ipairs(names) do
			assert(type(name) == "string" and name ~= "", "language must be a nonempty string")
		end
		for _, name in ipairs(names) do
			languages[name] = fn
		end
	else
		global = fn or default_global
	end
end

---@class Imselect.Inspectors
---@field global? Imselect.Inspector
---@field language? table<string, Imselect.Inspector|Imselect.LatexOptions>

--- Register setup overrides in the same registry used by set_inspector().
---@param opts Imselect.Inspectors
function M.setup(opts)
	local configured = vim.tbl_extend("force", { latex = {} }, languages, vim.deepcopy(opts.language or {}))
	-- Reject invalid registry entries before replacing existing registrations.
	for name, value in pairs(configured) do
		assert(type(name) == "string" and name ~= "", "language must be a nonempty string")
		assert(
			type(value) == "table" or type(value) == "function",
			"language inspector must be a function or built-in options table"
		)
	end
	for name, value in pairs(configured) do
		if type(value) == "table" then
			configured[name] = require("imselect.inspector.builtin." .. name).setup(value)
		end
	end
	if opts.global then
		M.set(opts.global)
	end
	languages = configured
end

---@param buffer integer
---@param context? Imselect.SyntaxContext
---@return boolean
function M.inspect(buffer, context)
	---@type Imselect.Inspector?
	local fn = buffers[buffer]
	if fn then
		return fn(buffer)
	end
	local util = require("imselect.inspector.util")
	context = context or util.context(buffer)
	fn = context.language and languages[context.language] or nil
	fn = fn or global
	return fn(buffer, context)
end

vim.api.nvim_create_autocmd("BufWipeout", {
	group = vim.api.nvim_create_augroup("ImselectInspectors", { clear = true }),
	callback = function(event)
		buffers[event.buf] = nil
	end,
})

return M
