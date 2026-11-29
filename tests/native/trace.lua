-- Native-test diagnostics wrap real operations; production drivers need no test hooks.
local M = {}
local path = vim.env.IMSELECT_TRACE

function M.write(event, fields)
	if not path then
		return
	end
	fields = fields or {}
	fields.event = event
	fields.time = os.date("!%Y-%m-%dT%H:%M:%SZ")
	fields.monotonic_ms = vim.uv.hrtime() / 1e6
	local file = assert(io.open(path, "a"))
	file:write(vim.json.encode(fields), "\n")
	file:close()
end

function M.watch_worker()
	if not path then
		return
	end
	local jobstart, chansend, jobstop = vim.fn.jobstart, vim.fn.chansend, vim.fn.jobstop
	rawset(vim.fn, "jobstart", function(args, opts)
		local stdout, stderr, exit = opts.on_stdout, opts.on_stderr, opts.on_exit
		opts.on_stdout = function(job, lines, event)
			M.write("worker.stdout", { job = job, lines = lines })
			if stdout then
				stdout(job, lines, event)
			end
		end
		opts.on_stderr = function(job, lines, event)
			M.write("worker.stderr", { job = job, lines = lines })
			if stderr then
				stderr(job, lines, event)
			end
		end
		opts.on_exit = function(job, code, event)
			M.write("worker.exit", { job = job, code = code })
			if exit then
				exit(job, code, event)
			end
		end
		local job = jobstart(args, opts)
		M.write("worker.start", { job = job, command = args[1] })
		return job
	end)
	rawset(vim.fn, "chansend", function(job, data)
		M.write("worker.send", { job = job, data = data })
		return chansend(job, data)
	end)
	rawset(vim.fn, "jobstop", function(job)
		M.write("worker.stop", { job = job })
		return jobstop(job)
	end)
end

return M
