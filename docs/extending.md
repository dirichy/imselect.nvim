# Extending imselect / 扩展 imselect

## English

Input method control and editing-context classification are independent.

- A **driver** determines how to control the input method.
- An **inspector** determines when the current Insert-mode context should use ASCII or restore input.

### Custom inspectors

Built-in syntax detection, including LaTeX, is enabled by default. During setup,
pass an options table to configure a built-in language inspector, or a function to
replace it:

```lua
require("imselect").setup({
    inspectors = {
        global = function(bufnr, context)
            return context.language == "text"
        end,
        language = {
            latex = { filename_ascii = false },
        },
    },
})
```

An inspector receives the buffer number and returns `true` to restore the saved
input state, or `false` to select ASCII. Existing one-argument functions remain valid.
Language and global inspectors also receive an optional second argument containing
`language`, `root` (the active Tree-sitter root), `buffer`, `row` and `col` (zero-based
byte position). `root` is nil when parsing is unavailable; `language` can be nil for
an empty filetype. Buffer overrides run before parsing and receive only the buffer.
Inspectors are evaluated only in Insert mode, including completion submodes.

`require("imselect").set_inspector(fn, opts)` registers or replaces an inspector:

| `opts` | Scope |
| --- | --- |
| Omitted or `{}` | Global |
| `{ language = "latex" }` | Active Tree-sitter language |
| `{ language = { "markdown", "markdown_inline" } }` | Each listed language |
| `{ buffer = true }` or `{ buffer = 0 }` | Current buffer |
| `{ buffer = bufnr }` | Specified valid buffer |

`buffer` and `language` are mutually exclusive; `buffer = false` leaves buffer scope
unselected. Selection order is **buffer > language > global**; global defaults to built-in
syntax detection. LaTeX is registered in language scope by default, so a global
override does not replace it; use `inspectors.language.latex` to do so.
Only the selected inspector runs; `false` is not a fallback signal. Language names
are parser names, so `latex` covers both `tex` and `plaintex` buffers and LaTeX
injections. Markdown prose may be in a `markdown_inline` injection. An unregistered
injected language falls back to global, rather than its host language's inspector.

The host language comes from `vim.treesitter.language.get_lang(filetype)`; the built-in
`tex`/`plaintex` aliases use `latex` unless explicitly mapped to another language.
With a usable parser, the active injected tree determines the language instead.
Without one, host-language and global overrides can still run; built-in detection
preserves mode-only switching. No separate filetype-to-language table or alias cache
is maintained, so `vim.treesitter.language.register()` changes apply immediately.

Pass nil to remove an override. Setup and runtime registration use the same registry;
setup only replaces scopes explicitly supplied. Buffer overrides survive unload,
`:bdelete` and filetype changes, and are released on `BufWipeout`. Registration works
before or after setup; changes take effect on the next update, or immediately with
`require("imselect").update()` after initialization.

Migration: `setup({ inspector = fn })` remains supported with one warning per session;
use `setup({ inspectors = { global = fn } })` instead. If both are present, the new
global wins. Replace `set_inspector(fn, { filetype = ... })` with a `language` scope
using parser names (for example, `tex` becomes `latex`). The former `strategy`,
`strategy_provider`, `add_strategy` and misspelled `set_inspecter` APIs remain removed.

#### Built-in LaTeX inspector

The built-in LaTeX rules require a LaTeX Tree-sitter parser, without VimTeX or syntax
highlighting. File and directory paths use ASCII by default. To allow text input,
set `inspectors.language.latex = { filename_ascii = false }`, as above. This restores
the saved input method in paths even inside math; class and package identifiers
always stay ASCII. Setup updates the shared LaTeX module configuration; direct
`in_text` calls and injected LaTeX use the same options. It does not create separate
classifiers with different options.
An options table loads the built-in module matching the language name; currently
LaTeX provides such a module. Runtime `set_inspector` accepts only functions or nil;
removing a language override uses global. Removing a global override restores the
generic built-in global inspector; language registrations remain unchanged.
Unregistering a language does not reset that module's options, but global does not
select its classifier again.

