# 输入法状态设计 / Input method state design

本文记录已实现的模式与上下文协调，以及它与尚未实现的外部带 ID 请求的关系。

This document records the implemented mode/context coordination and its relationship
to external requests with IDs, which are not implemented here.

## 为什么延后处理 / Why defer handling

自动判断可能出错。如果用户手动选择了输入法，每次输入都重新执行自动判断的
结果，就会不断把用户切回错误状态。另一方面，每次光标移动都进行完整的语法
判断和输入法状态查询也有成本。因此，手动选择需要在当前上下文中得到保留，
判断和执行应在需要重新应用规则的边界进行，而不是逐次输入、逐次移动都强制同步。
这里是设计动机，不是性能测量结论，也不表示当前实现已经避免了所有逐次判断。

Automatic classification can be wrong. Reapplying its result on every input would
repeatedly undo the user's manual correction. Full syntax classification and input
method queries on every cursor movement also have a cost. Manual choices should
therefore survive within the current context, with rules reapplied at the relevant
boundaries rather than forced on every input or movement. These are design motives,
not benchmark results or a claim that the implementation already avoids all such checks.

## 两个逻辑步骤 / Two logical steps

延后处理在语义上仍然包含两个步骤：

1. 处理用户手动切换与光标移动：结合实际输入法、用户选择和光标上下文，确定
   当前编辑上下文的输入意图，避免在同一上下文中反复覆盖用户手动选择。
2. 处理模式切换：在模式边界应用目标模式的要求，例如进入 Normal 时要求 ASCII。
   前一步允许的手动中文，不会因此取消 Normal 的 ASCII 要求。

实现可以把这两个步骤合并为一次处理，但结果必须与依次处理两步等价。
这不要求实际切换两次输入法；可以只执行最终需要的操作。不能仅比较前后策略
返回值是否相同，就省略模式边界的处理。

Deferred handling still has two logical steps:

1. Handle manual changes and cursor movement: reconcile the actual input method,
   the user's choice and cursor context to determine the editing context's input
   intent, preserving manual corrections within that context.
2. Handle mode changes: apply the target mode's requirements at the boundary.
   For example, entering Normal requires ASCII even if the previous step allowed
   a manual choice of Chinese input.

An implementation may combine these steps, provided the result is equivalent to
processing both in order. It need not physically switch the input method twice;
only the final operation may be needed. Equal policy results before and after a
transition are insufficient grounds for skipping the mode boundary.

例如，代码块中 Insert 和 Normal 的自动判断都要求 ASCII。用户在 Insert 手动
切成中文后按 Esc，虽然自动判断仍是 ASCII，实际输入法却已经改变。进入 Normal
必须重新落实 ASCII 要求。仅按策略结果去重会漏掉这次切换，不能视为延后处理
的预期行为。

For example, both Insert in a code block and Normal select ASCII automatically.
If the user manually selects Chinese in Insert and presses Escape, the automatic
decision remains ASCII but the actual input method has changed. Entering Normal
must reassert ASCII. Deduplicating solely by the policy result misses this change;
that is not the intended behavior of deferred handling.

## 模式与总要求缓存 / Cached mode and combined requirements

主流程分别保存模式是否要求 ASCII，以及合并后的总要求。Insert 的模式本身不
要求 ASCII，改由当前缓冲区选中的 inspector 判断光标上下文；搜索允许恢复；其余模式
要求 ASCII。按 buffer、language、global 顺序选择 inspector，
global 的初始值就是内置语法判断。每次只调用一个 inspector，且只在 Insert 中求值。

Insert 包含 `ic`（补全）和 `ix`（CTRL-X）等子模式，按 mode 的 `i` 前缀识别。
这些子模式仍使用光标上下文要求，彼此切换不会激活模式的 ASCII 要求；否则每次
输入触发补全时都会错误地覆盖手动选择。

总要求变化时协调输入法；总要求不变、但模式从不要求 ASCII 变为要求 ASCII
时，也重新协调。其余相同结果继续去重。语义上是两个要求来源，实现上只是两个
缓存，对外仍为同一个 Neovim 控制者，不引入请求集合。

