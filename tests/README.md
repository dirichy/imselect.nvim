# Tests / 测试

## Regression / 普通回归

```sh
for test in tests/*.lua tests/inspector/*.lua; do
  nvim --headless -u NONE -i NONE -l "$test" || exit 1
done
```

Run from the repository root. Neovim processes actual input and parses real syntax;
editing-policy tests use `support/driver.lua`, not a platform driver. No system IME
is changed. The inspector suites need real parsers; CI builds the pinned LaTeX grammar.

在项目根目录运行。Neovim 处理真实按键、模式事件和语法树；编辑策略使用
`support/driver.lua` 中的模拟 driver，不依赖任何平台驱动，也不切换系统输入法。
Inspector 场景集需要真实 parser，CI 会构建固定版本的 LaTeX grammar。

`restore_slow.lua` uses a test-only driver with random 200–800 ms query/write delays,
while switching intents arrive every 5–25 ms. State writes take effect before their
completion callbacks. It checks serialization, the final intent, and preservation
of the original/manual input state through three request bursts. It never touches
the system IME. The seed is printed on every run; failures also print the full event
timeline. To replay the request plan and pseudorandom delays:

`restore_slow.lua` 使用仅供测试的假 driver：查询／写入随机耗时 200–800 ms，
切换请求每隔 5–25 ms 到来，写入先生效、之后才收到完成回调。
通过三轮密集请求检查串行执行、最终意图，以及原始／手动输入状态的保留，不操作系统输入法。
每次运行打印随机种子，失败时额外打印完整事件时间线。可固定种子重放请求计划和伪随机延迟：

```sh
IMSELECT_TEST_SEED=20261129 nvim --headless -u NONE -i NONE -l tests/restore_slow.lua
```

Each retained file has a distinct reason / 每个文件保留的理由：

| Test | User scenario / 使用场景 |
| --- | --- |
| `modes.lua` | Insert, completion, search and Ex commands use the right policy / 插入、补全、搜索和 Ex 命令的策略不同 |
| `inspector/switch.lua` | Moving/editing across text and code, including manual IME choices / 跨语法边界移动或编辑，以及手动选择输入法 |
| `inspector/util.lua` | Boundary traversal, missing-parser handling and reparsing edits / 边界遍历、无 parser 处理与修改后重解析 |
| `inspector/run.lua` | Shared language contracts and capability reporting / 运行共用语言场景集，严格回归或能力报告 |
| `inspector/latex_config.lua` | LaTeX options, removal, aliases and injections / LaTeX 配置、移除覆盖、别名和注入 |
| `buffer_switch.lua` | Switching buffers/filetypes updates input and preserves buffer overrides / 切换 buffer 或 filetype 更新输入法，保留 buffer 覆盖 |
| `restore.lua` | Overlapping requests, latest intent, manual changes and stopping on failure / 请求交错、最新意图、手动选择及出错停用 |
| `driver_selection.lua` | Selecting a usable driver and respecting user overrides / 选择可用驱动并尊重用户配置 |
| `sudo.lua` | Running Fcitx as the original sudo user and D-Bus fallback / Fcitx 以 sudo 原用户身份运行及 D-Bus 驱动回退 |
| `inspector/setup.lua` | Setup scopes, shared runtime registrations and legacy warnings / Setup 作用域、共享运行时注册与旧配置警告 |
| `inspector/registry.lua` | Language/injection overrides, parser-free aliases, removal and buffer closure collection / 语言与注入覆盖、无 parser 的别名选择、移除和 buffer 闭包回收 |
| `restore_slow.lua` | Slow asynchronous driver with random delays and dense intent changes / 慢速异步假驱动、随机延迟与密集意图变化 |
| `wsl_winime_timeout.lua` | Queued stale deadlines cannot kill a new request; silent peers still time out / 旧超时回调不能误杀新请求，无应答仍会超时 |
| `run.lua` | External commands fail, time out or finish asynchronously / 外部命令失败、超时和异步完成 |