Node classifications and command argument signatures can be customized:

```lua
require("imselect").setup({
    inspectors = {
        language = {
            latex = {
                node_rules = {
                    inline_formula = "inherit",
                    text_mode = "ascii",
                },
                command_args = {
                    ["\\mycommand"] = { "ascii", "text" },
                    ["\\myreference"] = { [0] = "text", "ascii" },
                },
            },
        },
    },
})
```

`node_rules` maps Tree-sitter node types to `"text"`, `"ascii"` or `"inherit"`.
Entries override the built-in node table; `"inherit"` cancels a node's default rule
and continues to its ancestors, without needing to express a nil table value.
Command arguments, key/value handling and environment body rules take precedence
at the same node; nested nodes still run first. Rules apply to the active LaTeX
tree, not an injected language selected by a different inspector.

`command_args` replaces the whole signature for each supplied command, preserving
other commands. Keys include the leading backslash. `[0]` describes optional
arguments and `[1..n]` describe required arguments, using the same three roles.
An argument with `"inherit"` skips its own default classification and continues
outward. Both maps are copied during setup; subsequent changes to the caller's
tables do not change the configured inspector.

The file's outer context defaults to ASCII if a parsed `\documentclass` appears
among the first eight non-comment named root children. Line and block comments
are skipped without consuming this allowance. Otherwise it defaults to prose.
Files with eight preceding non-comment nodes are deliberately treated as fragments.
Comments still have to be visited, so long comment headers add traversal cost.
No document-boundary scan or classification cache is needed.
This is a fallback: comments and known text
arguments still restore input, including `\title`, `\author` (also short names),
`\date`, `\thanks`, `\subtitle`, `\institute`, `\affiliation`, `\dedication`,
`\subject`, and `\publishers`. Existing nested math, reference and command-name
rules continue to apply. In `\hypersetup`, only `pdftitle`, `pdfauthor`,
`pdfsubject` and `pdfkeywords` values restore input; keys and other settings use
ASCII in a preamble.

At a macro's start, the insertion point belongs to its surrounding context.
Only alphabetic command names continue at the insertion point on the right. Single-character
control symbols such as `\%`, `\}` and `\\` end immediately; a trailing `*` also
ends the alphabetic name. The following insertion point uses its surrounding context.
A lone backslash still starts an ASCII command. The parser also treats `@` as part
of a command name.

Known command arguments use their declared role, while nested math, references and
command names still take precedence. The recognized families include:

| Arguments | Behavior |
| --- | --- |
| Text-font commands such as `\textrm`, `\textnormal`, `\textbf`, `\emph`, and `\mbox` | Prose, including inside math |
| `\ensuremath` content | ASCII, with explicit nested text still allowed |
| `\nameref`, glossary/acronym references, and declaration identifiers | ASCII |
| `\newacronym` short/long names and `\newtheorem` titles | Prose |
| `\num`, `\si`, `\qty`, `\SI`, spacing, length, counter and rule dimensions | ASCII |
| Basic `\parbox{width}{content}` | ASCII width, prose content |
| Color names/models/specifications | ASCII |
| `\textcolor` content | Inherit the surrounding prose or math context |
| `\colorbox` and `\fcolorbox` content | Prose |

Only arguments represented as children of their command are associated with these
signatures. Parsed optional arguments do not shift required-argument positions.
Forms split into unrelated sibling nodes, such as some bracketed command variants,
are not reconstructed.

A separate environment table describes body roles. `document` bodies use text,
overriding the file default. Nested math, references, commands and comments keep
their more specific rules. Unknown environments inherit the surrounding context.
Unclosed environments are recognized when the parser retains their begin node;
arbitrary malformed structure is not reconstructed. Environment arguments such as
`tabular` column specs and `tabularx` widths remain unsupported: the parser places
these outside `begin`, and the inspector does not reconstruct their association.

Keys and unrecognized key-value option values use ASCII, including braced dimensions
and booleans. Only these known prose values restore input, with or without braces:

