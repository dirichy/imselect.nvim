vim.opt.rtp:prepend(vim.fn.getcwd())
local jobstart = vim.fn.jobstart
local notify = vim.notify
local ready, replies, exited, messages
local hang = false

-- Substitute only the process command. Pipes, job callbacks, timers and cancellation
-- are real Neovim behavior; this does not claim to exercise Windows input APIs.
rawset(vim.fn, "jobstart", function(_, opts)
	local stdout, exit = opts.on_stdout, opts.on_exit
	opts.env = { IMSELECT_TEST_WORKER_HANG = hang and "1" or "0" }
	opts.on_stdout = function(job, lines, event)
		stdout(job, lines, event)
		for _, line in ipairs(lines) do
			if line == "READY" then
				ready = true
			elseif line == "OK" then
				replies = replies + 1
			end
		end
	end
	opts.on_exit = function(job, code, event)
		exited = true
		exit(job, code, event)
	end
	return jobstart(
		{ vim.v.progpath, "--headless", "-u", "NONE", "-i", "NONE", "-l", "tests/support/wsl_winime_worker.lua" },
		opts
	)
end)
local function record_message(message, level, opts)
	if message:find("imselect: wsl_winime:", 1, true) then
		messages[#messages + 1] = message
	else
		notify(message, level, opts)
	end
end
vim.notify = record_message

local function setup()
	ready, replies, exited, messages = false, 0, false, {}
	package.loaded["imselect.driver.wsl_winime"] = nil
	local driver = require("imselect.driver.wsl_winime").setup({ command = vim.v.progpath })
	assert(vim.wait(3000, function()
		return ready or exited
	end))
	assert(ready and not exited, "test peer did not start")
	return driver
end
local function stop()
	vim.api.nvim_exec_autocmds("VimLeavePre", {})
	assert(vim.wait(3000, function()
		return exited
	end))
	vim.api.nvim_clear_autocmds({ event = "VimLeavePre" })
end

local driver = setup()
driver.temp_ascii()
driver.restore()
-- :wait() services fast events only: the peer's OK and the old deadline both queue
-- up while normal callbacks are paused. OK starts restore before the old timeout runs.
vim.system({
	vim.v.progpath,
	"--headless",
	"-u",
	"NONE",
	"-i",
	"NONE",
	"-c",
	[[lua vim.uv.sleep(1300); vim.cmd("qa!")]],
}):wait()
assert(vim.wait(3000, function()
	return replies == 2 or exited
end))
assert(not exited, "an expired deadline killed the next request: " .. table.concat(messages, "; "))
assert(replies == 2 and #messages == 0, "both requests must complete without timeout: " .. table.concat(messages, "; "))
stop()

hang = true
driver = setup()
driver.temp_ascii()
assert(vim.wait(3000, function()
	return exited and #messages > 0
end))
assert(replies == 0 and messages[1]:find("request timed out", 1, true), "a silent peer must still time out")
stop()
rawset(vim.fn, "jobstart", jobstart)
vim.notify = notify
print("wsl_winime timeout: OK")
