-- Complete scenario corpus; the built-in contract references a subset of these IDs.
---@type Imselect.InspectorSuite
return {
	filetype = "markdown",
	parser = "markdown",
	cases = {
		{
			id = "markdown.normal.before-inline-code-opener",
			name = "before inline code opener",
			category = "prose and boundaries",
			text = [==[text ▏`aa`]==],
			expected = true,
		},
		{
			id = "markdown.normal.before-inline-code-closer",
			name = "before inline code closer",
			category = "prose and boundaries",
			text = [==[text `aa▏`]==],
			expected = false,
		},
		{
			id = "markdown.normal.markdown-prose-is-text",
			name = "Markdown prose is text",
			category = "prose and boundaries",
			text = [[som▏e prose]],
			expected = true,
		},
		{
			id = "markdown.normal.markdown-inline-code-is-code",
			name = "Markdown inline code is code",
			category = "prose and boundaries",
			text = [[hello `va▏lue` world]],
			expected = false,
		},
		{
			id = "markdown.normal.injected-lua-is-code",
			name = "injected Lua is code",
			category = "injections",
			text = [[```lua
local ▏value = 1
```]],
			expected = false,
		},
		{
			id = "markdown.normal.injected-lua-comments-are-text",
			name = "injected Lua comments are text",
			category = "comments and code",
			text = [[```lua
-- h▏ello
```]],
			expected = true,
		},
		{
			id = "markdown.normal.fences-are-code-without-an-injected-parser",
			name = "fences are code without an injected parser",
			category = "injections",
			text = [[```unknown_language
some▏ code
```]],
			expected = false,
		},
		{
			id = "markdown.normal.heading-prose",
			name = "heading prose",
			category = "prose and boundaries",
			text = [[# 中文▏标题]],
			expected = true,
		},
		{
			id = "markdown.normal.list-item-prose",
			name = "list item prose",
			category = "prose and boundaries",
			text = [[- 中文▏内容]],
			expected = true,
		},
		{
			id = "markdown.normal.block-quote-prose",
			name = "block quote prose",
			category = "prose and boundaries",
			text = [[> 中文▏引用]],
			expected = true,
		},
		{
			id = "markdown.normal.emphasis-prose",
			name = "emphasis prose",
			category = "prose and boundaries",
			text = [[这是 **中文▏强调**]],
			expected = true,
		},
		{
			id = "markdown.normal.table-cell-prose",
			name = "table cell prose",
			category = "prose and boundaries",
			text = [[| 标题 | 内容 |
| --- | --- |
| a | 中文▏说明 |]],
			expected = true,
		},
		{
			id = "markdown.normal.task-list-prose",
			name = "task list prose",
			category = "prose and boundaries",
			text = [[- [ ] 中文▏任务]],
			expected = true,
		},
		{
			id = "markdown.normal.image-alternative-text",
			name = "image alternative text",
			category = "prose and boundaries",
			text = [[![中文▏说明](figure.png)]],
			expected = true,
		},
		{
			id = "markdown.normal.link-display-text",
			name = "link display text",
			category = "links",
			text = [[[中文▏说明](https://example.org)]],
			expected = true,
		},
		{
			id = "markdown.normal.link-destination-url",
			name = "link destination URL",
			category = "links",
			text = [[[说明](https://example.org/▏path)]],
			expected = false,
		},
		{
			id = "markdown.normal.image-filename",
			name = "image filename",
			category = "links",
			text = [[![说明](figure▏.png)]],
			expected = false,
		},
		{
			id = "markdown.normal.automatic-url",
			name = "automatic URL",
			category = "links",
			text = [[<https://example.org/▏path>]],
			expected = false,
		},
		{
			id = "markdown.normal.link-title",
			name = "link title",
			category = "links",
			text = [[[说明](https://example.org "中文▏标题")]],
			expected = true,
		},
		{
			id = "markdown.normal.inline-code-span",
			name = "inline code span",
			category = "comments and code",
			text = [[这是 `value▏` 的说明]],
			expected = false,
		},
		{
			id = "markdown.normal.after-inline-code",
			name = "after inline code",
			category = "comments and code",
			text = [[这是 `value`▏ 后文]],
			expected = true,
		},
		{
			id = "markdown.normal.double-backtick-code-span",
			name = "double-backtick code span",
			category = "comments and code",
			text = [[``a ` b▏``]],
			expected = false,
		},
		{
			id = "markdown.normal.unknown-fenced-code",
			name = "unknown fenced code",
			category = "comments and code",
			text = [[```unknown_language
code▏
```]],
			expected = false,
		},
		{
			id = "markdown.normal.fence-language-name",
			name = "fence language name",
			category = "comments and code",
			text = [[```lu▏a
local x = 1
```]],
			expected = false,
		},
		{
			id = "markdown.normal.inline-formula",
			name = "inline formula",
			category = "math",
			text = [[公式 $x+▏y$ 后文]],
			expected = false,
		},
		{
			id = "markdown.normal.displayed-formula",
			name = "displayed formula",
			category = "math",
			text = [[$$
x+▏y
$$]],
			expected = false,
		},
		{
			id = "markdown.normal.text-after-inline-formula",
			name = "text after inline formula",
			category = "math",
			text = [[公式 $x+y$▏ 后文]],
			expected = true,
		},
		{
			id = "markdown.unclosed.unfinished-inline-code",
			name = "unfinished inline code",
			category = "incomplete syntax",
			text = [[说明 `value▏]],
			expected = false,
		},
		{
			id = "markdown.unclosed.unfinished-link-target",
			name = "unfinished link target",
			category = "incomplete syntax",
			text = [[[说明](https://example.org/▏]],
			expected = false,
		},
		{
			id = "markdown.unclosed.unfinished-emphasis",
			name = "unfinished emphasis",
			category = "incomplete syntax",
			text = [[这是 **中文▏说明]],
			expected = true,
		},
		{
			id = "markdown.normal.lua-code-inside-a-fence",
			name = "Lua code inside a fence",
			category = "injections",
			text = [[```lua
local x = val▏ue
```]],
			expected = false,
			language = "lua",
		},
		{
			id = "markdown.normal.lua-string-inside-a-fence",
			name = "Lua string inside a fence",
			category = "injections",
			text = [[```lua
local s = "中文▏说明"
```]],
			expected = true,
			language = "lua",
		},
		{
			id = "markdown.normal.lua-comment-inside-a-fence",
			name = "Lua comment inside a fence",
			category = "injections",
			text = [[```lua
-- 中文▏说明
```]],
			expected = true,
		},
	},
}
