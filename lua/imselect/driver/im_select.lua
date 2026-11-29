local util = require("imselect.util")
local M = {}
local command

function M.find_command(opts)
	return util.find_executable({ opts.command or "im-select.exe" })
end

M.setup = util.once(function(opts)
	command = M.find_command(opts)
	M.ascii_state = tostring(opts.ascii or "1033")
	return M
end)

function M.get_state(done)
	util.run({ command }, function(current, err)
		if current == nil then
			return done(nil, err)
		end
		if not current:match("^%d+$") then
			return done(nil, "imselect: im-select returned an invalid layout ID: " .. current)
		end
		done(current)
	end)
end

function M.set_state(state, done)
	util.run({ command, state }, function(_, err)
		done(err)
	end)
end

return M
