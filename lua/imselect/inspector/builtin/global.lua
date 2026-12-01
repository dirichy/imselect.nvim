local M = {}
local util = require("imselect.inspector.util")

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
	comment_content = true,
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

---@param buffer integer
---@param context? Imselect.SyntaxContext
---@return boolean
function M.in_text(buffer, context)
	context = context or util.context(buffer)
	if not context.root then
		return true
	end
	local left = util.left_node(context)
	local rules = languages[context.language] or {}
	for node in util.nodes_at_cursor(context, left) do
		local kind = node:type()
		local text = rules[kind]
		if text == nil then
			text = common[kind]
		end
		if text ~= nil then
			return text
		end
	end
	return false
end

return M
