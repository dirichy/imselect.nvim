vim.opt.rtp:prepend(vim.fn.getcwd())
local seed = tonumber(vim.env.IMSELECT_TEST_SEED) or os.time()
math.randomseed(seed)

-- Precompute requests so their timing does not depend on driver completions.
local bursts = {}
for index = 1, 3 do
	local requests, elapsed = {}, 0
	while elapsed < 1800 do
		elapsed = elapsed + math.random(5, 25)
		requests[#requests + 1] = { after = elapsed, ascii = math.random(2) == 1 }
	end
	bursts[index] = requests
end

local started = vim.uv.hrtime()
local events = {}
local state, in_flight, sending = "input-A", 0, false
local failure
local function record(event, fields)
	fields = fields or {}
	fields.event = event
	fields.ms = (vim.uv.hrtime() - started) / 1e6
	fields.state = state
	fields.in_flight = in_flight
	events[#events + 1] = fields
end
local function begin(operation, value)
	in_flight = in_flight + 1
	local delay = math.random(200, 800)
	record(operation .. ".start", { value = value, delay_ms = delay })
	if in_flight ~= 1 then
		failure = failure or "driver operations overlapped"
	end
	return delay
end

local driver = require("imselect.util").with_restore({
	ascii_state = "ascii",
	get_state = function(done)
		local observed = state
		local delay = begin("get")
		vim.defer_fn(function()
			in_flight = in_flight - 1
			record("get.done", { observed = observed })
			done(observed)
		end, delay)
	end,
	set_state = function(value, done)
		local delay = begin("set", value)
		-- The external effect can happen before its completion reaches Neovim.
		vim.defer_fn(function()
			state = value
			record("set.applied", { value = value })
		end, math.random(50, delay - 50))
		vim.defer_fn(function()
			in_flight = in_flight - 1
			record("set.done", { value = value })
			done()
		end, delay)
	end,
})

local function request(ascii)
	record("request", { ascii = ascii })
	if ascii then
		driver.temp_ascii()
	else
		driver.restore()
	end
end
local function burst(index, final_ascii)
	sending = true
	local requests = bursts[index]
	for _, entry in ipairs(requests) do
		vim.defer_fn(function()
			request(entry.ascii)
		end, entry.after)
	end
	vim.defer_fn(function()
		request(final_ascii)
		sending = false
	end, requests[#requests].after + 25)
end
local function await(expected)
	local settled = vim.wait(6000, function()
		return failure ~= nil or (not sending and in_flight == 0 and state == expected)
	end, 5)
	assert(not failure, failure)
	assert(settled, "did not settle at " .. expected .. "; observed " .. state)
	record("settled", { expected = expected })
end

print("restore_slow: seed=" .. seed)
local ok, err = xpcall(function()
	request(true)
	burst(1, true)
	await("ascii")
	request(false)
	await("input-A")

	request(true)
	await("ascii")
	state = "input-B"
	record("manual-change")
	request(true) -- The slow query must preserve this manual choice, even amid newer requests.
	burst(2, false)
	await("input-B")

	burst(3, true)
	await("ascii")
	request(false)
	await("input-B")
end, debug.traceback)
if not ok then
	io.stderr:write("restore_slow: seed=" .. seed .. "\n" .. vim.json.encode(events) .. "\n")
	error(err)
end
print("restore_slow: OK")
