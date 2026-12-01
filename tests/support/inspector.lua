local M = {}

---@class Imselect.InspectorCase
---@field id string Stable language.input-group.scenario ID, independent of name or position.
---@field name string
---@field category string
---@field text string Source containing exactly one ▏ insertion marker.
---@field expected boolean
---@field filetype? string Override the suite's host filetype for an injection case.
---@field parser? string Override the suite's required host parser.
---@field language? string Require this actual injected language before judging the inspector.

---@class Imselect.InspectorSuite
---@field filetype string
---@field parser string
---@field cases Imselect.InspectorCase[]

local input_groups = { normal = true, unclosed = true, unusual = true }

local function group_of(id)
	local group = id:match("^[^.]+%.([^.]+)%.")
	assert(input_groups[group], "scenario ID must contain normal, unclosed or unusual: " .. id)
	return group
end

---@param suite Imselect.InspectorSuite
---@return table<string, Imselect.InspectorCase>
local function index(suite)
	assert(type(suite.cases) == "table" and vim.islist(suite.cases), "scenario cases must be a list")
	local cases = {}
	for _, case in ipairs(suite.cases) do
		assert(type(case.id) == "string" and case.id ~= "", "require a nonempty scenario ID")
		group_of(case.id)
		assert(not cases[case.id], "duplicate scenario ID: " .. case.id)
		cases[case.id] = case
	end
	return cases
end

--- Load the complete corpus and validate the built-in contract's references.
---@param language string
---@param promised_only boolean
---@return Imselect.InspectorSuite
function M.load(language, promised_only)
	local suite = dofile("tests/inspector/capabilities/" .. language .. ".lua")
	local cases = index(suite)
	for id in pairs(cases) do
		assert(id:sub(1, #language + 1) == language .. ".", "scenario ID must start with " .. language .. ".: " .. id)
	end
	local selected, seen = {}, {}
	local path = "tests/inspector/builtin/" .. language .. ".lua"
	local promised = {}
	if vim.fn.filereadable(path) == 1 then
		promised = dofile(path)
	end
	assert(type(promised) == "table" and vim.islist(promised), "promised scenario IDs must be a list")
	for _, id in ipairs(promised) do
		assert(type(id) == "string", "promised scenario ID must be a string")
		assert(not seen[id], "duplicate promised scenario ID: " .. id)
		assert(cases[id], "unknown promised scenario ID: " .. id)
		seen[id] = true
		selected[#selected + 1] = cases[id]
	end
	if promised_only then
		suite.cases = selected
	end
	return suite
end

--- Run the same scenarios against any inspector; the caller decides whether mismatches are fatal.
---@param suite Imselect.InspectorSuite
---@param inspect Imselect.Inspector
---@param label string
---@return table report
function M.run(suite, inspect, label)
	assert(type(inspect) == "function", "provide an inspector function")
	assert(#suite.cases > 0, "provide at least one inspector scenario")
	index(suite)
	local util = require("imselect.inspector.util")
	local original = vim.api.nvim_get_current_buf()
	local virtualedit = vim.o.virtualedit
	vim.opt.virtualedit = "onemore"
	local report =
		{ label = label, total = 0, passed = 0, failed = 0, errors = 0, groups = {}, categories = {}, failures = {} }
	for _, case in ipairs(suite.cases) do
		assert(type(case.expected) == "boolean", "expected must be boolean: " .. case.name)
		local _, markers = case.text:gsub("▏", "")
		assert(markers == 1, "require exactly one insertion marker: " .. case.name)
		local lines = vim.split(case.text, "\n", { plain = true })
		local cursor
		for row, line in ipairs(lines) do
			local col = line:find("▏", 1, true)
			if col then
				cursor = { row, col - 1 }
				lines[row] = line:gsub("▏", "")
			end
		end
		local buffer = vim.api.nvim_create_buf(true, false)
		vim.api.nvim_set_current_buf(buffer)
		vim.bo[buffer].filetype = case.filetype or suite.filetype
		vim.api.nvim_buf_set_lines(buffer, 0, -1, false, lines)
		vim.api.nvim_win_set_cursor(0, assert(cursor))
		-- Missing prerequisites are harness errors, never successful fallback-to-text cases.
		assert(vim.treesitter.get_parser(buffer, case.parser or suite.parser))
		local context = util.context(buffer)
		assert(context.root, "no parsed tree: " .. case.name)
		assert(not case.language or context.language == case.language, "wrong injected language: " .. case.name)
		local ok, actual = pcall(inspect, buffer, context)
		vim.api.nvim_set_current_buf(original)
		vim.api.nvim_buf_delete(buffer, { force = true })
		local category = report.categories[case.category] or { total = 0, passed = 0 }
		report.categories[case.category] = category
		category.total = category.total + 1
		local name = group_of(case.id)
		local group = report.groups[name] or { total = 0, passed = 0 }
		report.groups[name] = group
		group.total = group.total + 1
		report.total = report.total + 1
		if ok and type(actual) == "boolean" and actual == case.expected then
			category.passed = category.passed + 1
			group.passed = group.passed + 1
			report.passed = report.passed + 1
		else
			local failure =
				{ id = case.id, name = case.name, category = case.category, text = case.text, expected = case.expected }
			if not ok or type(actual) ~= "boolean" then
				failure.error = ok and "inspector must return boolean, got " .. type(actual) or tostring(actual)
				report.errors = report.errors + 1
			else
				failure.actual = actual
			end
			report.failures[#report.failures + 1] = failure
		end
	end
	vim.o.virtualedit = virtualedit
	report.failed = report.total - report.passed
	print(
		("%s: %d/%d (%.1f%%), %d errors"):format(
			label,
			report.passed,
			report.total,
			100 * report.passed / report.total,
			report.errors
		)
	)
	for _, name in ipairs({ "normal", "unclosed", "unusual" }) do
		local group = report.groups[name]
		if group then
			print(
				("  input/%s: %d/%d (%.1f%%)"):format(name, group.passed, group.total, 100 * group.passed / group.total)
			)
		end
	end
	local categories = vim.tbl_keys(report.categories)
	table.sort(categories)
	for _, name in ipairs(categories) do
		local category = report.categories[name]
		print(("  %s: %d/%d"):format(name, category.passed, category.total))
	end
	for _, failure in ipairs(report.failures) do
		print(
			("  %s [%s] %s: expected %s, got %s\n    %s"):format(
				failure.error and "ERROR" or "FAIL",
				failure.id,
				failure.name,
				tostring(failure.expected),
				failure.error or tostring(failure.actual),
				failure.text:gsub("\n", "\\n")
			)
		)
	end
	return report
end

return M
