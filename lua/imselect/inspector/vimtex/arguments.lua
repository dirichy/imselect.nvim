local M = {}

---@class Imselect.VimtexPosition
---@field buffer integer
---@field row integer
---@field col integer Zero-based byte column of the insertion point
---@field line string

local max_lines, max_bytes, max_candidates = 24, 4096, 8

function M.is_escaped(line, col)
	local start = col
	while start > 1 and line:sub(start - 1, start - 1) == "\\" do
		start = start - 1
	end
	return (col - start) % 2 == 1
end

local function without_comment(line)
	for col in line:gmatch("()%%") do
		if not M.is_escaped(line, col) then
			return line:sub(1, col - 1)
		end
	end
	return line
end

local function prefix(position, multiline)
	local buffer, row, col = position.buffer, position.row, position.col
	local first = row
	if multiline then
		local row_offset = vim.api.nvim_buf_get_offset(buffer, row - 1)
		local limit = math.max(1, row - max_lines + 1)
		while first > limit do
			if row_offset - vim.api.nvim_buf_get_offset(buffer, first - 2) + col > max_bytes then
				break
			end
			first = first - 1
		end
	end

	local lines = first < row and vim.api.nvim_buf_get_lines(buffer, first - 1, row - 1, false) or {}
	lines[#lines + 1] = position.line:sub(1, col)
	local starts, offset = {}, 1
	for i, line in ipairs(lines) do
		lines[i] = without_comment(line)
		starts[i] = offset
		offset = offset + #lines[i] + 1
	end
	return table.concat(lines, "\n"), first, starts
end

local function coordinates(offset, first, starts)
	for i = #starts, 1, -1 do
		if offset >= starts[i] then
			return first + i - 1, offset - starts[i] + 1
		end
	end
end

local function delimiters(text)
	local braces, options, closed_options = {}, {}, {}
	for col, char in text:gmatch("()([{}%[%]])") do
		if not M.is_escaped(text, col) then
			if char == "{" then
				braces[#braces + 1] = col
			elseif char == "}" then
				-- Brackets inside a brace group cannot delimit an outer option.
				while options[#options] and options[#options].depth >= #braces do
					options[#options] = nil
				end
				braces[#braces] = nil
			elseif char == "[" then
				options[#options + 1] = { col = col, depth = #braces }
			elseif options[#options] and options[#options].depth == #braces then
				closed_options[col] = options[#options].col
				options[#options] = nil
			end
		end
	end
	return braces, options, closed_options
end

local function option_is_code(text, opening)
	local options = text:sub(opening + 1)
	local depth = 0
	local value_start
	for col, char in options:gmatch("()([{},=])") do
		if not M.is_escaped(options, col) then
			if char == "{" then
				depth = depth + 1
			elseif char == "}" then
				depth = depth - 1
			elseif depth == 0 and char == "," then
				value_start = nil
			elseif depth == 0 and not value_start then
				value_start = col + 1
			end
		end
	end
	return not value_start or not options:find("^%s*{", value_start)
end

local function preceding_nonspace(text, col)
	while col > 0 and text:sub(col, col):find("%s") do
		col = col - 1
	end
	return col
end

local function preceding_command(text, opening, closed_options)
	local ending = preceding_nonspace(text, opening - 1)
	while closed_options[ending] do
		ending = preceding_nonspace(text, closed_options[ending] - 1)
	end
	local command = text:sub(1, ending):match("()\\[A-Za-z@]+%*?$")
	if not command or M.is_escaped(text, command) then
		return
	end
	return command
end

local function classify(position, group, depth, owner, stack_at, multiline)
	local text, first, starts = prefix(position, multiline)
	local braces, options, closed_options = delimiters(text)
	local openings = owner and braces or options
	for i = #openings, math.max(1, #openings - max_candidates + 1), -1 do
		local opening = owner and openings[i] or openings[i].col
		local row, col = coordinates(opening, first, starts)
		local groups = stack_at(row, col)
		if groups[depth] == group then
			local before = col > 1 and stack_at(row, col - 1 + vim.str_utf_start(text, opening - 1)) or {}
			if before[depth] ~= group then
				if not owner then
					return option_is_code(text, opening)
				end
				local command = preceding_command(text, opening, closed_options)
				if command then
					return vim.tbl_contains(stack_at(coordinates(command, first, starts)), owner)
				end
				return
			end
		end
	end
end

-- Return nil when the available prefix does not establish an argument boundary.
---@param position Imselect.VimtexPosition
---@param group string
---@param depth integer
---@param owner? string
---@param stack_at fun(row: integer, col: integer): string[]
---@return boolean?
function M.is_code(position, group, depth, owner, stack_at)
	if position.col > max_bytes then
		return
	end
	local code = classify(position, group, depth, owner, stack_at, false)
	if code == nil and position.row > 1 and position.col < max_bytes then
		return classify(position, group, depth, owner, stack_at, true)
	end
	return code
end

return M
