local support = dofile("tests/support/vimtex.lua")
local cases_path = "tests/inspector/vimtex_cases/"
local regression_cases = dofile(cases_path .. "regression.lua")
local profiles = dofile(cases_path .. "profiles.lua")

local filetype = { filetype = "tex" }
local syntax_only = vim.env.IMSELECT_VIMTEX_SYNTAX_ONLY == "1"

local function with_fixture(profile, test)
	local fixture, document = support.write_fixture(profile)
	local ok, err = pcall(function()
		support.open_fixture(fixture)
		test(vim.api.nvim_get_current_buf(), document)
	end)
	vim.cmd("bwipeout!")
	vim.fn.delete(fixture)
	assert(ok, err)
end

local function visit_sample(buffer, document, text, visit, opts)
	opts = opts or {}
	local lines, points = support.parse_sample(text)
	local row = support.place_sample(buffer, document, lines, opts.preamble_line)
	-- Replacing the document between cases can leave cached syntax state.
	if opts.sync or #lines > 1 then
		vim.cmd("syntax sync fromstart")
	end
	for i, point in ipairs(points) do
		local line = lines[point.row]
		point.row = row + point.row - 1
		vim.api.nvim_win_set_cursor(0, { point.row, point.col })
		visit(point, line, i)
	end
	return #points
end

local function check_regressions()
	local notify = vim.notify
	local ok, err = pcall(with_fixture, nil, function(buffer, document)
		local imselect = require("imselect")
		local inspect = require("imselect.inspector.vimtex")
		assert(type(inspect) == "function")
		local notifications = {}
		vim.notify = function(message, level)
			notifications[#notifications + 1] = { message = message, level = level }
		end

		local function check(text, expected, preamble_line)
			local count = visit_sample(buffer, document, text, function()
				local actual = imselect.inspect()
				assert(actual == expected, ("%s (expected %s, got %s)"):format(text, tostring(expected), tostring(actual)))
			end, { preamble_line = preamble_line })
			assert(count == 1, text)
		end

		check([[\href{▏}{}]], true)
		imselect.set_inspector(inspect, filetype)
		for _, case in ipairs(regression_cases) do
			check(unpack(case))
		end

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
		imselect.set_inspector(nil, filetype)
		check([[\href{▏}{}]], true)
	end)
	vim.notify = notify
	assert(ok, err)
end

local function stack(row, byte)
	return byte and vim.tbl_map(function(id)
		return vim.fn.synIDattr(id, "name")
	end, vim.fn.synstack(row, byte)) or {}
end

local function contains(groups, wanted)
	for _, name in ipairs(groups) do
		if name == wanted or (wanted:sub(1, 1) == "~" and vim.startswith(name, wanted:sub(2))) then
			return true
		end
	end
	return false
end

local function check_syntax(point, line, group)
	local col = point.col
	local left = stack(point.row, col > 0 and col + vim.str_utf_start(line, col))
	local right = stack(point.row, col < #line and col + 1)
	local absent = group:sub(1, 1) == "!"
	local pattern = absent and group:sub(2) or group
	local found = contains(left, pattern) or contains(right, pattern)
	if found == absent then
		return ("syntax %s (left: %s; right: %s)"):format(group, table.concat(left, ","), table.concat(right, ","))
	end
end

local function check_parameters()
	local imselect = require("imselect")
	local builtin_in_text = require("imselect.syntax").in_text
	local conceal = vim.g.vimtex_syntax_conceal
	conceal.sections = 1
	local package_options = vim.g.vimtex_syntax_packages
	local markers = { ["▏"] = false, ["¦"] = true }
	local failures = {}
	local count, fallbacks = 0, 0

	vim.g.vimtex_syntax_custom_cmds = {
		{ name = "imselectmathfixture", mathmode = true },
	}
	for _, profile in ipairs(profiles) do
		vim.g.vimtex_syntax_conceal = profile.plain and vim.tbl_map(function()
			return 0
		end, conceal) or conceal
		local options = vim.deepcopy(package_options)
		if profile.plain then
			options.hyperref.conceal = 0
		end
		vim.g.vimtex_syntax_packages = options

		with_fixture(profile, function(buffer, document)
			imselect.set_inspector(require("imselect.inspector.vimtex"), filetype)
			for _, case in ipairs(profile.cases) do
				local text, groups = unpack(case)
				local wanted = vim.split(groups, " ", { trimempty = true })
				local positions = visit_sample(buffer, document, text, function(point, line, i)
					local group = assert(wanted[i], text)
					local label = ("%s:%d:%d"):format(line, point.row, point.col + 1)
					local syntax_error = check_syntax(point, line, group)
					if syntax_error then
						failures[#failures + 1] = label .. ": " .. syntax_error
					end
					local fallback = point.marker == "◇"
					if fallback then
						fallbacks = fallbacks + 1
					end
					-- Keep checking the fallback contract while new policies are implemented.
					if fallback or not syntax_only then
						local expected = markers[point.marker]
						if fallback then
							expected = builtin_in_text(buffer)
						end
						if imselect.inspect() ~= expected then
							local policy = expected and "prose" or "ASCII"
							if fallback then
								policy = "built-in fallback (" .. policy .. ")"
							end
							failures[#failures + 1] = ("%s: expected %s (%s)"):format(label, policy, group)
						end
					end
				end, { sync = true })
				assert(positions == #wanted and positions > 0, text)
				count = count + positions
			end
		end)
	end
	imselect.set_inspector(nil, filetype)
	print(("VimTeX parameter positions: %d (%d fallback positions)"):format(count, fallbacks))
	assert(#failures == 0, table.concat(failures, "\n"))
end

check_regressions()
check_parameters()
print("VimTeX inspector positions: OK")
