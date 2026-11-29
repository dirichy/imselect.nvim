local util = require("imselect.util")
---@class Imselect.Fcitx: Imselect.Driver
local M = {}
M.ascii_state = false
local fcitx_remote
local candidates = {
	Darwin = { "fcitx5-remote", "/Library/Input Methods/Fcitx5.app/Contents/bin/fcitx5-remote", "fcitx-remote" },
	Linux = { "fcitx5-remote", "fcitx-remote", "/usr/bin/fcitx5-remote" },
}

function M.find_command()
	return util.find_executable(candidates[vim.uv.os_uname().sysname] or { "fcitx5-remote" })
end

M.setup = util.once(function()
	fcitx_remote = M.find_command()
	return M
end)
function M.set_state(state, done)
	util.run({ fcitx_remote, state and "-o" or "-c" }, function(_, err)
		done(err)
	end)
end

function M.get_state(done)
	util.run({ fcitx_remote }, function(output, err)
		if output == nil then
			return done(nil, err)
		end
		done(output == "2")
	end)
end
return M
