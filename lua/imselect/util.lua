local M = {}
function M.is_ssh()
	return vim.env.SSH_TTY or vim.env.SSH_CONNECTION or vim.env.SSH_CLIENT
end

---@return string? Original non-root UID when Neovim was started through sudo.
function M.sudo_uid()
	local uid = vim.env.SUDO_UID
	if uid and uid:match("^%d+$") and tonumber(uid) ~= 0 and vim.uv.getuid() == 0 then
		return uid
	end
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
	local busy, stopped = false, false
	local flush
	local function finish(err)
		busy = false
		if err then
			stopped, pending = true, nil
			vim.notify("imselect: driver disabled for this session: " .. tostring(err), vim.log.levels.ERROR)
			return
		end
		flush()
	end

	flush = function()
		if busy or not pending then
			return
		end
		local operation = pending
		pending, busy = nil, true
		if operation == "restore" and saved_state == nil then
			return finish()
		end

		driver.get_state(function(state, err)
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
			if operation == "restore" then
				if state == saved_state then
					saved_state = nil
					return finish()
				end
				driver.set_state(saved_state, function(set_err)
					if not set_err then
						saved_state = nil
					end
					finish(set_err)
				end)
				return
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
		if stopped then
			return
		end
		pending = "temp_ascii"
		flush()
	end
	driver.restore = function()
		if stopped then
			return
		end
		pending = "restore"
		flush()
	end
	return driver
end

return M