`wsl_winime_timeout.lua` substitutes a small Neovim subprocess for PowerShell, retaining real
pipes, job callbacks and timers. It pauses normal callback delivery with a synchronous
process wait until both an OK and its deadline are queued, then checks that the expired
deadline cannot stop the next request. A silent-peer case verifies real timeouts.
This tests WSL transport lifecycle, independently of the shared restoration helper;
it does not exercise Windows input APIs.

`wsl_winime_timeout.lua` 以小型 Neovim 子进程替代 PowerShell，保留真实管道、job 回调与定时器。
通过同步等待子进程延后普通回调处理，使 OK 和超时回调同时排队，验证旧超时不能停止下一请求；
另用无应答子进程确认真实超时仍然生效。它独立测试 WSL 传输生命周期，不经过公共恢复层，
也不验证 Windows 输入法 API。

Removed adapter mocks that repeated command arguments, private protocol details,
query counts and shared restoration tests. Driver selection still stubs the OS and
executable availability because it tests environment selection, not native support.

已移除重复验证驱动参数、私有通信协议、查询次数和公共恢复逻辑的 adapter mock。
驱动选择仍模拟操作系统和可执行文件是否存在：它验证选择规则，不证明平台支持。

## Inspector scenarios / Inspector 场景

```text
tests/inspector/
  builtin/{latex,lua,markdown}.lua       # Promised scenario IDs / 已承诺场景的 ID
  capabilities/{latex,lua,markdown}.lua  # Complete scenario corpus / 全部能力场景
  run.lua                              # CLI for either mode / 两种模式的入口
  latex_config.lua, registry.lua, setup.lua    # Configuration and registration / 配置与注册
  switch.lua, util.lua               # Input transitions and reparsing / 按键切换与重解析
tests/support/inspector.lua             # Shared runner accepting an inspector function
```

The `capabilities/` language files are the single source for all scenarios. Each
returns `filetype`, its required host `parser`, and `cases`. A case has a stable
English `id`, `name`, `category`, marked `text`, and boolean `expected` (`true`
restores input; `false` selects ASCII). IDs are explicit literals, independent of
scenario names and positions, and use `language.input-group.scenario` (for example,
`latex.normal.empty-image-path`). Keep them stable when rewording or reordering cases.
Injection cases can override `filetype`/`parser` and require an actual `language`.
The shared runner creates a fresh buffer per case, passes `(bufnr, context)` to the
inspector, and deletes the buffer afterward. All IDs, names, categories, comments
and runner output use English; source samples retain multilingual text to test UTF-8.

`capabilities/` 下的语言文件是全部场景的唯一来源，返回 `filetype`、必需的宿主 `parser`
和 `cases`。每个场景包含稳定的英文 `id`、`name`、`category`、带一个 `▏` 光标标记的
`text` 和布尔值 `expected`（`true` 恢复输入法，`false` 使用 ASCII）。ID 使用显式常量，
使用 `language.input-group.scenario`（例如 `latex.normal.empty-image-path`），
不依赖名称或位置；修改描述、调整顺序时保留原 ID。
注入场景可以覆盖 `filetype`／`parser`，
并通过 `language` 要求实际选中对应的注入树。共用运行器为每个场景创建新 buffer，调用
`inspector(bufnr, context)` 后删除 buffer。ID、名称、分类、注释和输出统一使用英文；
源码样例保留多语言文字，用来验证 UTF-8。

```lua
return {
    filetype = "tex",
    parser = "latex",
    cases = {
        {
            id = "latex.normal.empty-image-path",
            name = "empty image path",
            category = "files and identifiers",
            text = [[\includegraphics{▏}]],
            expected = false,
        },
    },
}
```

The `builtin/` language files contain only IDs promised by the built-in inspector:

`builtin/` 下的语言文件只列内置 inspector 承诺支持的 ID：

```lua
return {
    "latex.normal.empty-image-path",
}
```

The contract is always a subset of the complete corpus. Regression mode selects
those IDs; capability mode runs the complete corpus directly. Both modes reject
duplicate scenario IDs, duplicate promised IDs and dangling references. Failures
include the stable ID in text and JSON reports.

承诺始终是全集的子集。回归模式按 ID 筛选，能力模式直接运行全集。两种模式都会检查
场景 ID 重复、承诺 ID 重复，以及承诺引用不存在场景的问题。文本和 JSON 失败报告均带 ID。

