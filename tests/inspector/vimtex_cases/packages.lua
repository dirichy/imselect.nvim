return {
	{ [[\numberwithin{equ▏ation}{sec▏tion} \subjclass[20▏20]{11▏A05}]], "texNumberWithinArg1 texNumberWithinArg2 texSubjClassOpt texSubjClassArg" },
	{ [[\operatorname{si▏n} \DeclareMathOperator{\co▏f}{▏}]], "texOpnameArg texDeclmathoperArgName texDeclmathoperArgBody" },
	{ [[\begin{equation}x\tag{标¦签}\end{equation} \eqref{ke▏y}]], "texMathTagArg texRefEqConcealedArg" },
	{ [[$\operatorname{si▏n}$]], "texMathConcealedArg" },
	{ [[\begin{proof}[证¦明]正文\end{proof} \theoremstyle{pla▏in}]], "texProofEnvOpt texThmStyleArg" },
	{ [[\newcolumntype{X▏}[1▏]{l▏c} \newcolumntype\fo▏o{l}]], "texNewcolumnArgName texNewcolumnOpt texNewcolumnArg texCmdNewcolumnName" },
	{ [[\begin{tabular}{>{\unknown[op▏t]{ar▏g}}l<{字▏符}}]], "texTabularCmdOpt texTabularCmdArg texTabularPostPreArg" },
	{ [[\only<1▏-3>{正文}]], "texBeamerOpt" },
	{ [[\ch[op▏t]{H▏2O "文¦字"}]], "texCHOpt texCHArg texCHText" },
	{ [[\crefrange{a▏b}{c▏d} \label[fig▏ure]{ke▏y}]], "texCRefRangeArg texCRefArg texCRefOpt texRefArg" },
	{ [[\crefname{fig▏ure}{图¦片}{图¦片们}]], "texCRNameArgType texCRNameArgSingular texCRNameArgPlural" },
	{ [[\foreigntextcquote{eng▏lish}{key}{text} \hybridblockcquote{▏}{key}{text}]], "texQuoteArg texQuoteArg" },
	{ [[\begin{empheq}[box=\fbox]{ali▏gn}x\end{empheq}]], "texMathZoneEnv" },
	{ [[\fixme{注¦释} \faIcon[reg▏ular]{ad▏dress-book} \geometry{left=2▏cm}]], "texFixmeArg texFontawesomeOpt texFontawesomeArg texGeometryArg" },
	{ [[\gls{ke▏y} \acrfull{ke▏y} \newacronym[sort=ke▏y]{i▏d}{简¦称}{全¦称}]], "texGlsArg texAcrArgLabel texNewAcrOpt texNewAcrArgLabel texNewAcrArgAbbr texNewAcrArgLong" },
	{ [[\url{ht▏tps://x} \href{https://x/{a▏b}}{文¦字}]], "texUrlArg texHrefLinkGroup texHrefArgTextC" },
	{ [[\href{ht▏tps://x}{文字} \hyperref[ke▏y]{文¦字} \texorpdfstring{正¦文}{书¦签}]], "texHrefArgLinkC texHyperrefLink texHyperrefText texTOPSArgTex texTOPSArgPdf" },
	{ [[\begin{IEEEeqnarray}[▏]{l▏c}x\end{IEEEeqnarray}]], "texMathEnvIEEEOpt texMathEnvIEEEArg" },
	{ [[\lstset{language=Pyt▏hon}
\begin{lstlisting}[language=Pyt▏hon]
a\}▏b
a\]▏{b}
\end{lstlisting}
正¦文]], "texLstsetArg texLstOpt ~texLstZone ~texLstZone !~texLstZone" },
	{ [[\lstinline[language=Pyt▏hon]|a▏b| \lstinline{a▏b}]], "texLstInlineOpt ~texLstZoneInline ~texLstZoneInline" },
	{ [[\directlua{pri▏nt("文字")} \py{pri▏nt("文字")} \sage{pri▏nt("文字")}]], "texLuaArg texPythontexArg texSagetexArg" },
	{ [[$\begin{pmatrix*}[r▏]x\end{pmatrix*}+\begin{multlined}[t▏][2▏em]x\end{multlined}$]], "texMathToolsOptPos1 texMathToolsOptPos2 texMathToolsOptWidth" },
	{ [[\newminted[py▏code]{pyt▏hon}{linenos=tr▏ue} \newminted{pyt▏hon}{linenos}]], "texNewmintOpt texNewmintArgY texNewmintArgOpts texNewmintArgX" },
	{ [[\begin{minted}[lineno▏s]{pyt▏hon}
a\}▏b
\end{minted}
\begin{pycode*}{lineno▏s}
pass
\end{pycode*}]], "texMintedEnvOpt texMintedEnvArg texMintedZonePython texMintedEnvArgOpt" },
	{ [[\mintinline[lineno▏s]{pyt▏hon}{a▏b} \mintinline{unknown▏lang}|a▏b|]], "texMintedOpt texMintedArgPython texMintedZoneInlinePython texMintedArg texMintedZoneInline" },
	-- Leaving a brace-delimited code argument restores the surrounding prose.
	{ [[\mintinline{python}{pass}¦后文]], "!texMintedZoneInlinePython" },
	{ [[\nameref{ke▏y}]], "texRefArg" },
	-- The star interrupts VimTeX's link from the command to the reference key group.
	{ [[\nameref*{ke◇y}]], "!texRefArg" },
	{ [[\begin{tikzpicture}
\begin{axis}[scale=1▏.2]
\addplot[color=re▏d]{x▏^2};
\addplot table[x=co▏l]{data.txt};
\addplot table {data▏.txt};
\addplot coordinates {(1,2▏)};
\addplot gnuplot {x▏^2} node[abo▏ve] {text};
\end{axis}
\end{tikzpicture}
\tikzset{scale=1▏.2}]], "texTikzOpt texPgfAddplotOpt texPgfFunc texPgfTableOpt texPgfTableArg texPgfCoordinates texPgfGnuplotArg texTikzNodeOpt texTikzsetArg" },
	-- The table options are recognized, but VimTeX loses the following data argument.
	{ [[\begin{axis}
\addplot table[x=col]{data◇.txt};
\end{axis}]], "!texPgfTableArg" },
	{ [[\begin{CacheMeCode}{pyt▏hon}
print(1)
\end{CacheMeCode}]], "texRobExtEnvArg" },
	-- The non-verbatim environment does not expose the preset boundary.
	{ [[\begin{CacheMe}{la◇tex}
正文
\end{CacheMe}]], "!texRobExtEnvArg" },
	-- Options after the preset are outside the dedicated option group.
	{ [[\begin{CacheMe}{tikzpicture}[base◇line=(A.base)]
\node (A) {正文};
\end{CacheMe}]], "!texRobExtEnvOpt" },
	{ [[\sageplot[width=2▏cm]{plot(x)}]], "texSagetexOpt" },
	{ [[\num[round-precision=1▏]{1▏2} \numrange[op▏t]{1▏2}{3▏4}¦]], "texSIOptN texSIArgNum texSIOptNN texSIArgNumN texGroup !texSIArgNumN" },
	{ [[\numrange{1}{▏} \num{1}{非¦参数}]], "texGroup texGroup" },
	-- The first argument identifies the second across whitespace and comments.
	-- The gap before that argument and a third group are ordinary prose.
	{ [[\numrange{1} ¦% keep this comment
{▏2}{正¦文}]], "!texSIArgNumN texGroup texGroup" },
	{ [[\qty[op▏t]{1▏2}{\met▏re} \qtyrange[op▏t]{1▏2}{3▏4}{\met▏re} \unit[op▏t]{\met▏re}]], "texSIOptNU texSIArgNumU texSIArgUnit texSIOptNNU texSIArgNumNU texSIArgNumU texSIArgUnit texSIOptU texSIArgUnit" },
	{ [[\begin{tabularx}{2▏em}[t▏]{l▏X}]], "texTabularxWidth texTabularxOpt texTabularxPreamble" },
	{ [[\begin{titlebox}{标¦题}
text
\end{titlebox}
\begin{stylebox}{dem¦o}
text
\end{stylebox}]], "texTCBEnvArg texTCBEnvArg" },
	{ [[\todo[color=re▏d]{注¦释} \zlabel{ke▏y} \zcref{key▏}]], "texTodoOpt texTodoArg texRefArg texZRefArg" },
}