| Owner | Keys |
| --- | --- |
| `\usepackage` / `\RequirePackage` loading `hyperref` | `pdftitle`, `pdfauthor`, `pdfsubject`, `pdfkeywords` |
| `\includegraphics` | `alt`, `actualtext` |

Nested commands, references and math follow their own context. The implementation
uses parsed key/value nodes and their owners, without a line-based lookback limit.
Unknown command arguments keep the surrounding prose or math context.

For ordinary editing states, the inspector also uses command and delimiter tokens
retained inside `ERROR` nodes: empty file/class arguments, empty hyperlink fields,
and the equals sign before a prose option value. It follows the local argument
structure, without scanning entire lines or treating every error as prose or code.
Comments, code environments and escaped command text retain their normal policy.
Other incomplete syntax still follows the parser's current tree.

`\hypersetup{...}` is parsed as an ordinary command argument, not key/value nodes.
The inspector scans its argument prefix to identify the current top-level key/value.
The four metadata keys above allow text; other keys and values use ASCII.

### Custom drivers

A driver module exports `setup(opts)` and returns either a state-based driver:

```lua
{
    ascii_state = "ascii",
    get_state = function(done)
        require("imselect.util").run({ "my-im", "get" }, done)
    end,
    set_state = function(state, done)
        require("imselect.util").run({ "my-im", "set", state }, function(_, err)
            done(err)
        end)
    end,
}
```

Here `my-im` is a placeholder command whose `get` prints a state string and `set`
accepts one; replace it and `ascii_state` with your input method commands.

Or a driver that manages temporary input states directly:

```lua
{
    temp_ascii = function() ... end,
    restore = function() ... end,
}
```

State-based drivers automatically receive the shared state restoration mechanism.
Call `done` exactly once, on Neovim's main loop; immediate completion is allowed.
A query returns its state through `done(state)` (including `false`); failures use
`done(nil, err)`. Setters use `done()` on success and `done(err)` on failure.
Do not return a state or throw operational errors. The driver needs no queue or saved state.
For external commands, `require("imselect.util").run(args, callback)` runs asynchronously,
trims stdout, reports errors through `callback(output, err)`, and schedules completion
on the main loop. Setters should forward only `err` to `done`.

The shared helper serializes complete query/save/switch and restore operations, retaining
only the latest pending intent. A restore requested during a query skips the obsolete
ASCII write. An already started write finishes before the next operation begins.
Repeated ASCII requests recheck manual changes; a successful restore clears saved state,
while the first failure reports an error, discards pending requests, and disables the
driver for the rest of the Neovim session. Later requests are ignored; restart Neovim
after fixing the input method service.
The command drivers (`fcitx`, `macism`, `im_select`) do not wait for child processes.
The native FFI drivers (`fcitx_dbus`, `fcitx_macos_direct`, `winime`) use the same callback
contract but still block inside their native calls. Scheduling a synchronous call would
not remove that blocking.

Migration: `get_state()` and `set_state(state)` are now callback-only. The optional
callback/synchronous overload of `util.run` has also been removed.

Built-in `neovide`, `kitty`, and `wsl_winime` drivers provide `temp_ascii`/`restore` directly. Neovide disables/re-enables IME input without saving the gate state; Kitty delegates temporary switching and restoration to its external controller. WSL delegates state ownership to a persistent PowerShell worker, including IME open status and conversion mode; its asynchronous transport serializes requests and keeps only the latest pending intent. The `fcitx`, `fcitx_dbus`, `fcitx_macos_direct`, `macism`, `im_select`, and `winime` drivers use the shared state restoration mechanism.