The ID's second segment classifies the input situation independently of the semantic
`category`; no extra per-case field is needed:

| ID group | Meaning | Examples |
| --- | --- | --- |
| `normal` | Routine input, including prose, comments, commands and auto-closed delimiters | Plain prose, comments, `\input{▏}`, a complete string or formula |
| `unclosed` | Input before a closing delimiter has been entered, typically without autopair | `\input{▏`, an unfinished quote or Markdown code span |
| `unusual` | Rare, awkward or deliberately adversarial input; lower-priority coverage | A newline inside an empty file argument, repeated-option stress cases, invalid option owners |

`normal` includes contexts without delimiters. The scenario runner does not install
or simulate a specific autopair plugin. Empty auto-closed arguments and crossing an
existing closing delimiter also belong here. Reports show passing/total counts for
each input group, so routine-input coverage can be assessed separately.
Changing a case's group intentionally renames its ID; update the contract references
at the same time. Existing promises remain enforced regardless of group.

ID 的第二段表示输入情形，与语义 `category` 独立，不额外增加场景字段：

- `normal`：常规输入，包括正文、注释、命令，以及启用 autopair 时自动闭合的参数；不要求存在成对符号。
- `unclosed`：未输入闭合符号的中间态，通常在未启用 autopair 时出现。
- `unusual`：罕见、不自然或刻意构造的输入，优先级较低，例如空文件参数换行、重复选项压力场景和错误的选项所属命令。

这只是按场景划分，不评价用户习惯，也不假设某个 autopair 插件的具体规则。
运行器按三组分别报告通过数／总数，便于独立评估自然输入的覆盖。改变分组会明确改变 ID，
需同时更新承诺引用；已有承诺无论属于哪组都继续强制验证。

Run every built-in contract, or just one language:

运行所有内置承诺用例，或只运行一个语言：

```sh
nvim --headless -u NONE -i NONE -l tests/inspector/run.lua
nvim --headless -u NONE -i NONE -l tests/inspector/run.lua regression latex
```

Capability mode runs the complete language corpus. It prints per-category counts, a total percentage, and each mismatch's
expected/actual result and marked source. Mismatches are informational; missing
parsers, malformed cases, inspector exceptions and non-boolean results fail the run.
CI runs both modes and uploads `inspector-capabilities.json` in the
`inspector-capabilities` artifact. It does not use `continue-on-error` to hide execution failures.

能力评估直接运行同语言的全部场景，输出分类通过数、总通过率和失败场景的
预期／实际结果及带光标源码。判断差异允许存在；缺少 parser、场景格式错误、inspector 抛错
或返回非布尔值仍会失败。CI 同时运行两种模式，将 JSON 报告上传到
`inspector-capabilities` artifact，不通过 `continue-on-error` 隐藏执行错误。

```sh
nvim --headless -u NONE -i NONE -l tests/inspector/run.lua capability
IMSELECT_INSPECTOR_REPORT=/tmp/latex-capability.json \
  nvim --headless -u NONE -i NONE -l tests/inspector/run.lua capability latex
```

To compare another inspector, pass a Lua adapter file returning an inspector function.
The adapter owns any plugin setup or runtime dependencies it needs. It may ignore
the optional `context` argument. The same function can also be passed directly to
`dofile("tests/support/inspector.lua").run(suite, inspector, label)`; the returned
report contains totals, categories, execution errors and individual mismatches.

比较其他 inspector 时，传入一个返回判断函数的 Lua adapter 文件，其插件初始化与依赖由
adapter 自行准备；函数可忽略第二个 `context` 参数。也可直接调用
`dofile("tests/support/inspector.lua").run(suite, inspector, label)`，返回的报告包含总数、
分类、执行错误和各个不匹配场景。

```lua
-- /tmp/my-inspector.lua
return require("my_inspector").inspect
```

```sh
nvim --headless -u NONE -i NONE -l tests/inspector/run.lua capability latex /tmp/my-inspector.lua
```

