local M = {}
local syntax = require("imselect.syntax")

---@alias Imselect.LatexRole "ascii"|"text"|"inherit"

---@type table<string, Imselect.LatexRole>
local node_rules

local metadata = { pdftitle = true, pdfauthor = true, pdfsubject = true, pdfkeywords = true }
local image_text = { alt = true, actualtext = true }

---@type table<string, table<integer, Imselect.LatexRole>>
local command_args
local max_args = 0

---@type table<string, { body: "ascii"|"text" }>
local environments = {
	document = { body = "text" },
}

local function empty_group(node)
	return node:child_count() == 2 and node:child(0):type() == "{" and node:child(1):type() == "}"
end

---@param node TSNode
---@param buffer integer
---@return Imselect.LatexRole?
local function command_argument_role(node, buffer)
	local parent = node:parent()
	local command = parent and parent:field("command")[1]
	local signature
	if parent then
		if parent:type() == "begin" and node == parent:field("name")[1] then
			return "ascii"
		end
		signature = command and command_args[vim.treesitter.get_node_text(command, buffer)]
	end
	if parent and signature then
		if node:type():find("^brack_group") then
			return signature[0]
		end
		local argument = 0
		for child in parent:iter_children() do
			if child:type():find("^curly_group") or child:type() == "ERROR" and empty_group(child) then
				argument = argument + 1
			end
			if child == node then
				return signature[argument]
			end
			if argument >= #signature then
				return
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
---@return Imselect.LatexRole?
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
		return command_argument_role(child, context.buffer)
			or (empty_group(node) and command_argument_role(node, context.buffer) or nil)
	elseif child:type() == "curly_group" and (row < end_row or row == end_row and col < end_col) then
		return command_argument_role(child, context.buffer)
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

--- Find the current value's key in a braced key-value argument prefix.
---@param prefix string Argument text from its opening brace to the cursor.
---@return string?
local function value_key(prefix)
	local depth, segment, index = 0, 2, 2
	local equals
	while index <= #prefix do
		local char = prefix:sub(index, index)
		if char == "\\" then
			index = index + 1
		elseif char == "%" then
			index = prefix:find("\n", index, true) or #prefix
		elseif char == "{" then
			depth = depth + 1
		elseif char == "}" then
			depth = depth - 1
		elseif depth == 0 and char == "," then
			segment, equals = index + 1, nil
		elseif depth == 0 and char == "=" and not equals then
			equals = index
		end
		index = index + 1
	end
	return equals and vim.trim(prefix:sub(segment, equals - 1)) or nil
end

---@param left? TSNode
---@param line string
---@param col integer
---@return boolean
local function typing_command(left, line, col)
	if not left then
		return false
	end
	local previous_char = line:sub(col, col)
	-- A control word extends only after a letter, including the parser's @ names.
	if previous_char:find("[A-Za-z@]") then
		local kind = left:type()
		return kind == "command_name" or kind == "todo_command_name" or not left:named() and kind:sub(1, 1) == "\\"
	elseif previous_char == "\\" and left:type() == "command_name" then
		local _, start_col = left:start()
		-- A lone backslash starts a command; \\ is a complete control symbol.
		return col == start_col + 1
	end
	return false
end

---@param node TSNode
---@param context Imselect.SyntaxContext
---@param left? TSNode
---@return Imselect.LatexRole?
local function argument_role(node, context, left)
	local kind = node:type()
	if kind == "ERROR" then
		return error_role(node, context, left)
	end
	if not kind:find("^curly_group") and not kind:find("^brack_group") then
		return
	end
	local parent = node:parent()
	local command = parent and parent:field("command")[1]
	-- The grammar does not provide key_value_pair nodes for hypersetup.
	if command and vim.treesitter.get_node_text(command, context.buffer) == "\\hypersetup" then
		local start_row, start_col = node:start()
		local prefix = table.concat(
			vim.api.nvim_buf_get_text(context.buffer, start_row, start_col, context.row, context.col, {}),
			"\n"
		)
		return metadata[value_key(prefix)] and "text" or "ascii"
	end
	return command_argument_role(node, context.buffer)
end

---@param node TSNode Option list containing the insertion point.
---@param context Imselect.SyntaxContext
---@param left? TSNode
---@return boolean?
local function option_tail_text(node, context, left)
	local buffer, row, col = context.buffer, context.row, context.col
	local root = assert(context.root)
	-- At a value's end, typing before ',' or ']' still extends that value.
	---@type TSNode?
	local previous = left
	if not previous or previous == node then
		local right = root:descendant_for_range(row, col, row, col)
		local right_child = right and node:child_with_descendant(right)
		previous = right_child and right_child:prev_sibling() or nil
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

---@param node TSNode
---@param context Imselect.SyntaxContext
---@param left? TSNode
---@return boolean?
local function option_text(node, context, left)
	local kind, parent = node:type(), node:parent()
	if kind == "value" and parent and parent:type() == "key_value_pair" then
		return prose_value(parent, context.buffer)
	elseif kind == "key_value_pair" then
		local equals = node:child(1)
		if equals and equals:type() == "=" then
			local end_row, end_col = equals:end_()
			if context.row > end_row or context.row == end_row and context.col >= end_col then
				return prose_value(node, context.buffer)
			end
		end
		return false
	elseif kind == "brack_group_key_value" then
		return option_tail_text(node, context, left)
	end
end