The Linux `fcitx_dbus` driver uses LuaJIT FFI and a private libdbus session connection.
When Neovim runs as root with a non-root `SUDO_UID`, it delegates to `fcitx` instead.
That driver prefixes commands with non-interactive `sudo -u '#<SUDO_UID>'` and
preserves the session bus address and runtime directory. This keeps D-Bus authentication
under the original user's identity without changing Neovim's credentials or adding a worker.
It calls Fcitx 5 Controller1 `State`/`Activate`/`Deactivate`, matching `fcitx5-remote`.
The driver owns connection cleanup and reconnects after a bus disconnect on the next call;
Fcitx restarts use the same well-known service name. Errors complete through the callback;
the underlying synchronous calls have a 1000 ms reply timeout. There is no event-loop
integration or state cache.

The experimental `fcitx_macos_direct` driver mirrors the macOS wrappers: Carbon checks for an input
source ID prefixed with `org.fcitx.inputmethod.Fcitx5.`, while libcurl sends empty
POST requests to `/remote/`, `/remote/c`, and `/remote/o`. It preserves the wrappers'
boolean active-state semantics, including reporting false when another system
source is selected. It does not select Fcitx as a system input source. The driver
owns its libcurl handle and callback, which are released together by the FFI
finalizer. Requests bypass proxy settings, validate HTTP status and state values,
and use a one-second total timeout. The request function has JIT disabled because
libcurl calls back into Lua. Beast currently disables HTTP keep-alive.

States may be booleans or strings, depending on the underlying input method API.

Direct drivers must reconcile manual input method changes on repeated ASCII requests, rather than simply ignoring requests when a saved state already exists.

See the [driver implementations](../lua/imselect/driver/) for examples.

## 简体中文

输入法控制与编辑上下文判断相互独立。

- **驱动（driver）** 决定如何控制输入法。
- **判断函数（inspector）** 决定当前 Insert 上下文应使用 ASCII，还是恢复输入法。

### 自定义 inspector

内置语法判断（包括 LaTeX）默认开启。Setup 中可用 opts 表配置内置语言 inspector，
也可传函数替换它：

```lua
require("imselect").setup({
    inspectors = {
        global = function(bufnr, context)
            return context.language == "text"
        end,
        language = {
            latex = { filename_ascii = false },
        },
    },
})
```

Inspector 接收 buffer 编号，返回 `true` 恢复保存的输入状态，返回 `false` 使用 ASCII。
已有的单参数函数仍可使用。语言和全局 inspector 还会收到可选的第二个参数，其中包含
`language`、`root`（当前 Tree-sitter 树根）、`buffer`、`row` 和 `col`（从零开始的字节位置）。
无法解析时 `root` 为 nil，空 filetype 的 `language` 也可能为 nil。
Buffer 覆盖在解析前运行，只接收 buffer 编号。Inspector 仅在 Insert 模式（含补全子模式）求值。

通过 `require("imselect").set_inspector(fn, opts)` 注册或替换：

| `opts` | 作用域 |
| --- | --- |
| 省略或 `{}` | 全局 |
| `{ language = "latex" }` | 光标处的 Tree-sitter 语言 |
| `{ language = { "markdown", "markdown_inline" } }` | 列出的每个语言 |
| `{ buffer = true }` 或 `{ buffer = 0 }` | 当前 buffer |
| `{ buffer = bufnr }` | 指定的有效 buffer |

`buffer` 与 `language` 互斥；`buffer = false` 表示不选择 buffer 作用域。
优先级为 **buffer > language > global**，global 默认就是内置通用语法判断。LaTeX 默认注册在 language 作用域，
因此 global 覆盖不会替换它；请用 `inspectors.language.latex` 覆盖。只调用选中的 inspector；
`false` 不表示继续回退。语言名使用 parser 名称，因此 `latex` 同时覆盖 `tex`、`plaintex`
缓冲区和 LaTeX 注入。Markdown 正文也可能属于 `markdown_inline` 注入。
未注册的注入语言使用 global，不继承宿主语言的 inspector。

宿主语言通过 `vim.treesitter.language.get_lang(filetype)` 获取；现有的 `tex`／`plaintex`
别名使用 `latex`，用户显式映射到其他语言时优先采用用户映射。有可用 parser 时，改用光标处
实际的注入树语言。没有 parser 时仍可选择宿主语言或全局覆盖；内置判断退回按模式切换。
不单独维护完整的 filetype 映射表，也不缓存别名，因此 `vim.treesitter.language.register()`
的修改立即生效。

