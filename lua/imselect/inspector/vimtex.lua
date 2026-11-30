local builtin_in_text = require("imselect.syntax").in_text
local arguments = require("imselect.inspector.vimtex.arguments")

local group_role = require("imselect.inspector.vimtex.groups")

local function stack_at(row, col)
	local groups = vim.fn.synstack(row, col)
	for i, id in ipairs(groups) do
		groups[i] = vim.fn.synIDattr(id, "name")
	end
	return groups
end

local function in_options(groups, depth)
	for i = depth or #groups, 1, -1 do
		local name = groups[i]
		if name == "texFileOpt" or name == "texFilesOpt" then
			return true
		end
	end
	return false
end

---@param groups string[]
---@param depth? integer
---@param position? Imselect.VimtexPosition
---@return boolean?
local function in_text(groups, depth, position)
	if in_options(groups, depth) then
		return false
	end

	local inherit
	for i = depth or #groups, 1, -1 do
		local name = groups[i]
		local role, owner = group_role(name)
		if type(role) == "boolean" then
			return role
		elseif role == "builtin" then
			return nil
		elseif role == "file" then
			if position and arguments.is_file_identifier(position, name, i, owner, stack_at) then
				return false
			end
			inherit = true
		elseif role == "inherit" and position then
			inherit = true
		end
	end
	return inherit
end

local function shared_stack_depth(left, right)
	local depth = 0
	while left[depth + 1] and left[depth + 1] == right[depth + 1] do
		depth = depth + 1
	end
	return depth
end

local function has_group(groups, pattern)
	for _, name in ipairs(groups) do
		if name:find(pattern) then
			return true
		end
	end
	return false
end

local function after_closing(left, right, next_char, position)
	if left[#left] == "texDelim" and (next_char == "}" or next_char == "]") then
		-- Ordinary closing tokens already omit their own region. The upcoming
		-- closer can omit another region that still applies at this caret.
		local text = in_text(left, nil, position)
		if text ~= nil then
			return text
		end
	end
	-- VimTeX marks a closing math delimiter without its enclosing math zone.
	-- A caret immediately before it is still inside that zone.
	if (right[#right] or ""):find("^texMathDelimZone") and has_group(left, "^texMathZone") then
		return false
	end
	return in_text(right, nil, position)
end

local function before_opening(position, left)
	local buffer, row, col = position.buffer, position.row, position.col
	local right = stack_at(row, col + 1)
	local previous
	if col == 0 and row > 1 then
		previous = vim.api.nvim_buf_get_lines(buffer, row - 2, row - 1, false)[1]
		left = stack_at(row - 1, #previous + 1)
	end

	local text = in_text(right, shared_stack_depth(right, left), position)
	if text ~= nil then
		return text
	end
	if in_text(right) ~= nil then
		return true
	end
	if not previous or previous == "" then
		return
	end

	-- A line break can leave only a generic group at the next opening.
	-- The preceding reference or link command still identifies the gap.
	for _, name in ipairs(stack_at(row - 1, #previous)) do
		if name:find("^texCmdRef") or name == "texCmdHyperref" or name == "texCmdCRef" then
			return in_text(left, nil, position) ~= false
		end
	end
end

local function fallback(buffer, reason)
	vim.notify_once("imselect: " .. reason .. " Using the built-in inspector.", vim.log.levels.WARN)
	return builtin_in_text(buffer)
end

---@param buffer integer
---@return boolean
return function(buffer)
	if
		vim.fn.exists("b:vimtex_syntax") ~= 1
		or vim.b[buffer].current_syntax ~= "tex"
		or vim.bo[buffer].syntax ~= "tex"
	then
		return fallback(buffer, "VimTeX syntax is unavailable. Make sure VimTeX syntax is enabled for this buffer.")
	end

	local row, col = unpack(vim.api.nvim_win_get_cursor(0))
	local line = vim.api.nvim_get_current_line()
	local max_col = vim.bo[buffer].synmaxcol
	if max_col > 0 and col >= max_col then
		return fallback(buffer, "VimTeX cannot inspect the cursor position beyond 'synmaxcol'.")
	end

	-- synstack expects the byte column at the start of the character.
	local left_col = col > 0 and col + vim.str_utf_start(line, col) or 0
	local left = left_col > 0 and stack_at(row, left_col) or {}
	if has_group(left, "^texComment") then
		return not in_options(left)
	end

	-- Preserve the built-in command-name policy even inside a prose argument.
	if col > 0 and line:sub(1, col):find("\\[A-Za-z@]*%*?$") then
		if in_options(left) then
			return false
		end
		return builtin_in_text(buffer)
	end

	local previous_char = col > 0 and line:sub(col, col)
	local next_char = line:sub(col + 1, col + 1)
	local position = { buffer = buffer, row = row, col = col, line = line }
	local text
	if (next_char == "{" or next_char == "[") and not arguments.is_escaped(line, col + 1) then
		-- Only enclosing groups apply between arguments, even when the right
		-- stack already includes the next parameter.
		text = before_opening(position, left)
	elseif previous_char == "}" or previous_char == "]" then
		if arguments.is_escaped(line, col) then
			return in_text(left, nil, position) ~= false
		end
		text = after_closing(left, stack_at(row, col + 1), next_char, position)
	elseif col == 0 then
		text = in_text(stack_at(row, 1), nil, position)
	else
		text = in_text(left, nil, position)
	end
	if text ~= nil then
		return text
	end
	return builtin_in_text(buffer)
end
