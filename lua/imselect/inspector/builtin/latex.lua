local M = {}
local filename_ascii = true

local rules = {
	source_file = true,
	comment = true,
	line_comment = true,
	block_comment = true,
	inline_formula = false,
	displayed_equation = false,
	math_environment = false,
	text_mode = true,
	comment_environment = true,
	listing_environment = false,
	minted_environment = false,
	luacode_environment = false,
	pycode_environment = false,
	sageblock_environment = false,
	sagesilent_environment = false,
	asy_environment = false,
	asydef_environment = false,
	source_code = false,
	command_name = false,
	todo_command_name = false,
	curly_group_label = false,
	curly_group_label_list = false,
	curly_group_uri = false,
	brack_group_key_value = false,
	curly_group_key_value = false,
	citation = false,
	package_include = false,
	class_include = false,
}

local metadata = { pdftitle = true, pdfauthor = true, pdfsubject = true, pdfkeywords = true }
local image_text = { alt = true, actualtext = true }

---@alias Imselect.LatexRole "file"|"ascii"|"text"|"inherit"

-- [0] classifies optional arguments; [1..n] classify required arguments.
local file_arg, import_args = { "file" }, { "file", "file" }
local text_arg, ascii_arg = { "text" }, { "ascii" }
local ascii_pair, ascii_triple = { "ascii", "ascii" }, { "ascii", "ascii", "ascii" }
local optional_ascii_arg = { [0] = "ascii", "ascii" }
---@type table<string, table<integer, Imselect.LatexRole>>
local command_args = {
	["\\input"] = file_arg,
	["\\include"] = file_arg,
	["\\subfile"] = file_arg,
	["\\subfileinclude"] = file_arg,
	["\\includegraphics"] = file_arg,
	["\\includegraphics*"] = file_arg,
	["\\includesvg"] = file_arg,
	["\\includeinkscape"] = file_arg,
	["\\verbatiminput"] = file_arg,
	["\\VerbatimInput"] = file_arg,
	["\\bibliography"] = file_arg,
	["\\bibliographystyle"] = file_arg,
	["\\documentclass"] = ascii_arg,
	["\\usepackage"] = ascii_arg,
	["\\RequirePackage"] = ascii_arg,
	["\\href"] = { "ascii", "text" },
	["\\url"] = ascii_arg,
	["\\import"] = import_args,
	["\\subimport"] = import_args,
	["\\inputfrom"] = import_args,
	["\\subimportfrom"] = import_args,
	["\\includefrom"] = import_args,
	["\\subincludefrom"] = import_args,
	["\\textrm"] = text_arg,
	["\\textnormal"] = text_arg,
	["\\textsf"] = text_arg,
	["\\texttt"] = text_arg,
	["\\textup"] = text_arg,
	["\\textit"] = text_arg,
	["\\textsl"] = text_arg,
	["\\textsc"] = text_arg,
	["\\textbf"] = text_arg,
	["\\textmd"] = text_arg,
	["\\emph"] = text_arg,
	["\\mbox"] = text_arg,
	["\\ensuremath"] = ascii_arg,
	["\\nameref"] = ascii_arg,
	["\\nameref*"] = ascii_arg,
	["\\gls"] = optional_ascii_arg,
	["\\Gls"] = optional_ascii_arg,
	["\\GLS"] = optional_ascii_arg,
	["\\glspl"] = optional_ascii_arg,
	["\\Glspl"] = optional_ascii_arg,
	["\\GLSpl"] = optional_ascii_arg,
	["\\acrshort"] = optional_ascii_arg,
	["\\acrlong"] = optional_ascii_arg,
	["\\acrfull"] = optional_ascii_arg,
	["\\newacronym"] = { [0] = "ascii", "ascii", "text", "text" },
	["\\newglossaryentry"] = ascii_arg,
	["\\newtheorem"] = { [0] = "ascii", "ascii", "text" },
	["\\newtheorem*"] = { [0] = "ascii", "ascii", "text" },
	["\\num"] = ascii_arg,
	["\\si"] = ascii_arg,
	["\\qty"] = ascii_pair,
	["\\SI"] = ascii_pair,
	["\\parbox"] = { [0] = "ascii", "ascii", "text" },
	["\\hspace"] = ascii_arg,
	["\\hspace*"] = ascii_arg,
	["\\vspace"] = ascii_arg,
	["\\vspace*"] = ascii_arg,
	["\\setlength"] = ascii_pair,
	["\\addtolength"] = ascii_pair,
	["\\rule"] = ascii_pair,
	["\\setcounter"] = ascii_pair,
	["\\addtocounter"] = ascii_pair,
	["\\stepcounter"] = ascii_arg,
	["\\refstepcounter"] = ascii_arg,
	["\\value"] = ascii_arg,
	["\\newcounter"] = optional_ascii_arg,
	["\\color"] = ascii_arg,
	["\\pagecolor"] = ascii_arg,
	["\\textcolor"] = { [0] = "ascii", "ascii", "inherit" },
	["\\definecolor"] = ascii_triple,
	["\\colorbox"] = { "ascii", "text" },
	["\\fcolorbox"] = { "ascii", "ascii", "text" },
}
local max_args = 0
for _, roles in pairs(command_args) do
	max_args = math.max(max_args, #roles)
end

local function empty_group(node)
	return node:child_count() == 2 and node:child(0):type() == "{" and node:child(1):type() == "}"
end

---@param node TSNode
---@param buffer integer
---@return Imselect.LatexRole?
local function argument_role(node, buffer)
	local parent = node:parent()
	local command = parent and parent:field("command")[1]
	if parent and command then
		local roles = command_args[vim.treesitter.get_node_text(command, buffer)]
		if not roles then
			return
		end
		if node:type():find("^brack_group") then
			return roles[0]
		end
		local argument = 0
		for child in parent:iter_children() do
			if child:type():find("^curly_group") or child:type() == "ERROR" and empty_group(child) then
				argument = argument + 1
			end
			if child == node then
				return roles[argument]
			end
		end
		return
	end
	-- Empty-argument errors retain command and delimiter siblings without named fields.
	local argument = 1
	local options = false
	local previous = node:prev_sibling()
	while previous and argument <= max_args do
		local kind = previous:type()
		local roles = command_args[kind]
		if roles then
			return roles[argument]
		elseif kind == "curly_group_path" or kind == "curly_group_uri" or kind == "curly_group" then
			argument = argument + 1
		elseif kind == "ERROR" and empty_group(previous) then
			argument = argument + 1
		elseif kind == "}" then
			previous = previous:prev_sibling()
			if not previous or previous:type() ~= "{" then
				return
			end
			argument = argument + 1
		elseif kind == "brack_group_key_value" and not options then
			options = true
		else
			return
		end
		previous = previous:prev_sibling()
	end
end

---@param node TSNode
---@param context Imselect.SyntaxContext
---@param left? TSNode
---@return string?
local function error_role(node, context, left)
	local row, col = context.row, context.col
	local right = assert(context.root):descendant_for_range(row, col, row, col)
	local child = (right and node:child_with_descendant(right)) or (left and node:child_with_descendant(left))
	if not child then
		return
	end
	local start_row, start_col = child:start()
	if child:type() == "}" and start_row == row and start_col == col then
		child = child:prev_sibling()
	end
	if not child then
		return
	end
	start_row, start_col = child:start()
	local end_row, end_col = child:end_()
	if child:type() == "{" and (start_row < row or start_row == row and start_col < col) then
		return argument_role(child, context.buffer)
			or (empty_group(node) and argument_role(node, context.buffer) or nil)
	elseif child:type() == "curly_group" and (row < end_row or row == end_row and col < end_col) then
		return argument_role(child, context.buffer)
	end
end

---@param pair TSNode
---@param buffer integer
---@return boolean
local function prose_value(pair, buffer)
	local key = pair:field("key")[1]
	local options = pair:parent()
	local owner = options and options:parent()
	if not key or not options or not owner then
		return false
	end
	local name = vim.trim(vim.treesitter.get_node_text(key, buffer))
	local command = owner:type()
	if command == "ERROR" then
		local previous = options:prev_sibling()
		command = previous and previous:type() or command
	end
	if command == "graphics_include" or command == "\\includegraphics" then
		return image_text[name] == true
	elseif owner:type() == "package_include" and metadata[name] then
		local paths = owner:field("paths")[1]
		if paths then
			for _, path in ipairs(paths:field("path")) do
				if vim.trim(vim.treesitter.get_node_text(path, buffer)) == "hyperref" then
					return true
				end
			end
		end
	end
	return false
end

---@param context Imselect.SyntaxContext
---@return boolean
function M.in_text(context)
	local root = assert(context.root)
	local buffer, row, col = context.buffer, context.row, context.col
	local left = col > 0 and root:descendant_for_range(row, col - 1, row, col - 1) or nil
	local line = vim.api.nvim_buf_get_lines(buffer, row, row + 1, false)[1] or ""
	local previous_char = line:sub(col, col)
	-- A control word extends only after a letter, including the parser's @ names.
	if previous_char:find("[A-Za-z@]") and left then
		local kind = left:type()
		if kind == "command_name" or kind == "todo_command_name" or (not left:named() and kind:sub(1, 1) == "\\") then
			return false
		end
	elseif previous_char == "\\" and left and left:type() == "command_name" then
		local _, start_col = left:start()
		-- A lone backslash starts a command; \\ is already a complete control symbol.
		if col == start_col + 1 then
			return false
		end
	end
	local node = root:named_descendant_for_range(row, col, row, col)
	-- At EOL, an unfinished argument can end just before the insertion point.
	if node and node:type() == "source_file" and left and left:parent() and left:parent():type() == "ERROR" then
		node = left:parent()
	end
	while node do
		local kind = node:type()
		local parent = node:parent()
		local role
		if kind == "ERROR" or kind:find("^curly_group") or kind:find("^brack_group") then
			if kind == "ERROR" then
				role = error_role(node, context, left)
			else
				role = argument_role(node, buffer)
			end
			if role and role ~= "inherit" then
				return role == "text" or role == "file" and filename_ascii == false
			end
		end
		if role ~= "inherit" then
			-- Citation notes remain prose even inside math.
			if kind == "brack_group" and parent and parent:type() == "citation" then
				return true
			elseif kind == "value" and parent and parent:type() == "key_value_pair" then
				return prose_value(parent, buffer)
			elseif kind == "key_value_pair" then
				local equals = node:child(1)
				if equals and equals:type() == "=" then
					local end_row, end_col = equals:end_()
					if row > end_row or row == end_row and col >= end_col then
						return prose_value(node, buffer)
					end
				end
				return false
			elseif
				kind == "curly_group_path"
				or kind == "curly_group_path_list"
				or kind == "curly_group_glob_pattern"
			then
				return filename_ascii == false
			elseif kind == "brack_group_key_value" then
				-- At a value's end, typing before ',' or ']' still extends that value.
				---@type TSNode?
				local previous = left
				if not previous or previous == node then
					local right = root:descendant_for_range(row, col, row, col)
					local child = right and node:child_with_descendant(right)
					previous = child and child:prev_sibling() or nil
				end
				while previous and previous ~= node do
					if previous:type() == "ERROR" and previous:parent() == node then
						local pair = previous:prev_named_sibling()
						local end_row, end_col = previous:end_()
						if
							pair
							and pair:type() == "key_value_pair"
							and not pair:field("value")[1]
							and (end_row < row or end_row == row and end_col <= col)
							and vim.treesitter.get_node_text(previous, buffer) == "="
						then
							return prose_value(pair, buffer)
						end
					end
					if previous:type() == "key_value_pair" and previous:parent() == node then
						local end_row, end_col = previous:end_()
						if (end_row < row or end_row == row and end_col <= col) and previous:field("value")[1] then
							return prose_value(previous, buffer)
						end
						break
					end
					previous = previous:parent()
				end
			end
			local text = rules[kind]
			if text ~= nil then
				return text
			end
		end
		node = parent
	end
	return false
end

---@class Imselect.LatexOptions
---@field filename_ascii? boolean Default true; false restores input for filenames and directories.

--- Configure the shared built-in classifier.
---@param opts Imselect.LatexOptions
function M.setup(opts)
	assert(opts.filename_ascii == nil or type(opts.filename_ascii) == "boolean", "filename_ascii must be boolean")
	filename_ascii = opts.filename_ascii ~= false
end

return M