协调时沿用驱动的手切处理路径，不绕过它直接切换系统状态。Kitty 继续发送原有
请求，由 watcher 的 `sync_user_change()` 先同步手切状态再应用要求。通用状态
驱动的重复 ASCII 请求会查询实际状态：若仍是 ASCII，保留原恢复缓存；若已手切
为非 ASCII，更新恢复缓存后临时切回 ASCII。这里不监听每次系统输入法切换。
恢复前同样查询实际状态：已有非 ASCII 输入时保留用户当前选择，不用旧缓存覆盖；
仍为 ASCII 时才写回保存的状态。查询或写入失败时报告一次错误，丢弃待处理请求，并停用驱动直到 Neovim 重启。

The core caches whether the mode requires ASCII separately from the combined
requirement. Insert delegates cursor classification to the first registered inspector
in buffer, language, global order; global initially uses built-in syntax detection.
Search permits restoration; other modes require ASCII. Only one inspector runs,
and only in Insert mode.

Insert includes completion submodes such as `ic` and `ix` (CTRL-X), identified by
the `i` prefix. They continue to use the cursor context requirement. Transitions
between them do not activate the mode's ASCII requirement; otherwise completion
triggered by typing would incorrectly override manual input choices.

Input is reconciled when the combined requirement changes, or when the mode starts
requiring ASCII despite an unchanged combined result. Other equal results remain
deduplicated. These are two logical sources represented by two caches, with one
external Neovim controller and no request set.

Reconciliation follows the driver's manual-change handling instead of bypassing it.
Kitty keeps its existing messages; the watcher runs `sync_user_change()` before
applying the requirement. Repeated ASCII requests to state-based drivers query the
actual state: ASCII preserves the existing restoration cache; a manual non-ASCII
choice updates that cache before temporarily selecting ASCII again. This does not
listen to every system input-method change.
Restoration also queries the actual state first: a current non-ASCII choice is
preserved instead of being overwritten by the old cache. Only an ASCII state
needs the saved state written back. A failed query or write reports one error, discards pending requests, and disables the driver until Neovim restarts.

## 语法分类 / Syntax classification

默认 inspector 根据 Tree-sitter 节点类型判断插入点。未识别的节点继承最近的已分类祖先；
没有匹配分类时使用 ASCII。注入语言分别使用对应的分类规则。未完成语法的结果取决于
parser 当前生成的树。缺少可用 parser 或解析失败时，退回仅按模式切换。

The default inspector classifies the insertion point by Tree-sitter node type.
Unrecognized nodes inherit the nearest classified ancestor; with no match, they
use ASCII. Injected languages use their own classification rules. Incomplete syntax
follows the parser's current tree. Unavailable parsers or parse failures fall back
to mode-aware switching.

通用解析、注入树选择和边界遍历见 [inspector/util.lua](../lua/imselect/inspector/util.lua)，
默认 global 策略见 [inspector/builtin/global.lua](../lua/imselect/inspector/builtin/global.lua)，LaTeX 规则和参数分类见
[inspector/builtin/latex.lua](../lua/imselect/inspector/builtin/latex.lua)。公共入口每次只解析一次，语言 inspector
复用已取得的上下文。内置通用语法判断是 global 的初始值；LaTeX 是默认 language 条目。
外层 `setup` 复制 language 配置，将 opts 表替换成对应内置模块 `setup(opts)` 返回的 inspector，
函数条目直接使用，不加载相应内置模块。默认 language 配置包含 `latex = {}`。
模块加载时不自行初始化，内层 `setup` 根据选项构建共享规则，`in_text` 直接查表。
移除 language 条目后使用 global，不会通过 global 重新加载或选择语言 inspector。

See [inspector/util.lua](../lua/imselect/inspector/util.lua) for shared parsing, injection
selection and boundary traversal, [inspector/builtin/global.lua](../lua/imselect/inspector/builtin/global.lua)
for the default global inspector, and [inspector/builtin/latex.lua](../lua/imselect/inspector/builtin/latex.lua)
for LaTeX rules. Built-in generic classification is the initial global inspector;
LaTeX is a default language entry. The outer `setup` copies language configuration,
replaces options tables with the inspector returned by each built-in module's
`setup(opts)`. Function entries are used directly without loading the corresponding
built-in. Default language configuration includes `latex = {}`. Module loading does
not initialize rules; the inner `setup` builds shared rules for `in_text` to read.
Removing a language entry selects global, which never reloads or dispatches to a
language inspector.

