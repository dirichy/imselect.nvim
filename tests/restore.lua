vim.opt.rtp:prepend(vim.fn.getcwd())
local util = require("imselect.util")
local messages = {}
local notify = vim.notify
local function record_message(message)
	messages[#messages + 1] = message
end

vim.notify = record_message

-- Complete operations explicitly to exercise real request overlap, without timing assumptions.
local state, outstanding = "user-input", nil
local driver = util.with_restore({
	ascii_state = "ascii",
	get_state = function(done)
		assert(not outstanding, "overlapping driver operations")
		outstanding = { done = done }
	end,
	set_state = function(value, done)
		assert(not outstanding, "overlapping driver operations")
		outstanding = { value = value, done = done }
	end,
})
local function complete(err)
	local operation = assert(outstanding, "no operation to complete")
	outstanding = nil
	if operation.value then
		if not err then
			state = operation.value
		end
		operation.done(err)
	else
		operation.done(not err and state or nil, err)
	end
end

driver.restore()
assert(not outstanding and state == "user-input")
driver.temp_ascii()
driver.temp_ascii()
complete() -- Query; repeated intent is absorbed.
complete() -- Set ASCII.
assert(not outstanding and state == "ascii")
driver.restore()
complete() -- Query before restoring.
complete()
assert(not outstanding and state == "user-input")

-- Restore before a query completes skips the now-obsolete ASCII write.
driver.temp_ascii()
driver.restore()
complete()
assert(not outstanding and state == "user-input")

-- Intent changes during a write are serialized and only the latest is retained.
driver.temp_ascii()
complete()
driver.restore()
driver.temp_ascii()
complete() -- ASCII write, followed by the latest intent's query.
complete()
assert(not outstanding and state == "ascii")
driver.restore()
driver.temp_ascii()
complete() -- Restore query.
complete() -- Restore write must finish before the pending ASCII query starts.
complete()
complete()
assert(not outstanding and state == "ascii")

-- A manual choice becomes the next restore target; failed writes preserve it.
state = "manual-input"
driver.temp_ascii()
complete()
complete("set failed")
assert(not outstanding and state == "manual-input")
driver.temp_ascii()
complete()
complete()
driver.restore()
complete()
complete("restore failed")
assert(state == "ascii")
driver.restore()
complete()
complete()
assert(not outstanding and state == "manual-input")

-- A restore arriving during a query must preserve the manual choice it observes.
driver.temp_ascii()
complete()
complete()
state = "new-manual-input"
driver.temp_ascii()
driver.restore()
complete()
complete()
assert(not outstanding and state == "new-manual-input")

-- Failed queries release the queue and cannot erase a previously saved state.
driver.temp_ascii()
complete()
complete()
driver.temp_ascii()
driver.restore()
complete("query failed")
complete()
complete()
assert(not outstanding and state == "new-manual-input")
assert(vim.deep_equal(messages, { "set failed", "restore failed", "query failed" }))

-- Restoring must not overwrite a manual input choice with a saved ASCII state.
state = "ascii"
driver.temp_ascii()
complete()
state = "manual-Chinese"
driver.restore()
complete()
assert(not outstanding and state == "manual-Chinese")

-- A newer non-ASCII layout also takes precedence over the old saved layout.
driver.temp_ascii()
complete()
complete()
state = "manual-Japanese"
driver.restore()
complete()
assert(not outstanding and state == "manual-Japanese")

-- A failed restore query leaves the saved state available for a retry.
driver.temp_ascii()
complete()
complete()
driver.restore()
complete("restore query failed")
assert(not outstanding and state == "ascii")
driver.restore()
complete()
complete()
assert(not outstanding and state == "manual-Japanese")
assert(vim.deep_equal(messages, { "set failed", "restore failed", "query failed", "restore query failed" }))

-- Immediate callbacks and false states are valid too.
local active = true
local immediate = util.with_restore({
	ascii_state = false,
	get_state = function(done)
		done(active)
	end,
	set_state = function(value, done)
		active = value
		done()
	end,
})
immediate.temp_ascii()
immediate.temp_ascii()
assert(active == false)
immediate.restore()
assert(active == true)
active = false
immediate.temp_ascii()
immediate.restore()
assert(active == false)
immediate.temp_ascii()
active = true
immediate.restore()
assert(active == true, "a saved false state must not overwrite a manual true state")
vim.notify = notify
print("restore: OK")
