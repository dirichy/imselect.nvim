local M = {}

-- true: [start, end], false: (start, end), nil: [start, end).
M.node_boundaries = {
	comment_content = true,
	line_comment = true,
	ERROR = true,
	string = false,
	string_literal = false,
	raw_string_literal = false,
	interpreted_string_literal = false,
	template_string = false,
	char_literal = false,
	character_literal = false,
	quoted_attribute_value = false,
	code_span = false,
	block_comment = false,
	multiline_comment = false,
}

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

-- Some parsers use the same comment type for both line and block comments.
local function comment_boundary(node, context)
	local ending = node:field("end")[1]
	if ending and not ending:missing() then
		return false
	end
	if node:child_count() == 0 then
		local row, col = node:start()
		local line = vim.api.nvim_buf_get_lines(context.buffer, row, row + 1, false)[1] or ""
		local prefix = line:sub(col + 1, col + 2)
		if prefix == "/*" or prefix == "<!" then
			return false
		end
	end
	return true
end

--- Find the smallest node covering the byte immediately before insertion.
---@param context Imselect.SyntaxContext
---@return TSNode?
function M.left_node(context)
	local root = assert(context.root)
	local row, col = context.row, context.col
	if col > 0 then
		return root:descendant_for_range(row, col - 1, row, col)
	elseif row > 0 then
		local line = vim.api.nvim_buf_get_lines(context.buffer, row - 1, row, false)[1] or ""
		return root:descendant_for_range(row - 1, #line, row, 0)
	end
end

--- Visit eligible nodes on both sides, then their shared ancestors once.
---@param context Imselect.SyntaxContext
---@param left? TSNode Smallest node immediately before the insertion point.
---@param boundary? fun(node:TSNode, context:Imselect.SyntaxContext, at_start:boolean):boolean?
---@return fun():TSNode?, TSNode?
function M.nodes_at_cursor(context, left, boundary)
	local root = assert(context.root)
	local row, col = context.row, context.col
	local right = root:descendant_for_range(row, col, row, col + 1)
	local left_child, right_child
	return function()
		while true do
			local node, child
			if left then
				local end_row, end_col = left:end_()
				if left == right then
					node, child = left, right_child or left_child
					left_child, left = left, left:parent()
					right, right_child = nil, nil
				elseif left == root or end_row > row or end_row == row and end_col > col then
					-- Left now spans the insertion point; finish the right branch first.
					if right and right ~= left then
						node, child = right, right_child
						right_child, right = right, right:parent()
					else
						node, child = left, right_child or left_child
						left_child, left = left, left:parent()
						right, right_child = nil, nil
					end
				else
					node, child = left, left_child
					left_child, left = left, left:parent()
				end
			else
				if not right then
					return
				end
				node, child = right, right_child
				right_child, right = right, right:parent()
			end
			-- The tree root supplies ambient context, including an EOF insertion.
			if node == root then
				return node, child
			end
			local start_row, start_col, end_row, end_col = node:range()
			local closed
			if row == start_row and col == start_col or row == end_row and col == end_col then
				local kind = node:type()
				closed = M.node_boundaries[kind]
				if closed == nil and boundary then
					closed = boundary(node, context, row == start_row and col == start_col)
				end
				if closed == nil and kind == "comment" then
					closed = comment_boundary(node, context)
				end
			end
			local after_start = row > start_row
				or row == start_row and (col > start_col or col == start_col and closed ~= false)
			local before_end = row < end_row or row == end_row and (col < end_col or col == end_col and closed == true)
			if after_start and before_end then
				return node, child
			end
		end
	end
end

return M