插入点位于字符之间。`util.node_boundaries` 描述节点区间：`true` 为双闭 `[start, end]`，
`false` 为双开 `(start, end)`，未指定为左闭右开 `[start, end)`。从插入点左右两侧分别向上遍历，
左侧显式右闭优先于右侧默认左闭；到达共同祖先后只遍历一次。每个节点按自己的边界决定是否参与分类，
根节点提供文件外层语境。字符串和行内代码等成对结构使用双开边界，内容节点可单独延续。
LaTeX 宏左端开放，字母命令名右端可延续，控制符号和星号结束命令名；同名行／块注释根据实际结构判断边界。

Insertion points lie between characters. `util.node_boundaries` describes node
intervals: `true` means `[start, end]`, `false` means `(start, end)`, and an absent
entry means `[start, end)`. Traversal walks both sides upward, preferring an
explicitly closed right edge on the left over the default closed left edge on the
right. Shared ancestors are visited once. Each node's boundaries determine whether
its classifier applies; the root supplies ambient file context. Paired strings and
inline code use open outer boundaries while content nodes can extend independently.
LaTeX macros have open left edges; control words can extend on the right, whereas
control symbols and trailing stars end the name. Parsers that share a comment type
between line and block comments require a structural boundary decision.

global 和 LaTeX 策略各自提供独立的 inspector 函数，仅共用 util 的解析与双侧遍历工具。
注册表按 buffer、language、global 的优先级选择一个函数，不经过其他策略转发。
LaTeX 的参数、环境、错误恢复与特殊边界留在其模块内。

The global and LaTeX inspectors are independent functions sharing only util parsing
and two-sided traversal tools. The registry selects one function by buffer, language,
then global priority; inspectors do not delegate classification to each other. LaTeX
argument, environment, error-recovery and special boundary rules stay in its module.

LaTeX 的 `node_rules` 将节点类型映射为 `text`、`ascii` 或 `inherit`；用户选项按节点名覆盖，
`inherit` 表示取消该节点的基础分类并继续向上查找。`command_args` 用户选项按命令替换完整签名，
两张表在 setup 时合并，不在每次判断时读取用户配置。

LaTeX `node_rules` maps node types to `text`, `ascii` or `inherit`. User entries
replace rules by node name; `inherit` removes the base classification at that node.
User `command_args` entries replace complete signatures by command. Setup merges
both maps so classification does not read user configuration on each call.

LaTeX 的命令参数签名集中在 `command_args`：`[0]` 表示已解析的可选参数，`[1..n]`
表示必选参数。文件参数在 setup 时根据文件名配置转换为 `ascii` 或 `text`；运行时只保留
`ascii` 固定 ASCII、`text` 恢复输入法，以及
`inherit` 跳过当前参数的默认分类，继续查询外层语境。未知参数也继续查询外层，但签名中
显式写出 `inherit` 可以明确记录命令的用途。普通参数与空参数错误恢复共用这张表。

LaTeX command signatures live in `command_args`: `[0]` describes parsed optional
arguments and `[1..n]` describe required arguments. Setup resolves file arguments
to `ascii` or `text` according to filename options. At runtime, `ascii` selects
ASCII, `text` restores input, and `inherit` skips the argument's
default classification and continues outward. Unknown arguments also continue
outward; an explicit `inherit` documents the known signature. Parsed arguments and
empty-argument recovery share this table.

```lua
["\\textcolor"] = { [0] = "ascii", "ascii", "inherit" },
["\\newacronym"] = { [0] = "ascii", "ascii", "text", "text" },
```

