local M = {}

---@class Imselect.VimtexPosition
---@field buffer integer
---@field row integer
---@field col integer Zero-based byte column of the insertion point
---@field line string

local max_lines, max_bytes, max_candidates = 24, 4096, 8

function M.stack(row, col)
	local groups = vim.fn.synstack(row, col)
	for i, id in ipairs(groups) do
		groups[i] = vim.fn.synIDattr(id, "name")
	end
	return groups
end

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
	local open, closed = {}, {}
	for col, char in text:gmatch("()([{}%[%]])") do
		if not M.is_escaped(text, col) then
			if char == "{" or char == "[" then
				open[#open + 1] = { col = col, char = char }
			elseif char == "}" then
				-- Unmatched brackets inside braces cannot close an outer option.
				while open[#open] and open[#open].char == "[" do
					open[#open] = nil
				end
				if open[#open] then
					closed[col] = open[#open]
					open[#open] = nil
				end
			elseif open[#open] and open[#open].char == "[" then
				closed[col] = open[#open]
				open[#open] = nil
			end
		end
	end
	return open, closed
end

local function visit_argument(position, group, depth, visit, multiline)
	local text, first, starts = prefix(position, multiline)
	local open, closed = delimiters(text)
	local function stack_at_offset(offset)
		return M.stack(coordinates(offset, first, starts))
	end
	for i = #open, math.max(1, #open - max_candidates + 1), -1 do
		local opening = open[i].col
		if stack_at_offset(opening)[depth] == group then
			local row, col = coordinates(opening, first, starts)
			local before = col > 1 and M.stack(row, col - 1 + vim.str_utf_start(text, opening - 1)) or {}
			if before[depth] ~= group then
				return visit(text, opening, closed, stack_at_offset)
			end
		end
	end
end

---@param position Imselect.VimtexPosition
---@param group string
---@param depth integer
---@param visit function
-- If this line provides no result, try the bounded prefix of preceding lines.
function M.argument(position, group, depth, visit)
	if position.col > max_bytes then
		return
	end
	local result = visit_argument(position, group, depth, visit, false)
	if result == nil and position.row > 1 and position.col < max_bytes then
		return visit_argument(position, group, depth, visit, true)
	end
	return result
end

return M
