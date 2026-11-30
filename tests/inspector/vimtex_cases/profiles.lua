-- One fixture can cover several parameter slots. Mark ASCII with ▏, prose
-- with ¦, and agreement with the built-in fallback with ◇. Prefix a group with ~
-- for a name family, or ! for a group that is absent at the sampled caret.
return {
	{
		packages = "amsmath,amsthm,array,beamer,chemformula,cleveref,csquotes,empheq,fixme,"
			.. "fontawesome5,geometry,glossaries-extra,hyperref,ieeetrantools,import,listings,luacode,mathtools,minted,"
			.. "pgfplots,pythontex,robust-externalize,sagetex,siunitx,tabularx,tcolorbox,todonotes,zref-clever",
		preamble = {
			[[\newtheorem{lemma}{Lemma}]],
			[[\newminted[pycode]{python}{}]],
			[[\lstset{language=Python}]],
			[[\newtcblisting{titlebox}[1]{listing only,title={#1}}]],
			[[\newtcblisting{stylebox}[1]{listing only,listing options={style=#1}}]],
			[[\NewDocumentCommand{\foobar}{O{}m}{#2}]],
			[[\newenvironment{notebox}[1][标题]{\par\textbf{#1}}{\par}]],
		},
		cases = vim.list_extend(
			dofile("tests/inspector/vimtex_cases/core.lua"),
			dofile("tests/inspector/vimtex_cases/packages.lua")
		),
	},
	{
		plain = true,
		packages = "biblatex,hyperref",
		cases = {
			{ [[\section{标¦题} \item[标¦签] \cite[前¦注]{ke▏y} $\text{公¦式}$]], "texPartArgTitle texItemLabel texRefOpt texRefArg texMathTextArg" },
			{ [[\href{ht▏tps://x}{文¦字} \cites[前¦注]{ke▏y}[后¦注]{alt▏key}]], "texHrefArgLink texHrefArgText texRefOpts texRefArgs texRefOpts texRefArgs" },
		},
	},
	{
		packages = "natbib",
		cases = {
			{ [[\citet[前¦注][后¦注]{ke▏y} \citep[前¦注][后¦注]{ke▏y}]], "texRefConcealedOpt1 texRefConcealedOpt2 texRefConcealedArg texRefConcealedPOpt1 texRefConcealedPOpt2 texRefConcealedPArg" },
		},
	},
}