Semantics references / 语义来源：
[text fonts](https://github.com/latex3/latex2e/blob/develop/base/ltfntcmd.dtx),
[lengths](https://github.com/latex3/latex2e/blob/develop/base/ltlength.dtx),
[counters](https://github.com/latex3/latex2e/blob/develop/base/ltcounts.dtx),
[colors](https://github.com/latex3/latex2e/blob/develop/required/graphics/color.dtx).

## WSL WinIME 驱动 / WSL WinIME driver

`wsl_winime` 驱动将输入法状态保存在常驻 Windows PowerShell 进程中，包含 IME 开关和转换模式。
进程启动时通过 `Add-Type` 编译 Windows API 绑定。Neovim 端异步发送请求，每次只允许
一个请求在途，等待期间只保留最新意图；初始化完成前也只保留最新请求，不阻塞编辑。

Windows API 操作失败时保留恢复状态，供后续请求重试。进程退出或通信超时后停止驱动并
提示，保存状态随进程丢失，本次会话不自动重启。启动超时为 10 秒，请求超时为 1 秒，
单次 Windows 消息调用使用 100 毫秒超时。Neovim 退出时停止进程。
超时回调执行前会检查 timer 是否仍有效，避免已排进主循环的旧回调在收到应答后误杀下一请求；
仅关闭 timer 无法撤回已经排队的回调。

默认先从 WSL 的 `PATH` 查找 `powershell.exe`，再检查
`/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe`；显式配置 `wsl_winime.command`
时只检查指定路径。自动驱动选择仍优先使用 `im_select`。

The `wsl_winime` driver keeps IME open status and conversion mode in a persistent Windows
PowerShell process. Startup compiles the Windows API bindings with `Add-Type`.
Neovim sends requests asynchronously, with one request in flight and only the latest
pending intent retained, including during startup.

Windows API failures preserve the saved state for a later request to retry. Worker
exit or communication timeout stops the driver and reports a warning; saved state
is lost with the process, and the worker is not restarted in that session. Startup
has a 10-second timeout, requests have a 1-second timeout, and each Windows message
call has a 100-millisecond timeout. Neovim shuts down the worker on exit.
A deadline callback checks that its timer is still current before stopping the worker:
closing a timer cannot retract a callback already queued on the main loop, which
could otherwise kill the next request after an acknowledgement.

Executable discovery checks WSL's `PATH`, then
`/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe`. An explicit
`wsl_winime.command` overrides both locations. Automatic driver selection prefers
`im_select` over this driver.

## 与带 ID 请求的关系 / Relationship to requests with IDs

两步处理决定控制端何时发出什么请求；ID 用于接收端协调多个控制者的请求。
两者职责独立，延后处理不改变带 ID 请求的语义。

外部协调器可采用的规则是：`temp_ascii(id)` 登记该控制者的 ASCII 请求，`restore(id)`
只撤销对应请求；只要还有控制者要求 ASCII，就不执行恢复，全部请求撤销后才恢复。
同一 ID 重复请求不累计，但请求已经存在不代表实际输入法仍是 ASCII；模式边界
重新发来的请求仍需能够落实 ASCII 要求。

模式和光标上下文可以分别参与决策，也可以合并处理；是否合并不决定 ID 如何
划分，也不改变“全部控制者释放后才恢复”的规则。ID 的生命周期、退出清理和
恢复状态的保存方式仍需在实现前明确。跨程序协调应由外部脚本或服务负责，例如
调用真实 `fcitx5-remote` 的 wrapper，不由 Neovim 内部处理 IPC。

The two steps determine when and what a controller requests. IDs let the receiver
coordinate requests from multiple controllers. Deferred handling does not change
the semantics of requests with IDs.

The proposed rule is: `temp_ascii(id)` registers a controller's ASCII request, and
`restore(id)` withdraws only that request. Restoration occurs only when no
controller still requests ASCII. Repeated requests from one ID do not accumulate,
but an existing request does not prove that the actual input method is still ASCII.
A renewed request at a mode boundary must still be able to enforce ASCII.

Mode and cursor context may contribute separately or be processed together. Combining
them neither determines ID allocation nor changes the rule that restoration waits
for all controllers to release their requests. ID lifetime, exit cleanup and saved
restoration state still need to be specified before implementation. Cross-program
coordination belongs in an external script or service, such as a wrapper around
the real `fcitx5-remote`, rather than IPC inside Neovim.