---@param node TSNode
---@param buffer integer
---@return boolean?
local function environment_text(node, buffer)
	-- An unclosed environment retains its begin node inside ERROR.
	local begin = node:field("begin")[1] or node:type() == "ERROR" and node:named_child(0)
	local name = begin and begin:type() == "begin" and begin:field("name")[1]
	if name then
		local text = vim.treesitter.get_node_text(name, buffer)
		local env = environments[vim.trim(text:sub(2, -2))]
		if env then
			return env.body == "text"
		end
	end
end

---@param root TSNode
---@return boolean
local function file_text(root)
	-- Inspect up to eight non-comment root nodes; fragments stay prose.
	local checked = 0
	for index = 0, root:named_child_count() - 1 do
		local kind = root:named_child(index):type()
		if kind == "class_include" then
			return false
		end
		if kind ~= "line_comment" and kind ~= "block_comment" and kind ~= "comment" then
			checked = checked + 1
			if checked == 8 then
				break
			end
		end
	end
	return true
end

---@param context Imselect.SyntaxContext
---@return boolean
local function in_text(context)
	local root = assert(context.root)
	local buffer, row, col = context.buffer, context.row, context.col
	local left = col > 0 and root:descendant_for_range(row, col - 1, row, col - 1) or nil
	local line = vim.api.nvim_buf_get_lines(buffer, row, row + 1, false)[1] or ""
	if typing_command(left, line, col) then
		return false
	end
	local node = root:named_descendant_for_range(row, col, row, col)
	if left and syntax.extendable_nodes[left:type()] then
		node = left
	end
	-- At EOL, an unfinished argument can end just before the insertion point.
	if node == root then
		local ancestor = left
		while ancestor do
			if ancestor:type() == "ERROR" then
				node = ancestor
				break
			end
			ancestor = ancestor:parent()
		end
	end
	local child
	while node do
		local kind, parent = node:type(), node:parent()
		local role = argument_role(node, context, left)
		if role and role ~= "inherit" then
			return role == "text"
		end
		if role ~= "inherit" then
			-- Citation notes remain prose even inside math.
			if kind == "brack_group" and parent and parent:type() == "citation" then
				return true
			end
			local text = option_text(node, context, left)
			if text == nil then
				if (kind == "generic_environment" or kind == "ERROR") and (not child or child:type() ~= "begin") then
					text = environment_text(node, buffer)
				elseif kind == "source_file" then
					return file_text(root)
				end
			end
			if text ~= nil then
				return text
			end
			local rule = node_rules[kind]
			if rule and rule ~= "inherit" then
				return rule == "text"
			end
		end
		child, node = node, parent
	end
	return false
end

---@param buffer integer
---@param context? Imselect.SyntaxContext
---@return boolean
function M.in_text(buffer, context)
	context = context or syntax.context(buffer)
	local root = context.root
	if not root then
		return true
	end
	return in_text(context)
end

---@class Imselect.LatexOptions
---@field filename_ascii? boolean Default true; false restores input for filenames and directories.
---@field node_rules? table<string, Imselect.LatexRole> Node classifications; inherit removes the default rule.
---@field command_args? table<string, table<integer, Imselect.LatexRole>> Complete replacement signatures by command.

--- Configure the shared built-in classifier.
---@param opts Imselect.LatexOptions
---@return Imselect.Inspector
function M.setup(opts)
	local file_role = opts.filename_ascii == false and "text" or "ascii"
	node_rules = {
		comment = "text",
		line_comment = "text",
		block_comment = "text",
		inline_formula = "ascii",
		displayed_equation = "ascii",
		math_environment = "ascii",
		text_mode = "text",
		title_declaration = "text",
		author_declaration = "text",
		comment_environment = "text",
		listing_environment = "ascii",
		minted_environment = "ascii",
		luacode_environment = "ascii",
		pycode_environment = "ascii",
		sageblock_environment = "ascii",
		sagesilent_environment = "ascii",
		asy_environment = "ascii",
		asydef_environment = "ascii",
		source_code = "ascii",
		command_name = "ascii",
		todo_command_name = "ascii",
		curly_group_label = "ascii",
		curly_group_label_list = "ascii",
		curly_group_uri = "ascii",
		brack_group_key_value = "ascii",
		curly_group_key_value = "ascii",
		citation = "ascii",
		package_include = "ascii",
		class_include = "ascii",
		curly_group_path = file_role,
		curly_group_path_list = file_role,
		curly_group_glob_pattern = file_role,
	}
	node_rules = vim.tbl_extend("force", node_rules, opts.node_rules or {})
	-- [0] classifies optional arguments; [1..n] classify required arguments.
	local file_arg, import_args = { file_role }, { file_role, file_role }
	local text_arg, ascii_arg = { "text" }, { "ascii" }
	local ascii_pair, ascii_triple = { "ascii", "ascii" }, { "ascii", "ascii", "ascii" }
	local optional_ascii_arg = { [0] = "ascii", "ascii" }
	command_args = {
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
		["\\title"] = text_arg,
		["\\author"] = text_arg,
		["\\date"] = text_arg,
		["\\thanks"] = text_arg,
		["\\subtitle"] = text_arg,
		["\\institute"] = text_arg,
		["\\affiliation"] = text_arg,
		["\\dedication"] = text_arg,
		["\\subject"] = text_arg,
		["\\publishers"] = text_arg,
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
	for command, signature in pairs(opts.command_args or {}) do
		command_args[command] = vim.deepcopy(signature)
	end
	max_args = 0
	for _, roles in pairs(command_args) do
		max_args = math.max(max_args, #roles)
	end
	return M.in_text
end

return M
