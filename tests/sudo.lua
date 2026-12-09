vim.opt.rtp:prepend(vim.fn.getcwd())
local util = require("imselect.util")
local uid
vim.uv.getuid = function()
	return uid
end
rawset(util, "find_executable", function(candidates)
	return candidates[1]
end)
local commands = {}
rawset(util, "run", function(args, done)
	commands[#commands + 1] = args
	done("2")
end)

for _, case in ipairs({
	{ uid = 1000, sudo_uid = "1000" }, -- Preserved variables alone must not switch users.
	{ uid = 0 }, -- A root desktop has no original sudo user.
	{ uid = 0, sudo_uid = "0" },
	{ uid = 0, sudo_uid = "invalid" },
	{ uid = 0, sudo_uid = "1000", as_user = true },
	{ uid = 0, sudo_uid = "1000", as_user = true, driver = "fcitx_dbus" },
}) do
	uid, vim.env.SUDO_UID = case.uid, case.sudo_uid
	commands = {}
	package.loaded["imselect.driver.fcitx"] = nil
	package.loaded["imselect.driver.fcitx_dbus"] = nil
	local driver = require("imselect.driver." .. (case.driver or "fcitx")).setup()
	local state, completed
	driver.get_state(function(value, err)
		assert(not err)
		state = value
	end)
	assert(state == true)
	driver.set_state(false, function(err)
		assert(not err)
		completed = true
	end)
	assert(completed)
	driver.set_state(true, function(err)
		assert(not err)
	end)
	assert(#commands == 3)
	for _, command in ipairs(commands) do
		if case.as_user then
			assert(command[1] == "sudo" and command[2] == "-n", "sudo must never prompt inside Neovim")
			assert(command[3] == "-u" and command[4] == "#1000", "every IME operation must use the original UID")
			assert(command[5] == "--preserve-env=DBUS_SESSION_BUS_ADDRESS,XDG_RUNTIME_DIR")
			assert(command[6] == "--" and command[7] == "fcitx5-remote")
		else
			assert(command[1] == "fcitx5-remote", "ordinary sessions must run directly")
		end
	end
	assert(commands[2][#commands[2]] == "-c" and commands[3][#commands[3]] == "-o")
	assert(commands[1][#commands[1]] == "fcitx5-remote", "writes must not mutate the query command")
end
print("sudo drivers: OK")
