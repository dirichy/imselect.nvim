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
	for _, language in ipairs({ { latex = { filename_ascii = "text" } }, { unknown = {} } }) do
		assert(not pcall(imselect.setup, {
			driver = false,
			inspectors = {
				global = function()
					return true
				end,
				language = language,
			},
		}))
		assert(not imselect.inspect(), "invalid built-in options must not partially replace registrations")
	end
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