Percentages describe this corpus, not real-world accuracy. Compare inspectors with
the same corpus, parser environment and policy. This corpus uses default ASCII
filenames; configurable text filenames are tested separately in `inspector/latex_config.lua`.
Unpromised scenarios describe additional desired behavior, without changing the
current regression contract. To promise an existing scenario, add its ID to `builtin/`; its source and expectation
stay in `capabilities/`. Do not reuse retired IDs for unrelated scenarios. Real key input, automatic pairs and IME
state transitions remain the responsibility of `switch.lua` and the existing demos.

通过率仅表示这份场景集的覆盖结果，不代表真实使用准确率。比较时要固定场景集、parser 环境
和策略；这里文件名默认 ASCII，允许中文文件名的配置另由 `inspector/latex_config.lua` 测试。
扩展场景表达期望的新增能力，不改变现有回归承诺。能力实现后，只将 ID 加入 `builtin/`，源码和预期始终保留在 `capabilities/`。
已停用的 ID 不用于其他场景。真实按键、自动配对和输入法状态切换仍由 `switch.lua` 与现有 demos 验证。

## Native drivers / 原生驱动

[Tests CI](../.github/workflows/test.yml) separates native jobs from regression.
Native tests call the driver directly, without mode or syntax policies. Each driver
gets one round trip appropriate to its contract: state-based drivers switch to ASCII
and restore; Neovide disables and re-enables IME input.
Observer commands complete through callbacks while Neovim processes normal events,
so observation does not delay driver acknowledgements or deadline cancellation.
State-based tests wait for driver callbacks as well as the OS observer, so an already
matching state cannot hide an unfinished query. Actual state comes from an OS observer. Neovide additionally checks literal input
and Chinese composition because its contract is an IME input gate. Loading a module or exiting successfully is not enough.

CI 将原生驱动与普通回归分开运行。原生测试直接调用 driver，不加载模式或语法策略。
每个驱动只测一条符合自身职责的主流程：状态型驱动切英文并恢复；Neovide 禁止并重新允许
IME 输入。观察器命令通过回调完成，等待时继续处理普通事件，避免延迟驱动应答或超时取消。
状态型测试同时等待驱动回调完成与系统观察结果，避免已有目标状态掩盖未完成查询。
由系统观察器读取实际状态；Neovide 额外验证英文直输和中文组词，因为它负责 IME 输入开关。
仅加载模块或命令退出成功不算通过。

| Driver | Native environment / 原生环境 | Entry / 入口 |
| --- | --- | --- |
| `fcitx` | Fcitx5 + Rime + xterm | `python3 tests/native/linux.py fcitx` |
| `fcitx_dbus` | Fcitx5 + Rime + xterm + libdbus-1 | `python3 tests/native/linux.py fcitx_dbus` |
| `kitty` | Kitty + the documented watcher + Fcitx5 / 文档中的 watcher | `python3 tests/native/linux.py kitty` |
| `neovide` | Actual Neovide + Fcitx5 / 真实 Neovide | `python3 tests/native/linux.py neovide` |
| `macism` | macOS built-in ABC/Pinyin + macism / 系统 ABC 与拼音 | `tests/native/state.lua`, `macos-control.swift` |
| `im_select` | Windows console + US/Chinese keyboards + upstream executable / 真实控制台与上游程序 | `./tests/native/windows.ps1 im_select` |
| `winime` | Windows console + Weasel in CI / 真实控制台，CI 使用小狼毫 | `./tests/native/windows.ps1 winime` |
| `wsl_winime` | Ubuntu under WSL1 + Windows console + Weasel + system PowerShell / WSL1 Ubuntu、小狼毫与系统 PowerShell | `./tests/native/windows.ps1 wsl_winime` |

Neovide's native test checks the IME input path: first Chinese composition works,
then disabling the gate gives literal ASCII, and after reopening the user's normal
Ctrl+Space activation key reaches the IME and Chinese commits reach Neovim again.
It never changes Fcitx state to make the final assertion pass. This distinguishes a
working IME connection from merely assigning `neovide_input_ime`.

