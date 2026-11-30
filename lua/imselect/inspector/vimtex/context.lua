local scan = require("imselect.inspector.vimtex.scan")
local syntax = require("imselect.inspector.vimtex.groups")

local rules = {}

local function preceding_nonspace(text, col)
	while col > 0 and text:sub(col, col):find("%s") do
		col = col - 1
	end
	return col
end

local function ascii_when(condition)
	if condition then
		return false
	end
	return "inherit"
end

local file_owners = {
	texFileArg = "texCmdClass",
	texFilesArg = "texCmdPackage",
}

local function file_identifier(text, ending, _, group, closed, stack)
	while closed[ending] and closed[ending].char == "[" do
		ending = preceding_nonspace(text, closed[ending].col - 1)
	end
	local command = text:sub(1, ending):match("()\\[A-Za-z@]+%*?$")
	if command and not scan.is_escaped(text, command) then
		return ascii_when(vim.tbl_contains(stack(command), file_owners[group]))
	end
end

rules.texFileArg = file_identifier
rules.texFilesArg = file_identifier

-- Standard floats share a placement slot. Other environments can use the
-- same syntax group for a title or a user-defined option.
local float_names = { figure = true, table = true }

function rules.texEnvOpt(text, ending, _, _, closed, stack)
	local name = closed[ending]
	if name and name.char == "{" and vim.tbl_contains(stack(name.col), "texEnvArgName") then
		local environment = text:sub(name.col + 1, ending - 1):match("^%s*(.-)%s*$")
		return ascii_when(float_names[(environment:gsub("%*$", ""))])
	end
end

local function parameter_count(_, ending, depth, group, closed, stack)
	local previous = closed[ending]
	if previous and previous.char == "[" then
		-- The second option is a default value, in the same group as the count.
		if stack(previous.col)[depth] == group then
			return "inherit"
		end
	elseif ending > 0 then
		return false
	end
end

rules.texNewcmdOpt = parameter_count
rules.texNewenvOpt = parameter_count

function rules.texTabularLength(text, ending)
	if ending > 0 then
		-- An @ insert uses the context outside the column declaration.
		return text:sub(ending, ending) == "@" and "outside_columns" or false
	end
end

function rules.texGroup(_, ending, depth, _, closed, stack)
	local previous = closed[ending]
	if previous and previous.char == "{" then
		-- The first number in this siunitx argument chain has a dedicated group.
		return ascii_when(stack(previous.col)[depth] == "texSIArgNumN")
	elseif ending > 0 then
		return "inherit"
	end
end

local M = {}

function M.in_options(groups, depth)
	for i = depth or #groups, 1, -1 do
		if syntax.is_option_list(groups[i]) then
			return true
		end
	end
	return false
end

---@param groups string[]
---@param depth? integer
---@param position? Imselect.VimtexPosition
---@return boolean?
function M.in_text(groups, depth, position)
	if M.in_options(groups, depth) then
		return false
	end

	local inherit, outside_columns
	for i = depth or #groups, 1, -1 do
		local name = groups[i]
		local role = syntax.role(name)
		if type(role) == "boolean" then
			return role
		elseif role == "columns" and not outside_columns then
			return false
		elseif position and rules[name] then
			local result = scan.argument(position, name, i, function(text, opening, closed, stack)
				local ending = preceding_nonspace(text, opening - 1)
				return rules[name](text, ending, i, name, closed, stack)
			end)
			if result == false then
				return false
			end
			outside_columns = outside_columns or result == "outside_columns"
			inherit = true
		elseif role == "inherit" and position then
			inherit = true
		end
	end
	return inherit
end

return M
