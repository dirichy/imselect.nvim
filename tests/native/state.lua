-- Run inside a real terminal. The observer uses OS tools, never driver.get_state().
vim.defer_fn(function()
	local name = assert(vim.env.IMSELECT_TEST_DRIVER, "IMSELECT_TEST_DRIVER is required")
	local observer = vim.json.decode((assert(vim.env.IMSELECT_TEST_OBSERVER, "observer command is required")))
	local started = vim.uv.hrtime()
	local observations = {}
	local stage = "prepare"
	local last_observation
	local function observe(action)
		local args = vim.list_extend(vim.deepcopy(observer), { action or "get" })
		local before = vim.uv.hrtime()
		local result = vim.system(args, { text = true, stdin = "", timeout = 15000 }):wait()
		table.insert(observations, {
			elapsed_ms = (before - started) / 1e6,
			duration_ms = (vim.uv.hrtime() - before) / 1e6,
			stage = stage,
			action = action or "get",
			result = result,
		})
		assert(result.code == 0 and result.signal == 0, "observer failed: " .. vim.inspect(result))
		last_observation = result
		return vim.trim(result.stdout)
	end
	local driver, original
	local function wait_state(expected)
		assert(
			vim.wait(15000, function()
				return observe() == expected
			end, 200),
			stage
				.. ": expected input state "
				.. expected
				.. ", observed "
				.. vim.trim(last_observation.stdout)
				.. "\n"
				.. last_observation.stderr
		)
	end
	local ok, err = pcall(function()
		vim.opt.rtp:prepend(vim.fn.getcwd())
		original = observe("prepare")
		driver = require("imselect.util").with_restore(require("imselect.driver." .. name).setup({
			command = vim.env.IMSELECT_TEST_COMMAND,
		}))
		local ascii = name == "wsl_winime" and "0:0" or tostring(driver.ascii_state)
		assert(original ~= "" and original ~= ascii, "fixture did not select a non-ASCII input method: " .. original)
		stage = "temp_ascii"
		driver.temp_ascii()
		wait_state(ascii)
		stage = "repeated temp_ascii"
		driver.temp_ascii()
		wait_state(ascii)
		stage = "restore"
		driver.restore()
		wait_state(original)
	end)
	-- Best-effort cleanup even when an assertion fails; preserve the original failure.
	if driver and original then
		stage = "cleanup"
		pcall(function()
			driver.restore()
			wait_state(original)
		end)
	end
	vim.fn.writefile({
		vim.json.encode({
			driver = name,
			passed = ok,
			error = ok and vim.NIL or tostring(err),
			observations = observations,
			messages = vim.api.nvim_exec2("messages", { output = true }).output,
		}),
	}, assert(vim.env.IMSELECT_TEST_REPORT))
	if not ok then
		io.stderr:write(tostring(err) .. "\n")
	end
	vim.cmd(ok and "qa!" or "cquit 1")
end, 1000)
