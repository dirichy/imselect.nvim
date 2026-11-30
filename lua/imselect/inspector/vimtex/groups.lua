---@alias Imselect.VimtexRole boolean|"file"|"options"|"inherit"|"builtin"

-- Booleans match the inspector contract: true restores input, false selects ASCII.
local roles = {
	-- Reference keys, citation notes and bibliography entries.
	-- VimTeX uses separate groups for concealed delimiters and citation variants.
	texRefArg = false,
	texRefArgs = false,
	texRefConcealedArg = false,
	texRefConcealedPArg = false,
	texCRefArg = false,
	texRefOpt = true,
	texRefOpts = true,
	texRefConcealedOpt1 = true,
	texRefConcealedOpt2 = true,
	texRefConcealedPOpt1 = true,
	texRefConcealedPOpt2 = true,
	texBibitemArg = false,
	texBibitemOpt = true,

	-- Link targets use ASCII. Display text and PDF bookmarks can contain prose.
	texHrefArgLink = false,
	texHrefArgLinkC = false,
	texUrlArg = false,
	texHyperrefLink = false,
	texHrefArgText = true,
	texHrefArgTextC = true,
	texHyperrefText = true,
	texTOPSArgPdf = true,
	texTOPSArgTex = true,

	-- Prose fields and explicit text within mathematics.
	texAuthorArg = true,
	texFootnoteArg = true,
	texMathTag = true,
	texPartArgTitle = true,
	texPartConcArgTitle = true,
	texTitleArg = true,
	texTodoArg = true,

	-- Identifiers and the separate text fields used to display their names.
	texAcrArgLabel = false,
	texGlsArg = false,
	texNewAcrArgAbbr = true,
	texNewAcrArgLabel = false,
	texNewAcrArgLong = true,
	texEnvArgName = false,
	texEnvMArgName = false,
	texMathEnvArgName = false,
	texNewcmdArgName = false,
	texNewenvArgName = false,
	texNewthmArgName = false,
	texNewthmArgPrinted = true,
	texNewthmOptCounter = false,
	texNewthmOptNumberby = false,

	-- Dimensions, placement codes, column specs, numbers and units.
	texMinipageArgWidth = false,
	texMinipageOptHeight = false,
	texMinipageOptIPos = false,
	texMinipageOptPos = false,
	texParboxArgContent = true,
	texParboxArgWidth = false,
	texParboxOptHeight = false,
	texParboxOptIPos = false,
	texParboxOptPos = false,
	texSIArgNum = false,
	texSIArgNumN = false,
	texSIArgNumNU = false,
	texSIArgNumU = false,
	texSIArgUnit = false,
	texTabularArg = false,
	texTabularxPreamble = false,
	texTabularxWidth = false,
	texMintedEnvArg = false,

	-- These groups establish the range of a key-value list.
	texFileOpt = "options",
	texFilesOpt = "options",

	-- Generic groups and paths inherit a surrounding role when there is one.
	texArg = "inherit",
	texConcealedArg = "inherit",
	texConcealedArgGroup = "inherit",
	texGroup = "inherit",
	texImportFileArg = "inherit",
	texOpt = "inherit",
}

-- File groups describe a shared argument shape. The owner distinguishes
-- package and class identifiers from ordinary paths.
local file_owners = {
	texFileArg = "texCmdClass",
	texFilesArg = "texCmdPackage",
}

---@param name string
---@return Imselect.VimtexRole?
---@return string? owner
return function(name)
	local role = roles[name]
	if role ~= nil then
		return role
	end
	local owner = file_owners[name]
	if owner then
		return "file", owner
	end

	-- VimTeX generates several math-zone and language-specific minted groups.
	-- Keep the built-in policy for the contents of inline code.
	if name:find("^texMintedArg") then
		return false
	elseif name:find("^texMathText") then
		return true
	elseif name:find("^texMathZone") then
		return false
	elseif name:find("^texMintedZoneInline") then
		return "builtin"
	end
end