传入 nil 移除覆盖。Setup 和运行时注册使用同一份注册表，setup 只替换显式提供的作用域。
Buffer 覆盖在卸载、`:bdelete` 和 filetype 改变后仍保留，在 `BufWipeout` 时释放。
可在 setup 前后注册，修改在下次更新时生效；初始化后可调用 `require("imselect").update()`
立即应用。

迁移：`setup({ inspector = fn })` 暂时兼容，每个会话只警告一次；改用
`setup({ inspectors = { global = fn } })`。两者同时提供时，新 global 优先。
将 `set_inspector(fn, { filetype = ... })` 改为 `language` 作用域，并使用 parser 名称，
例如 `tex` 改为 `latex`。原 `strategy`、`strategy_provider`、`add_strategy` 和拼写错误的
`set_inspecter` API 仍已移除。

#### 内置 LaTeX inspector

内置 LaTeX 规则需要 LaTeX Tree-sitter parser，不需要 VimTeX 或语法高亮。
文件名和目录默认使用 ASCII。需要中文输入时，按上方示例设置
`inspectors.language.latex = { filename_ascii = false }`。
设置后，文件路径即使位于数学环境中也会恢复保存的输入法；类名和宏包名始终使用 ASCII。
Setup 更新 LaTeX 模块的共享配置，直接调用 `in_text` 和 LaTeX 注入也使用同一份选项，
不生成不同配置的判断函数。Opts 表按语言名加载对应的内置模块，目前提供 LaTeX 模块。
运行时的 `set_inspector` 只接受函数或 nil；移除语言覆盖后使用 global，
移除 global 覆盖则恢复内置通用 global inspector，language 注册保持不变。
移除 language 不重置模块选项，但 global 不会重新选择该语言的分类函数。

可通过选项覆盖节点分类和命令参数签名：

```lua
require("imselect").setup({
    inspectors = {
        language = {
            latex = {
                node_rules = {
                    inline_formula = "inherit",
                    text_mode = "ascii",
                },
                command_args = {
                    ["\\mycommand"] = { "ascii", "text" },
                    ["\\myreference"] = { [0] = "text", "ascii" },
                },
            },
        },
    },
})
```

`node_rules` 按 Tree-sitter 节点类型覆盖内置节点表，值为 `"text"`、`"ascii"` 或 `"inherit"`。
其中 `"inherit"` 取消该节点的默认规则，继续查询祖先，不必尝试在配置表中传入 nil。
同一节点的命令参数、键值和环境正文规则优先于节点表，内层节点仍优先判断。
规则作用于选中的 LaTeX 树，不影响由其他 inspector 处理的注入语言。

`command_args` 按命令替换完整签名，其他命令保持默认；键名包含开头的反斜杠。
`[0]` 表示可选参数，`[1..n]` 表示必选参数，使用相同的三种分类。
参数的 `"inherit"` 跳过自身默认分类，继续查询外层。两张配置表均在 setup 时复制，
之后修改用户原表不影响已生效的 inspector。

文件外层默认值由 `\documentclass` 决定：检查前 8 个非注释具名根节点，行注释和块注释
不占名额；找到时默认 ASCII，否则默认文字。class 前已有 8 个非注释节点时会按片段处理，
这是有意保留的限制。跳过注释仍需遍历，长注释头仍会增加查找成本。
不再单独扫描 document 边界，也不维护分类缓存。
这是外层回退规则：注释和已知文字参数继续恢复输入法，包括 `\title`、`\author`（含短名）、
`\date`、`\thanks`、`\subtitle`、`\institute`、`\affiliation`、`\dedication`、
`\subject` 和 `\publishers`。其中嵌套的数学、引用键和命令名继续按已有规则使用 ASCII。
`\hypersetup` 的 `pdftitle`、`pdfauthor`、`pdfsubject`、`pdfkeywords` 值恢复输入法，
键名与其他设置在导言区使用 ASCII。

