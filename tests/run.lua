vim.opt.rtp:prepend(vim.fn.getcwd())
local util = require("imselect.util")
local function command(script)
	return { vim.v.progpath, "--headless", "-u", "NONE", "-i", "NONE", "-c", script }
end
local function run(args)
	local finished = false
	local output, err
	util.run(args, function(value, message)
		assert(not vim.in_fast_event(), "completion must allow Neovim API calls")
		assert(not finished, "completion must run once")
		output, err, finished = value, message, true
	end)
	assert(not finished, "commands must complete asynchronously")
	assert(vim.wait(3000, function()
		return finished
	end))
	return output, err
end

local output, err = run(command([[lua io.stdout:write(" \tvalue\r\n "); vim.cmd("qa!")]]))
assert(output == "value" and err == nil)
output, err = run(command("qa!"))
assert(output == "" and err == nil, "empty stdout is valid for setter commands")
output, err = run(command([[lua io.stderr:write(" broken \n"); vim.cmd("cquit 7")]]))
assert(output == nil and type(err) == "string")
assert(err:find("exit 7", 1, true) and err:find("broken", 1, true), err)
output, err = run(command([[lua vim.uv.sleep(2000); vim.cmd("qa!")]]))
assert(output == nil and err and err:find("exit 124", 1, true), err)
output, err = run({ "/imselect-missing-command" })
assert(output == nil and type(err) == "string", "spawn failure must complete through the callback")

-- The editor's event loop must run while an external command is outstanding.
local ticked, finished = false, false
util.run(command([[lua vim.uv.sleep(150); vim.cmd("qa!")]]), function(_, message)
	assert(not message, message)
	assert(ticked, "external command blocked the event loop")
	finished = true
end)
vim.schedule(function()
	ticked = true
end)
assert(vim.wait(3000, function()
	return finished
end))
print("run: OK")
