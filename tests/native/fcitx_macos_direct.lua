-- Run on a macOS desktop with Fcitx selected and active. Changes the input source.
vim.opt.rtp:prepend(vim.fn.getcwd())
local util = require("imselect.util")
local contents = "/Library/Input Methods/Fcitx5.app/Contents/"
local remote = contents .. "bin/fcitx5-remote"
local get_im = contents .. "Resources/get_im"
local switch_im = contents .. "Resources/switch_im"
for _, command in ipairs({ remote, get_im, switch_im }) do
	assert(vim.fn.executable(command) == 1, "Missing Fcitx5 tool: " .. command)
end
-- Observer commands deliberately wait; production util.run is callback-only.
local function run(args)
	local result = vim.system(args, { timeout = 2000 }):wait()
	assert(result.code == 0, result.stderr)
	return vim.trim(result.stdout)
end
local driver
local function get_state()
	local finished, state, err = false, nil, nil
	driver.get_state(function(value, message)
		state, err, finished = value, message, true
	end)
	assert(
		vim.wait(3000, function()
			return finished
		end),
		"query timed out"
	)
	assert(not err, err)
	return state
end
local source = run({ get_im })
assert(source:match("^org%.fcitx%.inputmethod%.Fcitx5%."), "Select Fcitx5 in macOS before running this test")
assert(run({ remote }) == "2", "Activate Fcitx5 before running this test")
driver = util.with_restore(require("imselect.driver.fcitx_macos_direct").setup({}))
local ok, err = xpcall(function()
	assert(get_state(), "driver did not observe active Fcitx")
	driver.temp_ascii()
	driver.temp_ascii()
	assert(
		vim.wait(3000, function()
			return run({ remote }) == "1"
		end),
		"Fcitx was not deactivated"
	)
	driver.restore()
	assert(
		vim.wait(3000, function()
			return run({ remote }) == "2"
		end),
		"Fcitx was not restored"
	)
	-- Selecting another system source must override any active state in the server.
	run({ switch_im, "com.apple.keylayout.ABC" })
	assert(run({ get_im }) == "com.apple.keylayout.ABC", "could not select ABC")
	assert(not get_state(), "driver ignored the selected system input source")
	run({ switch_im, source })
	run({ remote, "-o" })
	assert(get_state(), "driver did not observe Fcitx after switching back")
end, debug.traceback)
local cleaned, cleanup_err = pcall(function()
	run({ switch_im, source })
	run({ remote, "-o" })
end)
assert(ok, err)
assert(cleaned, cleanup_err)
print("fcitx_macos_direct: native state restoration and system input source selection OK")