宏的左端开放：光标位于宏起点时，按外层语境判断。
只有字母命令名在右端插入点处可继续输入。`\%`、`\}`、`\\` 等单字符控制符号结束后，
立即按外层语境判断；尾随 `*` 同样结束字母命令名。单个反斜杠仍表示开始输入 ASCII 命令。
Parser 也将 `@` 视为命令名的一部分。

已知命令的参数按声明的用途分类，嵌套公式、引用和命令名仍优先判断。当前覆盖：

| 参数 | 行为 |
| --- | --- |
| `\textrm`、`\textnormal`、`\textbf`、`\emph`、`\mbox` 等正文样式命令 | 正文，数学环境中也可恢复输入法 |
| `\ensuremath` 内容 | ASCII，内部显式正文仍可恢复输入法 |
| `\nameref`、glossary／acronym 引用和声明中的标识符 | ASCII |
| `\newacronym` 的简称／全称、`\newtheorem` 的显示标题 | 正文 |
| `\num`、`\si`、`\qty`、`\SI`，以及间距、长度、计数器和标尺尺寸 | ASCII |
| 基本形式 `\parbox{width}{content}` | 宽度 ASCII，内容为正文 |
| 颜色名、模型和颜色值 | ASCII |
| `\textcolor` 的内容 | 继承外层正文或数学语境 |
| `\colorbox`、`\fcolorbox` 的内容 | 正文 |

只对作为命令子节点的参数应用签名；已解析的可选参数不改变必选参数序号。
部分带方括号形式被 parser 拆为无关的相邻节点，暂不重建其关联。
环境由独立表描述正文用途，`document` 正文使用 text，覆盖文件外层默认值。
内部公式、引用、命令和注释仍优先使用自身规则；未知环境继承外层语境。
未闭合环境在 parser 保留 begin 节点时也能识别，不重建任意错误结构。
`tabular` 列格式、`tabularx` 宽度等环境参数暂不支持：parser 将它们放在 begin 外，
inspector 目前不重建参数归属。

键名和未知键值选项的值默认使用 ASCII，包括花括号包住的尺寸和布尔值。
只有以下明确的正文值恢复输入法，是否使用花括号不影响分类：

| 所属命令 | Key |
| --- | --- |
| 加载 `hyperref` 的 `\usepackage` / `\RequirePackage` | `pdftitle`、`pdfauthor`、`pdfsubject`、`pdfkeywords` |
| `\includegraphics` | `alt`、`actualtext` |

嵌套命令、引用和数学公式遵循更内层的语境。实现使用解析出的键值节点及所属命令，
没有按行数限制的回查。未知命令的参数仍继承外层正文或数学语境。

对于正常输入中间态，inspector 会利用 `ERROR` 节点里仍保留的命令和括号 token，
补齐空文件／类名参数、空链接参数，以及正文选项刚输入等号时的判断。恢复依据是局部参数结构，
不扫描整行，也不将所有错误统一视为正文或代码。注释、代码环境和转义命令文字仍沿用原有策略。
其他未完成语法按 parser 当前的树判断。

`\hypersetup{...}` 被解析成普通命令参数，没有键值节点。Inspector 扫描参数到光标处的内容，
识别当前顶层键值；上表中的四个元数据键允许文字输入，其他键及其值使用 ASCII。

### 自定义驱动

驱动模块导出 `setup(opts)`，返回基于状态的驱动：

```lua
{
    ascii_state = "ascii",
    get_state = function(done)
        require("imselect.util").run({ "my-im", "get" }, done)
    end,
    set_state = function(state, done)
        require("imselect.util").run({ "my-im", "set", state }, function(_, err)
            done(err)
        end)
    end,
}
```

这里的 `my-im` 是示例命令，`get` 输出状态字符串，`set` 接收状态；
请替换为实际输入法命令及对应的 `ascii_state`。

或返回自行管理临时输入状态的驱动：

