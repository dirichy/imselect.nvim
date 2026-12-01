vim.opt.rtp:prepend(vim.fn.getcwd())
local first = vim.api.nvim_get_current_buf()
vim.bo[first].filetype = "text"
local notifications = {}
local notify = vim.notify
rawset(vim, "notify", function(message, level)
	notifications[#notifications + 1] = { message = message, level = level }
end)
local ok, err = pcall(function()
	local function fresh()
		package.loaded["imselect"] = nil
		package.loaded["imselect.inspector"] = nil
		return require("imselect")
	end
	-- A language replacement must not load the unused built-in.
	package.loaded["imselect.inspector.builtin.latex"] = nil
	local replacement = fresh()
	replacement.setup({
		driver = false,
		inspectors = { language = {
			latex = function()
				return true
			end,
		} },
	})
	assert(
		not package.loaded["imselect.inspector.builtin.latex"],
		"a language replacement leaves the built-in unloaded"
	)
	vim.bo[first].filetype = "tex"
	vim.opt.virtualedit = "onemore"
	vim.api.nvim_buf_set_lines(first, 0, -1, false, { [[\input{}]] })
	vim.api.nvim_win_set_cursor(0, { 1, 7 })
	assert(require("imselect.inspector.util").context(first).root, "require a real LaTeX parser")
	assert(replacement.inspect(), "the custom language inspector handles LaTeX")
	replacement.set_inspector(nil, { language = "latex" })
	assert(not replacement.inspect(), "removing the language entry selects global")
	assert(not package.loaded["imselect.inspector.builtin.latex"], "global does not load a language inspector")

	-- Default language registrations take precedence over a custom global inspector.
	local defaults = fresh()
	defaults.setup({ driver = false, inspectors = {
		global = function()
			return true
		end,
	} })
	assert(not defaults.inspect(), "default LaTeX rules take precedence over custom global")
	defaults.set_inspector(nil, { language = "latex" })
	assert(defaults.inspect(), "removing default language rules selects custom global")
	defaults.set_inspector(nil)
	assert(not defaults.inspect(), "removing global restores generic syntax detection")
	vim.bo[first].filetype = "text"
	local imselect = fresh()
	imselect.set_inspector(function()
		return false
	end)
	assert(not pcall(imselect.setup, {
		driver = false,
		inspectors = {
			global = function()
				return true
			end,
			language = { text = false },
		},
	}))
	assert(not imselect.inspect(), "invalid setup must not partially replace existing registrations")
	assert(not pcall(imselect.setup, {
		driver = false,
		inspectors = {
			global = function()
				return true
			end,
			language = { unknown = {} },
		},
	}))
	assert(not imselect.inspect(), "a missing built-in must not replace existing registrations")
	assert(
		not pcall(imselect.set_inspector, {}, { language = "latex" }),
		"runtime registration only accepts functions or nil"
	)
	imselect.setup({
		driver = false,
		inspectors = {
			global = function()
				return false
			end,
			language = {
				text = function()
					return true
				end,
			},
		},
	})
	assert(imselect.inspect(), "setup registers language inspectors even without a driver")
	imselect.set_inspector(nil, { language = "text" })
	assert(not imselect.inspect(), "runtime removal updates the same registry populated by setup")
	imselect = fresh()
	imselect.setup({
		driver = false,
		inspector = function()
			return true
		end,
	})
	assert(imselect.inspect(), "legacy global setup remains usable")
	imselect.setup({
		driver = false,
		inspector = function()
			return false
		end,
	})
	assert(#notifications == 1 and notifications[1].level == vim.log.levels.WARN)
	assert(notifications[1].message:find("inspectors", 1, true), "warning explains the replacement API")
	imselect = fresh()
	imselect.setup({
		driver = false,
		inspector = function()
			return true
		end,
		inspectors = {
			global = function()
				return false
			end,
		},
	})
	assert(not imselect.inspect(), "new global configuration takes precedence over the deprecated option")
	assert(#notifications == 1, "deprecation warns once per session")
end)
rawset(vim, "notify", notify)
assert(ok, err)
print("inspector setup: OK")
