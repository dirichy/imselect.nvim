local util = require("imselect.util")
local M = {}
M.ascii_state = "com.apple.keylayout.ABC"
local cmd
function M.find_command()
	return util.find_executable({ "macism", "/opt/homebrew/bin/macism" })
end

M.setup = util.once(function(opts)
	cmd = M.find_command()
	M.ascii_state = opts.ascii or M.ascii_state
	return M
end)

function M.set_state(state, done)
	util.run({ cmd, state }, function(_, err)
		done(err)
	end)
end

function M.get_state(done)
	util.run({ cmd }, function(state, err)
		if state == "" then
			return done(nil, "imselect: macism could not query the input source")
		end
		done(state, err)
	end)
end
return M