```lua
{
    temp_ascii = function() ... end,
    restore = function() ... end,
}
```

基于状态的驱动会自动接入公共状态恢复机制。
每次操作必须在 Neovim 主循环上调用一次 `done`，允许立即完成。
查询成功调用 `done(state)`（`false` 也是有效状态），失败调用 `done(nil, err)`；
设置成功调用 `done()`，失败调用 `done(err)`。不要返回状态或抛出操作错误。
驱动不需要排队或保存恢复状态。
外部命令可以使用 `require("imselect.util").run(args, callback)`：异步执行，
去除 stdout 首尾空白，通过 `callback(output, err)` 返回结果，并在主循环调度回调。
设置操作只需将 `err` 转交给 `done`。

公共恢复层串行执行完整的查询／保存／切换和恢复操作，执行期间只保留最新待处理意图。
查询期间收到恢复请求时跳过过期的 ASCII 写入；已开始的写入会先完成，再执行下一操作。
重复 ASCII 请求会重新检查手动选择；恢复成功后清除保存状态。第一次失败会报告错误、
丢弃待处理请求并停用驱动，后续请求会被忽略；修复输入法服务后需重启 Neovim。
命令型驱动（`fcitx`、`macism`、`im_select`）不等待子进程完成；
原生 FFI 驱动（`fcitx_dbus`、`fcitx_macos_direct`、`winime`）使用相同回调接口，
但底层原生调用仍会阻塞。通过调度执行同步调用不能消除这种阻塞。

迁移：`get_state()` 和 `set_state(state)` 现在必须传入完成回调；
`util.run` 原有的可选回调／同步重载也已移除。

内置的 `neovide`、`kitty` 和 `wsl_winime` 驱动直接提供 `temp_ascii`/`restore`。Neovide 关闭／重新允许 IME 输入，不保存开关状态；Kitty 将临时切换与恢复交给外部控制器。WSL 由常驻 PowerShell 进程保存 IME 开关和转换状态，异步传输串行处理请求，只保留最新的待处理意图。`fcitx`、`fcitx_dbus`、`fcitx_macos_direct`、`macism`、`im_select` 和 `winime` 驱动使用公共状态恢复机制。

以 root 身份运行且存在非 root 的 `SUDO_UID` 时，`fcitx_dbus` 复用 `fcitx` 驱动，
通过非交互的 `sudo -u '#<SUDO_UID>'` 以原用户身份执行命令，传递会话总线地址和
runtime 目录，不修改 Neovim 身份，也不引入常驻辅助进程。

Linux `fcitx_dbus` 驱动通过 LuaJIT FFI 复用私有 libdbus 会话连接，调用 Fcitx 5
Controller1 的 `State`／`Activate`／`Deactivate`，与 `fcitx5-remote` 语义一致。
连接由驱动清理；总线断开后会在下一次调用时尝试重连，操作失败则停用，Fcitx 重启通过固定服务名重新定位。
错误通过回调报告；底层同步调用等待回复的超时为 1000 ms，目前没有接入事件循环或缓存状态。

实验性 `fcitx_macos_direct` 驱动保留 macOS wrapper 的语义：Carbon 检查系统输入源 ID 是否以
`org.fcitx.inputmethod.Fcitx5.` 开头，libcurl 向 `/remote/`、`/remote/c`、
`/remote/o` 发送空 POST 请求。其他系统输入源被选中时返回 false；不会自行将
系统输入源切回 Fcitx。libcurl 句柄及回调归驱动所有，由同一个 FFI finalizer 释放。
请求绕过代理、验证 HTTP 状态和输入法状态，总超时为 1 秒。由于 libcurl 回调
会进入 Lua，请求函数关闭 JIT。Beast 当前关闭 HTTP keep-alive。

状态可以是布尔值或字符串，取决于底层输入法 API。

自行管理状态的驱动收到重复 ASCII 请求时，必须协调用户手动切换后的状态，不能仅因已有保存状态就忽略请求。

示例见[驱动实现](../lua/imselect/driver/)。
