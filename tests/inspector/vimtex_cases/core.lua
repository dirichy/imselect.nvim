return {
	{ [[$\imselectmathfixture{x▏y}$]], "texMathCImselectmathfixtureArg" },
	{ [[\unknown[a¦b]{c¦d}]], "texOpt texArg" },
	{ [[{a¦b} $\unknown{x▏y}+{a▏b}$]], "texGroup texMathArg texMathGroup" },
	{ [[\author[短¦名]{作¦者} \title{标¦题} \footnote{注¦释}]], "texAuthorOpt texAuthorArg texTitleArg texFootnoteArg" },
	{ [[\section{标¦题} \item[标¦签] \ifdefined\foo\else{备¦用文字}\fi]], "texPartConcArgTitle texItemLabelConcealed texConditionalArg" },
	-- Stars carry no input policy of their own.
	{ [[\section*{标¦题} \unknown*{正¦文}]], "texPartConcArgTitle texGroup" },
	-- Character codes want ASCII, but VimTeX does not expose texCmdSpaceCodeChar here.
	{ "\\catcode`\\@=1◇1 \\@ifnextchar X▏", "!texCmdSpaceCodeChar texConditionalINCChar" },
	{ [[\newcommand{\fo▏o}[1▏][默¦认]{正¦文}]], "texNewcmdArgName texNewcmdOpt texNewcmdOpt texNewcmdArgBody" },
	{ [[\newenvironment{fo▏o}[1▏][默¦认]{开¦始}{结¦尾}]], "texNewenvArgName texNewenvOpt texNewenvOpt texNewenvArgBegin texNewenvArgEnd" },
	{ [[\def\fo▏o#1▏#2{正¦文} \let\fo▏o=\ba▏r]], "texDefArgName texDefParmPre texDefArgBody texLetArgName texLetArgBody" },
	{ [[\bibitem[标¦签]{ke▏y}]], "texBibitemOpt texBibitemArg" },
	{ [=[\begin{fig▏ure}[▏]\end{figure} \begin{table}[h▏t]\end{table}]=], "texEnvArgName texEnvOpt texEnvOpt" },
	{ [=[\begin{figure*}[t▏]¦\caption{标题}\end{figure*}]=], "texEnvOpt !texEnvOpt" },
	{ [[\begin{notebox}[短¦标题]正文\end{notebox}]], "texEnvOpt" },
	{ [[$\begin{foo▏bar}x$]], "texEnvMArgName" },
	{ [[\begin{equa▏tion}x\end{equation}]], "texMathEnvArgName" },
	{ [[\begin{tabular}[t▏]{*{1▏2}{l▏c}p{2▏em}@{字¦符}}]], "texTabularOpt texTabularMulti texTabularArg texTabularLength texTabularLength" },
	{ [[$\begin{array}{l▏c}x\end{array}$]], "texMathArrayArg" },
	{ [[\begin{minipage}[t▏][2▏em][c▏]{3▏em}]], "texMinipageOptPos texMinipageOptHeight texMinipageOptIPos texMinipageArgWidth" },
	{ [[\parbox[t▏][2▏em][c▏]{3▏em}{正¦文}]], "texParboxOptPos texParboxOptHeight texParboxOptIPos texParboxArgWidth texParboxArgContent" },
	{ [=[\newtheorem{le▏mma}[se▏ction]{引¦理}[ch▏apter]]=], "texNewthmArgName texNewthmOptCounter texNewthmArgPrinted texNewthmOptNumberby" },
	{ [[\begin{lemma}[标¦题]正文\end{lemma}]], "texTheoremEnvOpt" },
	{ [[\ensuremath{x▏+y} $\mathbf{A▏B}\mathit{a▏b}\mathbfit{x▏y}\mathrm{a▏b}$]], "texMathZoneEnsured texMathStyleBold texMathStyleItal texMathStyleBoth texMathStyleConcArg" },
	{ [[$x^{1▏2}_{1▏2}+\text{公¦式}$]], "texMathSuper texMathSub texMathTextConcArg" },
	{ [[\textbf{粗¦体}\textit{斜¦体}\textit{\textbf{混¦合}}\textrm{直¦立}]], "texStyleBold texStyleItal texStyleBoth texStyleArgConc" },
	{ [[\verb|字¦符|]], "texVerbZoneInline" },
	{ [[\ExplSyntaxOn
\foobar[op▏t]{ar▏g} {{ar▏g}}
\ExplSyntaxOff]], "texE3Opt texE3Arg texE3Group" },
	-- VimTeX gives dimensions and phantom contents the same concealed group.
	{ [[\hspace{2◇em} \phantom{2¦em} \phantom{{字¦符}}]], "texConcealedArg texConcealedArg texConcealedArgGroup" },
	{ [[% VimTeX: SynIgnore on
\unknown[a¦b]
% VimTeX: SynIgnore off]], "texBasicOpt" },

	-- All three rule dimensions want ASCII, but empty slots have only generic groups.
	{ [[\rule[◇]{◇}{◇}]], "texOpt texArg texArg" },

	-- Shared file groups need both owners: identifiers and ordinary paths.
	{ [[\documentclass[12▏pt]{art▏icle}]], "texFileOpt texFileArg" },
	{ [[\usepackage[pdftitle={测试▏标题}]{hyper▏ref}]], "texFilesOpt texFilesArg" },
	{ [[\input{文¦件.tex} \includeonly{章¦节}]], "texFileArg texFilesArg" },
	{ [[\import{章¦节/}{文¦件} \includegraphics[width={2▏cm}]{图¦片.pdf}]], "texImportFileArg texFileArg texFileOpt texFileArg" },
}
