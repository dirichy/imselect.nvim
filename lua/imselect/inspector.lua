local M = {}

---@alias Imselect.Inspector fun(buffer:integer, context?:Imselect.SyntaxContext):boolean
---@class Imselect.Scope
---@field buffer? boolean|integer True/0 selects the current buffer; mutually exclusive with language.
---@field language? string|string[] Exact languages; nil selects global scope.

---@type Imselect.Inspector?
local global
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
		global = fn
	end
end

---@class Imselect.Inspectors
---@field global? Imselect.Inspector
---@field language? table<string, Imselect.Inspector|Imselect.LatexOptions>

--- Register setup overrides in the same registry used by set_inspector().
---@param opts? Imselect.Inspectors
---@param legacy? Imselect.Inspector
function M.setup(opts, legacy)
	assert(opts == nil or type(opts) == "table", "inspectors must be a table")
	opts = opts or {}
	assert(legacy == nil or type(legacy) == "function", "inspector must be a function")
	assert(opts.global == nil or type(opts.global) == "function", "inspectors.global must be a function")
	assert(opts.language == nil or type(opts.language) == "table", "inspectors.language must be a table")
	-- Validate the entire configuration before replacing any existing registrations.
	local resolved = {}
	for name, value in pairs(opts.language or {}) do
		assert(type(name) == "string" and name ~= "", "language must be a nonempty string")
		if type(value) == "table" then
			assert(name == "latex", "no configurable built-in inspector for language: " .. name)
		else
			assert(type(value) == "function", "language inspector must be a function or built-in options table")
			resolved[name] = value
		end
	end
	local latex = opts.language and opts.language.latex
	if type(latex) == "table" then
		require("imselect.inspector.builtin.latex").setup(latex)
		resolved.latex = require("imselect.syntax").in_text
	end
	if legacy ~= nil then
		vim.notify_once(
			"imselect: setup({ inspector = fn }) is deprecated; use setup({ inspectors = { global = fn } }).",
			vim.log.levels.WARN
		)
	end
	if opts.global or legacy then
		M.set(opts.global or legacy)
	end
	for name, fn in pairs(resolved) do
		M.set(fn, { language = name })
	end
end

---@param buffer integer
---@return boolean
function M.inspect(buffer)
	---@type Imselect.Inspector?
	local fn = buffers[buffer]
	if fn then
		return fn(buffer)
	end
	local syntax = require("imselect.syntax")
	local context = syntax.context(buffer)
	fn = context.language and languages[context.language] or nil
	fn = fn or global
	if fn then
		return fn(buffer, context)
	end
	return syntax.in_text(buffer, context)
end

vim.api.nvim_create_autocmd("BufWipeout", {
	group = vim.api.nvim_create_augroup("ImselectInspectors", { clear = true }),
	callback = function(event)
		buffers[event.buf] = nil
	end,
})

return M
