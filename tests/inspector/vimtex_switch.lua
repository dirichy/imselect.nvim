local support = dofile("tests/support/vimtex.lua")
local fixture, document = support.write_fixture()
local body_row = #document - 1

-- An embedded Neovim processes real Insert-mode input.
local child = vim.fn.jobstart(
	{ vim.v.progpath, "--embed", "--headless", "-n", "-u", "NONE", "-i", "NONE" },
	{ rpc = true }
)
if child <= 0 then
	vim.fn.delete(fixture)
	error("Could not start an embedded Neovim")
end
---@return any RPC results depend on the requested Neovim method.
local function request(method, ...)
	return vim.rpcrequest(child, method, ...)
end

local function wait_input(expected, message)
	assert(
		vim.wait(1000, function()
			return request("nvim_get_mode").mode == "i" and request("nvim_get_var", "imselect_test_input") == expected
		end),
		message
	)
end

local function feed(keys, line, col, expected, message)
	request("nvim_input", keys)
	assert(
		vim.wait(1000, function()
			return request("nvim_get_current_line") == line and request("nvim_win_get_cursor", 0)[2] == col
		end),
		message
	)
	wait_input(expected, message)
end

local function start_snippet(template)
	request(
		"nvim_exec_lua",
		[[
		local template = ...
		vim.keymap.set("i", "<F5>", function()
			vim.snippet.expand(template)
		end)
		vim.api.nvim_set_current_line("")
	]],
		{ template }
	)
	wait_input(true, "blank line restores text input")
end

local ok, err = pcall(function()
	request("nvim_exec_lua", [[dofile("tests/support/vimtex.lua").open_fixture(...)]], { fixture })
	request(
		"nvim_exec_lua",
		[=[
		local row = ...
		local imselect = require("imselect")
		imselect.set_inspector(require("imselect.inspector.vimtex"), { filetype = "tex" })
		vim.api.nvim_buf_set_lines(0, row - 1, row, false, { [[\ref{}]] })
		vim.api.nvim_win_set_cursor(0, { row, 5 })
		-- Reproduce a standard auto-pair's overtype behavior at the existing closer.
		vim.keymap.set("i", "}", function()
			local col = vim.api.nvim_win_get_cursor(0)[2]
			return vim.api.nvim_get_current_line():sub(col + 1, col + 1) == "}" and "<Right>" or "}"
		end, { expr = true })
		vim.keymap.set("i", "<F6>", function()
			vim.snippet.jump(1)
		end)
		package.preload["imselect.driver.test"] = function()
			return dofile("tests/support/driver.lua")
		end
		vim.g.imselect_test_input = true
		imselect.setup({ driver = "test" })
	]=],
		{ body_row }
	)

	request("nvim_input", "i")
	wait_input(false, "empty reference selects ASCII")
	feed("key", [[\ref{key}]], 8, false, "typing before the paired brace stays ASCII")
	feed("}", [[\ref{key}]], 9, true, "overtype exits the reference and immediately restores input")
	feed("<Left>", [[\ref{key}]], 8, false, "moving before the existing closer reenters the reference")
	feed("<Right>", [[\ref{key}]], 9, true, "moving after the same closer restores input again")

	start_snippet([[\href{$1}{$2}$0]])
	feed("<F5>", [[\href{}{}]], 6, false, "empty URL snippet field selects ASCII")
	feed("<F6>", [[\href{}{}]], 8, true, "jumping to empty link text restores input")
	feed("<F6>", [[\href{}{}]], 9, true, "snippet exit restores outer text input")

	start_snippet([[\ref{$1}$0]])
	feed("<F5>", [[\ref{}]], 5, false, "empty reference snippet field selects ASCII")
	feed("<F6>", [[\ref{}]], 6, true, "snippet exit restores text immediately after the closer")

	request(
		"nvim_exec_lua",
		[=[
		local row = ...
		local line = [[\includegraphics[width={}]{图}]]
		local col = assert(line:find("={", 1, true))
		vim.api.nvim_set_current_line(line)
		vim.api.nvim_win_set_cursor(0, { row, col })
	]=],
		{ body_row }
	)
	wait_input(false, "the value starts in ASCII before the opening brace")
	feed(
		"<Right>",
		[[\includegraphics[width={}]{图}]],
		#[[\includegraphics[width={]],
		false,
		"entering the brace keeps ASCII"
	)
end)
vim.fn.jobstop(child)
vim.fn.delete(fixture)
assert(ok, err)
print("VimTeX inspector switching: OK")
