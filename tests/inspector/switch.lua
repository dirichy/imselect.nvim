-- An embedded Neovim processes real Insert-mode input without consuming this script's stdin.
local child = vim.fn.jobstart(
	{ vim.v.progpath, "--embed", "--headless", "-n", "-u", "NONE", "-i", "NONE" },
	{ rpc = true }
)
assert(child > 0)
---@return any RPC results depend on the requested Neovim method.
local function request(method, ...)
	return vim.rpcrequest(child, method, ...)
end
local function wait_state(mode, enabled, message)
	assert(
		vim.wait(1000, function()
			return request("nvim_get_mode").mode == mode and request("nvim_get_var", "imselect_test_input") == enabled
		end),
		message
	)
end
local ok, err = pcall(function()
	request(
		"nvim_exec_lua",
		[[
		vim.opt.rtp:prepend(vim.fn.getcwd())
		vim.env.SSH_TTY = nil
		vim.env.SSH_CONNECTION = nil
		vim.env.SSH_CLIENT = nil
		package.preload["imselect.driver.test"] = function()
			return dofile("tests/support/driver.lua")
		end
		vim.g.imselect_test_input = true
		vim.bo.filetype = "lua"
		vim.api.nvim_buf_set_lines(0, 0, -1, false, { "local value = 1", "-- hello", 'local text = "hello"' })
		require("imselect").setup({ driver = "test" })
	]],
		{}
	)
	wait_state("n", false, "Normal mode selects ASCII")
	request("nvim_input", "i")
	wait_state("i", false, "Insert in code stays ASCII")
	request("nvim_set_var", "imselect_test_input", true)
	request("nvim_input", "x")
	assert(vim.wait(1000, function()
		return request("nvim_get_current_line"):sub(1, 1) == "x"
	end))
	assert(request("nvim_get_var", "imselect_test_input") == true, "typing in code preserves a manual IME choice")
	request(
		"nvim_exec_lua",
		[[
		vim.opt.completeopt = { "menuone", "noselect" }
		vim.schedule(function()
			vim.fn.complete(1, { "xlocal_one", "xlocal_two" })
		end)
	]],
		{}
	)
	wait_state("ic", true, "Insert completion must preserve a manual IME choice in code")
	request("nvim_input", "<C-e>")
	wait_state("i", true, "closing completion stays in Insert without reapplying ASCII")
	request("nvim_input", "<C-x>")
	wait_state("ix", true, "CTRL-X completion is also an Insert submode")
	request("nvim_input", "<C-e>")
	wait_state("i", true, "leaving CTRL-X completion preserves the manual choice")
	request("nvim_input", "<Esc>")
	wait_state("n", false, "leaving code must reconcile a manual IME change even when both policies select ASCII")
	request("nvim_input", "i")
	wait_state("i", false, "reentering code stays ASCII")
	request("nvim_win_set_cursor", 0, { 2, 5 })
	wait_state("i", true, "moving into a comment restores the input method")
	request("nvim_win_set_cursor", 0, { 1, 6 })
	wait_state("i", false, "moving back into code selects ASCII")
	request("nvim_win_set_cursor", 0, { 3, 15 })
	wait_state("i", true, "moving into a string restores the input method")
	request("nvim_input", "<Esc>")
	wait_state("n", false, "leaving Insert selects ASCII in text too")
	request("nvim_input", "i")
	wait_state("i", true, "reentering text restores the original input method")
	request("nvim_input", "<Esc>")
	wait_state("n", false, "Normal mode selects ASCII again")
	request("nvim_win_set_cursor", 0, { 2, 5 })
	request("nvim_input", "i")
	wait_state("i", true, "comments restore text input")
	-- The replacement changes syntax without moving the insertion point.
	request("nvim_buf_set_lines", 0, 1, 2, false, { "local value = 1" })
	wait_state("i", false, "TextChangedI reparses syntax without a cursor move")
	request("nvim_input", "<Esc>")
	wait_state("n", false, "final Normal mode")

	request(
		"nvim_exec_lua",
		[[
		vim.bo.filetype = "markdown"
		vim.api.nvim_buf_set_lines(0, 0, -1, false, { "Host prose", "```lua", "local x = 1", "```" })
		local imselect = require("imselect")
		imselect.set_inspector(function() return false end, { language = { "markdown", "markdown_inline" } })
		imselect.set_inspector(function() return true end, { language = "lua" })
		vim.api.nvim_win_set_cursor(0, { 1, 4 })
	]],
		{}
	)
	request("nvim_input", "i")
	wait_state("i", false, "host language override selects ASCII")
	request("nvim_win_set_cursor", 0, { 3, 6 })
	wait_state("i", true, "entering an injected language selects its registered inspector")
	request("nvim_win_set_cursor", 0, { 1, 4 })
	wait_state("i", false, "leaving the injection restores the host language override")
	request("nvim_input", "<Esc>")
	wait_state("n", false, "Normal mode still selects ASCII after injection overrides")

	request(
		"nvim_exec_lua",
		[=[
		vim.bo.filetype = "tex"
		vim.api.nvim_buf_set_lines(0, 0, -1, false, { [[\input{}]] })
		vim.api.nvim_win_set_cursor(0, { 1, 7 })
	]=],
		{}
	)
	request("nvim_input", "i")
	wait_state("i", false, "entering an empty auto-paired filename selects ASCII despite ERROR")
	request("nvim_input", "a")
	assert(vim.wait(1000, function()
		return request("nvim_get_current_line") == [[\input{a}]]
	end))
	wait_state("i", false, "typing the first path character keeps ASCII as ERROR becomes a path node")
	request("nvim_input", "<Right>")
	wait_state("i", true, "crossing the filename closer restores outer text input")
	request("nvim_input", "<Left><BS>")
	assert(vim.wait(1000, function()
		return request("nvim_get_current_line") == [[\input{}]]
	end))
	wait_state("i", false, "deleting back to an empty filename keeps ASCII as the path becomes ERROR")

	request("nvim_input", "<Esc>")
	wait_state("n", false, "leave the filename before testing manual command input")
	request(
		"nvim_exec_lua",
		[=[
		vim.api.nvim_buf_set_lines(0, 0, -1, false, { [[\alp]] })
		vim.api.nvim_win_set_cursor(0, { 1, 3 })
		vim.g.imselect_test_input = false
		-- Exercise the real restoration wrapper rather than the policy-only test driver.
		require("imselect").driver = require("imselect.util").with_restore({
			ascii_state = false,
			get_state = function(done) done(vim.g.imselect_test_input) end,
			set_state = function(value, done)
				vim.g.imselect_test_input = value
				done()
			end,
		})
		require("imselect").update(true)
	]=],
		{}
	)
	request("nvim_input", "A")
	wait_state("i", false, "a command name selects ASCII")
	request("nvim_set_var", "imselect_test_input", true)
	for _, key in ipairs({ "h", "a", " " }) do
		local before = request("nvim_get_current_line")
		request("nvim_input", key)
		assert(vim.wait(1000, function()
			return request("nvim_get_current_line") == before .. key
		end))
		request("nvim_exec_lua", [[require("imselect").update()]], {})
		wait_state("i", true, "typing a command and returning to prose preserves manual Chinese input")
	end
end)
vim.fn.jobstop(child)
assert(ok, err)
print("syntax switching: OK")
