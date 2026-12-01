-- Promised behavior: IDs from the complete capability corpus.
---@type string[]
return {
	"lua.normal.identifiers-are-code",
	"lua.normal.string-content-is-text",
	"lua.normal.empty-string-insertion-is-text",
	"lua.normal.after-a-closing-quote-is-code",
	"lua.unclosed.unfinished-strings-remain-text",
	"lua.normal.comments-are-text",
	"lua.normal.typing-at-a-line-comment-s-end-extends-text",
	"lua.normal.new-line-comments-allow-text-immediately",
	"lua.normal.after-a-block-comment-is-code",
	"lua.normal.columns-are-utf-8-byte-offsets",
	"lua.normal.injected-vim-code-overrides-the-host-string",
	"lua.normal.injected-strings-restore-text",
}