Neovide 原生测试验证输入链路：先确认中文组词可用，关闭后英文直输；重新允许后，
用户正常的 Ctrl+Space 激活键能到达输入法，中文提交能再次进入 Neovim。
最后一步不通过外部命令改 Fcitx 状态来达成，验证的也不只是变量赋值。

Linux runs an isolated Xvfb/D-Bus desktop with a normal Rime profile, deployed before
input begins. It does not modify the current desktop. Windows/macOS tests change the
foreground input method: run them in a dedicated test session. Install dependencies
first; scripts never patch drivers, replace IME windows or silently skip missing tools.
The workflow logs/reports expose unavailable prerequisites as failures.

Windows CI runs each driver in three fresh terminals and preserves every result;
any failed attempt fails the job. These are repeated measurements, not retries that
turn a failure into a pass.
Neovim download, checksum verification, extraction, Weasel download/installation,
and input profile configuration use separate Actions steps so each duration is visible.
Windows CI installs the official Weasel 0.17.4 installer with `/S`, verifying its pinned
SHA-256, and uploads `weasel-install.log`. It enables only Weasel's Simplified Chinese
TIP and US English, sets Weasel as the default, and selects its official `/toggleime`
behavior so open/close controls the IME gate. The observer checks the configured TIP
and default before preparing the real terminal state. No Windows language capability
is installed. Installer completion is awaited separately from the persistent server.
This changes the tested IME from Microsoft Pinyin to Weasel; passing results do not
establish Microsoft Pinyin compatibility or resolve its earlier intermittent failure.

The `state.lua` JSON report keeps every observer result (stdout, stderr, exit
status and duration), its test stage, outstanding operations, Neovim version/PID,
and driver notifications. Each Windows attempt also uploads its launcher transcript
and an `IMSELECT_TRACE` JSONL timeline. The timeline records shared restore requests,
driver calls/completions and WinIME state readback after a successful set, plus WSL
worker startup, sent requests, stdout/stderr, cancellation and exit. All tracing and
extra readback live in `tests/native`; production drivers have no tracing hooks.
The independent observer identifies window titles/classes/PIDs/threads and logs
native message results, Windows errors, keyboard layout and IME state. Compare
both sides' target HWNDs and timestamps before attributing failures to transport,
focus changes or state propagation. `IMSELECT_TRACE=/path/to/trace.jsonl` selects
the native test harness's output file; it is not a plugin configuration option.

Linux 使用隔离的 Xvfb/D-Bus 桌面和普通 Rime 配置，在输入前部署词库，不修改当前桌面。
Windows/macOS 测试会改变前台输入法，应在专用测试会话运行。请先安装依赖；脚本不修改驱动、
不伪造 IME 窗口，也不静默跳过缺失工具。缺少运行条件会明确失败并保留日志或报告。

Windows CI 对每个驱动启动三个独立终端，保留全部结果，任意一次失败都会使任务失败，
不会通过重试把失败覆盖为成功。
Neovim 下载、校验、解压、小狼毫下载／安装及输入配置分别使用独立的 Actions 步骤，
可直接查看各段耗时。
Windows CI 校验固定 SHA-256 后，以 `/S` 静默安装官方小狼毫 0.17.4，上传
`weasel-install.log`。仅启用小狼毫简体中文 TIP 和美式英文，将小狼毫设为默认输入法，
并使用官方 `/toggleime` 行为，让开关控制 IME 输入门。观察器在准备真实终端状态前检查
配置中的 TIP 和默认项。不安装 Windows 语言组件，且只等待安装器，不等待常驻服务退出。
这会将被测输入法从微软拼音改为小狼毫；通过不能证明微软拼音兼容性，也不代表此前的
微软拼音间歇性失败已经解决。

`state.lua` 的 JSON 报告保留每次观察的 stdout、stderr、退出状态、耗时、测试阶段、
未完成操作、Neovim 版本／PID，以及驱动通知。每次 Windows 测试还上传启动器 transcript
和 `IMSELECT_TRACE` JSONL 时间线，记录 driver 调用与完成、WinIME 设置后的状态读回，
以及 WSL worker 启动、请求、stdout／stderr、取消与退出。日志与额外读回均在
`tests/native` 中实现，生产 driver 不含测试日志钩子。
独立观察器记录窗口标题／类名／PID／线程、原生消息结果、Windows 错误码、键盘布局和
IME 状态。应先对照两侧 HWND 与时间，再判断是传输、焦点变化还是状态生效延迟。
`IMSELECT_TRACE=/path/to/trace.jsonl` 指定原生测试入口的日志输出文件，不是插件配置项。

