local M = {}

-- Content nodes extend at the insertion point; closing tokens are separate leaves.
M.extendable_nodes = { comment_content = true, line_comment = true, comment = true }

-- Nearest classified ancestor wins; interpolation can override a surrounding string.
local common = {
	string = true,
	string_content = true,
	string_literal = true,
	string_fragment = true,
	raw_string_literal = true,
	interpreted_string_literal = true,
	template_string = true,
	char_literal = true,
	character_literal = true,
	comment = true,
	line_comment = true,
	block_comment = true,
	multiline_comment = true,
	doc_comment = true,
	documentation_comment = true,
	interpolation = false,
	template_substitution = false,
	interpolated_expression = false,
	command_substitution = false,
}
local languages = {
	comment = { source = true },
	luadoc = { document = true },
	jsdoc = { document = true },
	markdown = { document = true, fenced_code_block = false, indented_code_block = false, code_fence_content = false },
	markdown_inline = { inline = true, code_span = false, latex_block = false },
	html = { text = true, quoted_attribute_value = true },
	vue = { text = true, quoted_attribute_value = true },
}

---@param node? TSNode
---@param language string
---@return boolean
local function in_text(node, language)
	local rules = languages[language] or {}
	while node do
		local kind = node:type()

		local text = rules[kind]
		if text == nil then
			text = common[kind]
		end
		if text ~= nil then
			return text
		end
		node = node:parent()
	end
	return false
end

---@class Imselect.SyntaxContext
---@field language? string Active injected language, or the host language without a usable parser.
---@field root? TSNode Root of the active syntax tree; nil when parsing is unavailable.
---@field buffer integer
---@field row integer Zero-based row.
---@field col integer Zero-based byte column.

--- Parse once and resolve the language at the insertion point.
---@param buffer integer
---@return Imselect.SyntaxContext
function M.context(buffer)
	local language = vim.treesitter.language.get_lang(vim.bo[buffer].filetype)
	-- Neovim does not register these aliases by default; respect explicit user mappings.
	if language == "tex" or language == "plaintex" then
		language = "latex"
	end
	local cursor = vim.api.nvim_win_get_cursor(0)
	local row, col = cursor[1] - 1, cursor[2]
	local context = { language = language, buffer = buffer, row = row, col = col }
	local ok, parser = pcall(vim.treesitter.get_parser, buffer, language)
	if not ok or not parser or not pcall(parser.parse, parser, { row, row + 1 }) then
		return context
	end
	local range = { row, col, row, col }
	local language_tree = parser:language_for_range(range)
	context.language = language_tree:lang()
	local tree = language_tree:tree_for_range(range)
	context.root = tree and tree:root() or nil
	return context
end

--- Classify a parsed context; unavailable parsers preserve mode-only switching.
---@param buffer integer
---@param context? Imselect.SyntaxContext
---@return boolean
function M.in_text(buffer, context)
	context = context or M.context(buffer)
	local root = context.root
	if not root then
		return true
	end
	local row, col = context.row, context.col
	local node
	local left = col > 0 and root:descendant_for_range(row, col - 1, row, col - 1) or nil
	if left and M.extendable_nodes[left:type()] then
		node = left
	else
		node = root:named_descendant_for_range(row, col, row, col)
	end
	return in_text(node, context.language or "")
end

return M
