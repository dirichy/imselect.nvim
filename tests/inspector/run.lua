vim.opt.rtp:prepend(vim.fn.getcwd())
require("imselect").setup({ driver = false })
local support = dofile("tests/support/inspector.lua")
local mode, language, adapter = arg[1] or "regression", arg[2], arg[3]
assert(
	mode == "regression" or mode == "capability",
	"usage: run.lua [regression|capability] [language] [inspector.lua]"
)
local inspect = require("imselect.inspector").inspect
if adapter then
	inspect = dofile(adapter)
end
assert(type(inspect) == "function", "inspector.lua must return an inspector function")
local languages = {}
if language then
	languages[language] = true
else
	local directory = mode == "regression" and "builtin" or "capabilities"
	for _, path in ipairs(vim.fn.glob("tests/inspector/" .. directory .. "/*.lua", false, true)) do
		languages[vim.fn.fnamemodify(path, ":t:r")] = true
	end
end
local names = vim.tbl_keys(languages)
table.sort(names)
assert(#names > 0, "no inspector suites found")
local reports, failed, errors = {}, 0, 0
for _, name in ipairs(names) do
	local suite = support.load(name, mode == "regression")
	local report = support.run(suite, inspect, name .. " / " .. mode .. " / " .. (adapter or "builtin"))
	reports[#reports + 1] = report
	failed, errors = failed + report.failed, errors + report.errors
end
if vim.env.IMSELECT_INSPECTOR_REPORT then
	assert(vim.fn.writefile({ vim.json.encode(reports) }, vim.env.IMSELECT_INSPECTOR_REPORT) == 0)
end
assert(errors == 0, "inspector execution errors: " .. errors)
if mode == "regression" then
	assert(failed == 0, "inspector regressions: " .. failed)
end