### Fcitx5 macOS (manual / 手动)

Select and activate Fcitx5 first, then run on a macOS desktop:
先在 macOS 桌面选中并启用 Fcitx5，然后运行：

```sh
nvim --headless -u NONE -i NONE -l tests/native/fcitx_macos_direct.lua
```

This changes the selected input source and restores it on completion. It compares
native driver state with the upstream CLI, checks repeated ASCII requests and
restoration, and verifies that selecting the system ABC source reports inactive.
It needs the Fcitx5 app and an enabled ABC source. This is a state test, not a test
of literal Chinese composition. It has not yet been run on macOS and is not part
of hosted CI, which only has built-in input methods configured.

此测试会切换系统输入源，并在结束时恢复。使用上游 CLI 对照原生驱动状态，
验证重复 ASCII 请求、恢复和切到系统 ABC 后的状态。需要安装 Fcitx5 并启用 ABC。
它验证状态，不证明真实中文组词可用。尚未在 macOS 实机执行；托管 CI 仅配置了
系统输入法，因此不将此项加入 CI。

Coverage limits / 覆盖边界：

- WSL1 exercises actual Windows interop. WSL2 is not inferred from it; hosted-runner
  nested virtualization is not guaranteed. / WSL1 验证真实 Windows 互操作；WSL2
  依赖托管机不保证提供的嵌套虚拟化，不能据此宣称已覆盖。
- Linux covers Fcitx5/X11. Fcitx4, Wayland and macOS Fcitx need their own environments.
  / Linux 覆盖 Fcitx5/X11；Fcitx4、Wayland 和 macOS Fcitx 仍需对应环境。
- Kitty's local watcher is covered; tmux/SSH transport needs a separate client/server
  setup. / Kitty 覆盖本地 watcher，tmux/SSH 完整链路需要额外客户端与服务器环境。
- Windows tests use the console provided by the OS, not every Windows Terminal,
  third-party IME or frontend version. A runner without an interactive foreground
  window cannot establish switching support. / Windows 使用系统控制台，不穷举 Windows
  Terminal、第三方输入法及前端版本；缺少交互桌面的 runner 不能证明切换可用。

The existing [Demos CI](../.github/workflows/demo.yml) remains a Linux end-to-end
check of editing policies together with the real fcitx driver.

现有 Demos CI 继续验证 Linux 上编辑策略与真实 fcitx driver 的完整链路。

Verified runs / 已验证记录：

- [Development-branch CI](https://github.com/dirichy/imselect.nvim/actions/runs/46137679719)
  passed regression and all eight configured native jobs: fcitx, D-Bus, Kitty,
  Neovide, macism, im-select, winime and WSL1.
  / 开发分支 CI 已通过普通回归及配置的八项原生测试：fcitx、D-Bus、Kitty、Neovide、
  macism、im-select、winime 和 WSL1。
- Local Linux checks also passed input-state round trips for fcitx, D-Bus and Kitty,
  and actual IME gating/composition in Neovide 0.17.4 with Fcitx5 5.1.23.
  / 本地 Linux 也已通过 fcitx、D-Bus、Kitty 的状态切换与恢复，以及 Neovide 0.17.4
  配合 Fcitx5 5.1.23 的 IME 开关和中文提交。
- `fcitx_macos_direct` still requires its separate manual macOS test described above.
  / `fcitx_macos_direct` 仍需执行上面的 macOS 手动测试，尚无实测通过记录。

Kitty uses `GLFW_IM_MODULE=ibus` as required by the [Fcitx setup guide](https://fcitx-im.org/wiki/Setup_Fcitx_5/en); the fixture waits for its IBus frontend before launching clients. / Kitty 按 Fcitx 官方说明使用 IBus，测试先等待正常前端就绪，再启动客户端。
