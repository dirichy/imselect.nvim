-- Run inside a real terminal. The observer uses OS tools, never driver.get_state().
vim.defer_fn(function()
	vim.opt.rtp:prepend(vim.fn.getcwd())
	local util = require("imselect.util")
	local trace = dofile("tests/native/trace.lua")
	local name = assert(vim.env.IMSELECT_TEST_DRIVER, "IMSELECT_TEST_DRIVER is required")
	local observer = vim.json.decode((assert(vim.env.IMSELECT_TEST_OBSERVER, "observer command is required")))
	local started = vim.uv.hrtime()
	local observations = {}
	local stage = "prepare"
	local last_observation
	local function observe(action)
		local args = vim.list_extend(vim.deepcopy(observer), { action or "get" })
		local before = vim.uv.hrtime()
		trace.write("test.observe.start", { stage = stage, action = action or "get" })
		local completed
		vim.system(args, { text = true, stdin = "", timeout = 15000 }, function(result)
			completed = result
		end)
		-- Normal callbacks must keep running while the independent observer works.
		assert(
			vim.wait(16000, function()
				return completed ~= nil
			end, 10),
			"observer did not exit"
		)
		local result = assert(completed)
		table.insert(observations, {
			elapsed_ms = (before - started) / 1e6,
			duration_ms = (vim.uv.hrtime() - before) / 1e6,
			stage = stage,
			action = action or "get",
			result = result,
		})
		trace.write("test.observe.finish", { stage = stage, result = result })
		assert(result.code == 0 and result.signal == 0, "observer failed: " .. vim.inspect(result))
		last_observation = result
		return vim.trim(result.stdout)
	end
	local driver, original
	local in_flight = 0
	local function wait_state(expected)
		assert(
			vim.wait(15000, function()
				return observe() == expected and in_flight == 0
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
		original = observe("prepare")
		if name == "wsl_winime" then
			trace.watch_worker()
		end
		driver = require("imselect.driver." .. name).setup({
			command = vim.env.IMSELECT_TEST_COMMAND,
		})
		-- Track low-level completion without adding a production queue-inspection API.
		local query = driver.get_state
		for _, method in ipairs({ "get_state", "set_state" }) do
			local operation = driver[method]
			if operation then
				driver[method] = function(...)
					local args = { ... }
					local done = args[#args]
					in_flight = in_flight + 1
					local fields = { stage = stage, method = method, in_flight = in_flight }
					if method == "set_state" then
						fields.state = args[1]
					end
					trace.write("test.driver.start", fields)
					args[#args] = function(...)
						in_flight = in_flight - 1
						trace.write(
							"test.driver.finish",
							{ stage = stage, method = method, in_flight = in_flight, result = { ... } }
						)
						if name == "winime" and method == "set_state" and select(1, ...) == nil then
							query(function(actual, err)
								trace.write("winime.readback", { expected = args[1], actual = actual, error = err })
							end)
						end
						done(...)
					end
					operation(unpack(args))
				end
			end
		end
		driver = util.with_restore(driver)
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
			pid = vim.fn.getpid(),
			version = vim.version(),
			in_flight = in_flight,
			stage = stage,
			trace = vim.env.IMSELECT_TRACE,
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
