local M = {}
-- Opt-in JSONL diagnostics; no file I/O during normal use.
local trace_path = vim.env.IMSELECT_TRACE
function M.trace(event, fields)
	if not trace_path then
		return
	end
	fields = fields or {}
	fields.event = event
	fields.time = os.date("!%Y-%m-%dT%H:%M:%SZ")
	fields.monotonic_ms = vim.uv.hrtime() / 1e6
	local file = io.open(trace_path, "a")
	if file then
		file:write(vim.json.encode(fields), "\n")
		file:close()
	end
end

function M.is_ssh()
	return vim.env.SSH_TTY or vim.env.SSH_CONNECTION or vim.env.SSH_CLIENT
end

---@param candidates string[] Command names or paths, in preference order.
---@return string
function M.find_executable(candidates)
	for _, path in ipairs(candidates) do
		if vim.fn.executable(path) == 1 then
			return path
		end
	end
	error("Can't find executable: " .. table.concat(candidates, ", "))
end

---@param args string[]
---@param callback fun(output:string?,err:string?) Called on the main loop, including spawn failures.
---@return vim.SystemObj?
function M.run(args, callback)
	local ok, process = pcall(vim.system, args, { timeout = 1000 }, function(result)
		local output, err
		if result.code ~= 0 or (result.signal or 0) ~= 0 then
			err = ("imselect: %s failed (exit %s, signal %s): %s"):format(
				args[1],
				result.code,
				result.signal or 0,
				vim.trim(result.stderr or "")
			)
		else
			output = vim.trim(result.stdout or "")
		end
		vim.schedule(function()
			callback(output, err)
		end)
	end)
	if ok then
		return process
	end
	vim.schedule(function()
		callback(nil, tostring(process))
	end)
end

--- only execute fn once
---@param fn function
---@return function
function M.once(fn)
	local called = false
	local result
	return function(...)
		if not called then
			result = fn(...)
			called = true
		end
		return result
	end
end

function M.with_restore(driver)
	if driver.temp_ascii and driver.restore then
		return driver
	end

	local saved_state, pending
	local busy = false
	local flush
	local function finish(err)
		M.trace("restore.finish", { error = err, pending = pending, saved_state = saved_state })
		busy = false
		if err then
			vim.notify(tostring(err), vim.log.levels.ERROR)
		end
		flush()
	end

	flush = function()
		if busy or not pending then
			return
		end
		local operation = pending
		M.trace("restore.start", { operation = operation, saved_state = saved_state })
		pending, busy = nil, true
		if operation == "restore" then
			if saved_state == nil then
				return finish()
			end
			driver.set_state(saved_state, function(err)
				if not err then
					saved_state = nil
				end
				finish(err)
			end)
			return
		end

		driver.get_state(function(state, err)
			M.trace("restore.query", { state = state, error = err, pending = pending, saved_state = saved_state })
			if err or state == nil then
				return finish(err or "imselect: driver returned no input state")
			end
			-- No ASCII write has happened yet, so an early restore needs no saved state.
			if pending == "restore" and saved_state == nil then
				return finish()
			end
			-- Reconcile manual changes even if a newer restore makes the ASCII write obsolete.
			if saved_state == nil or state ~= driver.ascii_state then
				saved_state = state
			end
			if pending == "restore" then
				return finish()
			end
			pending = nil
			if state == driver.ascii_state then
				return finish()
			end
			driver.set_state(driver.ascii_state, finish)
		end)
	end

	driver.temp_ascii = function()
		M.trace("restore.request", { operation = "temp_ascii", busy = busy, pending = pending })
		pending = "temp_ascii"
		flush()
	end
	driver.restore = function()
		M.trace("restore.request", { operation = "restore", busy = busy, pending = pending })
		pending = "restore"
		flush()
	end
	return driver
end

return M
