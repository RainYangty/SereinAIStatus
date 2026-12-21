[English](README.md) | [简体中文](README.zh-CN.md)

<img src="docs/images/app-icon.png" width="92" alt="SereinBar">

# SereinBar

一款原生 Swift/SwiftUI 编写的 macOS 14+ 菜单栏应用，实时呈现本地 AI 编程代理的运行状态：
一个 DuoBar 风格的**菜单栏环形指示器**，外加一个悬浮的**液态玻璃胶囊控制台**。
SereinBar 可识别 **30 个 AI 代理类别**，并为其配备专属品牌图标 —— 包括 Claude Code、Codex、
Antigravity、OpenCode、Gemini CLI、Cursor、Windsurf、GitHub Copilot CLI、Cline、Qwen Code、
Droid、Zed、DeepSeek Harness、Kimi Code、MiniMax Code、Devin、Goose、Pi、Crush、OpenClaw、
Grok、Mistral Vibe、JetBrains Air、Qoder、CodeBuddy、Hermes Agent、VS Code、Rex 与 Magpie ——
并内置**一键 Hook / 插件自动导入器**，覆盖 11 个可自动导入的目标。

SereinBar 采用**纯 Hook 驱动**架构：各个代理主动将它们自己的生命周期事件
（`running`、`tool_calling`、`delegating`、`waitingApproval`、`idle`、`error`）上报到
本机回环的 HTTP 监听端口，应用只渲染当前活跃的代理。
空闲和离线的代理会被自动省略；当没有任何代理在运行时，控制台显示 sparkles 空状态，
环形指示器也显示同一符号。项目不包含 Notch HUD，也没有任何第三方依赖 —— 仅使用
Foundation、AppKit、SwiftUI、Network 和 UserNotifications。

## 效果预览

![SereinBar 菜单栏圆环状态](docs/images/menubar-states.png)

![SereinBar 悬浮液态玻璃控制台](docs/images/console-preview.png)

## 内置一键 Hook / 插件导入（推荐）

`SereinBar.app` 已将 `serein-bar` 插件与 `report_status.py` 一并打包进应用包
（`Contents/Resources/serein-bar/`），因此**无需手动复制、克隆或安装脚本**。

1. 打开 **SereinBar → 设置**（控制台底部操作栏中的齿轮按钮）。
2. 找到 **Hook / 插件导入** 卡片。SereinBar 会自动检测这台 Mac 上安装了哪些受支持的 Agent
   （配置目录、`PATH` 中的命令行工具，或 `/Applications` 中的应用），并**只列出本地检测到的选项**。
3. 点击单个 Agent 的 **导入** / **更新**，或点击 **全部导入**，一次性配置所有已检测到的 Agent。

每次导入都是安全且可撤销的：

- **合并而非覆盖**：保留现有用户设置以及其他工具的 Hook（例如 Rex），SereinBar 只管理指向
  `~/.config/serein-bar/report_status.py`（或其自身生成的插件文件）的条目。
- **幂等、零重复**：再次点击 **更新** 只会就地替换 SereinBar 自己的 Hook 条目，
  同一事件绝不会被注册两次。
- **一键移除**：已接入的目标会显示 `×` 按钮，仅移除 SereinBar 管理的 Hook、插件文件与脚本。
- **仍可手动复制**：展开 *手动复制 / 测试命令*，即可获取可直接复制的 Claude Code / Codex 片段
  以及测试用 `curl` 命令。

### 11 个可自动导入的 Hook / 插件目标

| # | Agent | 目标路径 | 说明 |
|---|---|---|---|
| 1 | **Antigravity** | `~/.gemini/config/plugins/serein-bar/` | 安装完整插件（`plugin.json`、`hooks.json`、`assets/logo.svg`、`scripts/report_status.py`） |
| 2 | **Claude Code** | `~/.claude/settings.json` | 合并完整的 Claude Code 生命周期 Hook 集合 |
| 3 | **Codex** | `~/.codex/hooks.json` | Codex 0.177+ 新增 Hook 需要一次性信任确认（见下文） |
| 4 | **OpenCode** | `~/.config/opencode/plugins/serein-bar.js` | 零依赖原生 ESM 插件 —— 无需上报脚本 |
| 5 | **Gemini CLI** | `~/.gemini/settings.json` | `SessionStart`、`BeforeAgent`、`BeforeTool`、`AfterTool`、`Notification`、`AfterAgent`、`SessionEnd` |
| 6 | **Cursor** | `~/.cursor/hooks.json` | `beforeSubmitPrompt`、`preToolUse`、`postToolUse`、`stop` |
| 7 | **Windsurf** | `~/.codeium/windsurf/hooks.json` | `pre_user_prompt`、`pre_run_command` / `post_run_command`、`pre_write_code` / `post_write_code`、`post_cascade_response` |
| 8 | **GitHub Copilot CLI** | `~/.copilot/hooks/serein-bar.json` | 支持 `userPromptSubmitted`、`preToolUse`、`postToolUse`、`agentStop`、`subagentStop`、`errorOccurred`、`sessionEnd` |
| 9 | **Cline** | `~/Documents/Cline/Hooks/` | 生成可执行的 `TaskStart`、`PreToolUse`、`PostToolUse`、`TaskComplete` Hook 脚本；绝不覆盖用户自行编写的脚本 |
| 10 | **Qwen Code** | `~/.qwen/settings.json` | Claude 风格的生命周期 Hook 集合 |
| 11 | **Droid** | `~/.factory/settings.json` | Claude 风格的生命周期 Hook 集合 |

对于基于 Hook 的目标，SereinBar 还会把共享上报器安装到
`~/.config/serein-bar/report_status.py`（权限 `755`）；OpenCode 则使用其自包含的 ESM 插件。
Codex CLI `0.177+` 将 Hook 保存在 `~/.codex/hooks.json` 中，并需要一次性信任批准 ——
交互式运行一次 `codex` 并接受提示即可。

除了上述 11 个导入目标，SereinBar 还可识别 **30 个 AI 代理类别**，为环形指示器、控制台和
Hook 服务端提供专属品牌图标 —— 包括 Zed、DeepSeek Harness、Kimi Code、MiniMax Code、Devin、
Goose、Pi、Crush、OpenClaw、Grok、Mistral Vibe、JetBrains Air、Qoder、CodeBuddy、
Hermes Agent、VS Code、Rex、Magpie 等。

## 不知道怎么安装配置？直接交给 AI！（可选）

大多数用户并不需要这一步：SereinBar 启动后，打开 **设置 → Hook / 插件导入** 并点击
**全部导入** 即可。只有在无界面 Mac、自定义配置，或导入器未覆盖某个 Agent 时，才需要把下面的
提示词复制给能在这台 Mac 上运行命令的 Antigravity、Codex、Claude Code 或 DeepSeek 等助手。

```text
请在我的 Mac 上安装并启动 SereinBar，并配置我已安装的 AI 代理。

1. 从 GitHub Releases 下载 SereinBar-macos-arm64.zip 和 SHA256SUMS.txt，
   校验后解压并启动 SereinBar.app。若要从源码构建，则运行
   git clone --recursive https://github.com/RainYangty/SereinBar.git，
   在仓库根目录执行 ./Scripts/build_app.sh --open。应用包已内置
   serein-bar 插件与 report_status.py，无需再克隆插件子模块。
2. 优先使用内置导入器：打开 SereinBar → 设置 → Hook / 插件导入，
   它只会列出本地检测到的受支持 Agent；点击「全部导入」，或逐个点击
   「导入 / 更新」。
3. 仅在 Agent 未被检测到或需要无界面 / 自定义配置时：阅读
   Plugins/serein-bar/README.md，将 Plugins/serein-bar/scripts/report_status.py
   安装到 ~/.config/serein-bar/report_status.py（权限 755），再把该 Agent 的
   Hook 配置合并进去（例如 ~/.claude/settings.json、~/.codex/hooks.json、
   ~/.gemini/config/plugins/serein-bar/）。修改前先备份，保留现有设置和
   其他工具的 Hook，避免重复注册，遇到冲突先询问我。
4. 提醒我交互式运行一次 codex，检查并批准新 Hook 的信任请求。
5. 访问 http://127.0.0.1:47321/health，确认 ok 为 true 且 service 为
   SereinBar。报告验证结果、改动文件和仍需我操作的步骤。
```

## 克隆仓库（仅源码构建需要）

从 Releases 下载的 `SereinBar.app` 已内置插件 —— 使用一键导入不需要克隆任何内容。
若要从源码构建，代理上报器位于 `Plugins/serein-bar` 子模块中：

```bash
git clone --recursive https://github.com/RainYangty/SereinBar.git
# 或者，在已有的检出目录中：
git submodule update --init --recursive
```

## 构建与运行

GitHub Actions（`.github/workflows/ci-release.yml`）现在改为**标签驱动**：不再在每次推送到 `main` 时构建，只有在推送版本标签（如 `v0.2.0`），或通过 `workflow_dispatch` 手动指定版本标签时才会运行。每次运行会先执行测试，再构建 `SereinBar-macos-arm64.zip` 与 `SHA256SUMS.txt`，并为该标签发布 GitHub Release。Apple 芯片用户可从 [Releases](https://github.com/RainYangty/SereinBar/releases) 下载，或直接使用[内置自动更新](#内置自动更新)。

环境要求：macOS 14+，Xcode 命令行工具（Swift 5.10+）。

```bash
./Scripts/build_app.sh --open                  # release 构建 + ad-hoc 签名的 build/SereinBar.app
./Scripts/build_app.sh --version 0.2.0 --open  # 指定版本号（也可用 SEREIN_VERSION=0.2.0）
swift test                                     # 单元测试
```

`build_app.sh` 会执行 `swift build -c release`，组装 `build/SereinBar.app`
（`LSUIElement = true`，bundle id 为 `com.serein.bar`），将运行时 `serein-bar` 插件打包到
`Contents/Resources/serein-bar/`，对其进行 ad-hoc 签名，并可选地自动打开它。
`CFBundleShortVersionString` 取自 `--version`（或环境变量 `SEREIN_VERSION`），
未指定时回退到最近的 git 标签，再没有则为 `0.1.0`。
应用只存在于菜单栏中，可通过右键状态栏图标的菜单退出。

开发调试时：

```bash
swift build
swift run SereinBar        # 不生成 .app 包，通知功能关闭
swift test
```

## 内置自动更新

SereinBar 可从 `RainYangty/SereinBar` 的 [GitHub Releases](https://github.com/RainYangty/SereinBar/releases) 自动更新：

- **后台检查**：开启「设置 → 软件更新 → 自动检查更新」（默认开启）后，SereinBar 约每 6 小时静默检查一次新的正式版本。草稿、预发布版本以及带 `-rc` / `-beta` 的标签都会被忽略，后台检查失败也不会向用户显示错误。
- **手动检查**：点击设置中的「**检查更新**」可立即检查，并显示已是最新版本或错误信息；旁边的箭头按钮可打开 GitHub 发布页。发现新版本时，控制台也会显示带一键安装按钮的横幅。
- **校验下载**：更新程序会下载 `SereinBar-macos-arm64.zip`，按同一 Release 的 `SHA256SUMS.txt` 校验 SHA-256，解压后再执行代码签名验证（`codesign --verify --deep --strict`）。
- **一键安装并重启**：当 SereinBar 运行在可写的 `.app` 位置时，会就地替换应用包并自动重启；否则会在访达中显示已验证的应用，方便你拖入「应用程序」。

## 工作原理

```
Sources/SereinBar/
├── App/
│   ├── AppState.swift          @MainActor ObservableObject：刷新循环、Hook 接线、合并、通知
│   └── SereinBarApp.swift @main NSApplication (.accessory) + AppDelegate
├── Models/
│   ├── AgentModels.swift       AgentKind（30 个代理类别 + 别名）、AgentRunState、AgentStatusItem、HookEventPayload、DashboardSnapshot、配额
│   ├── ActiveSlotAllocator.swift、CompletionFlashTracker.swift、LivelyStatusCopy.swift
├── Protocols/
│   └── CollectorProtocols.swift  采集器 / 服务端 / 合并器协议 + 快照 DTO
├── Collectors/
│   ├── HookServer.swift        供代理 Hook 使用的回环 HTTP 服务端（默认 127.0.0.1:47321）
│   ├── StatusMerger.swift      将 Hook 事件与网关元数据合并为 DashboardSnapshot
│   ├── HookInstaller.swift     本地 Agent 检测 + 一键 Hook / 插件自动导入器
│   │                           （11 个目标：导入 / 更新 / 移除）+ 可复制片段
│   ├── MagpieCollector.swift   仅读取元数据的 Magpie 状态（在线情况、今日 token 数、配额告警）
│   └── ProcessProbe.swift      旧版进程探测逻辑，实时模式下不使用（仅测试使用）
├── UI/
│   ├── MenuBarController.swift   NSStatusItem 实时环形指示器、弹出式控制台、右键菜单
│   ├── DashboardView.swift       代理控制台 + 设置 / Hook 导入 / 更新视图
│   └── VisualEffects.swift       玻璃特效、品牌图标、格式化工具
└── Updates/
    └── ReleaseUpdater.swift      GitHub Releases 更新程序：语义化版本、SHA-256 与代码签名校验
Tests/SereinBarTests/       针对 Hook、合并器、安装器、更新器、UI 辅助功能的单元测试
Scripts/build_app.sh             release 构建 + ad-hoc 签名的 .app 包（将 serein-bar 打包进 Resources）
Plugins/serein-bar/        Hook 上报器子模块，随 SereinBar.app 打包以支持一键导入
```

1. `HookServer` 会保留活跃 Hook 记录 600 秒、错误记录 60 秒、idle/completed 事件 15 秒。`Stop` 会立刻替换掉对应的活跃记录。
2. `StatusMerger` 会隐藏子代理行，并把它们的父代理显示为 delegating，直到所有子代理结束；审批状态具有最高优先级。父会话 ID 能在 Hook 过期或存在并发会话时让同一个父代理保持在同一个槽位上。
3. 刷新每秒执行一次，并在收到 Hook 后立即触发一次。实时模式只读取 Hook 事件以及仅含元数据的 Magpie 状态。
4. `AppState` 发布 `DashboardSnapshot`，环形指示器与控制台随之响应式更新；当以 `.app` 包的形式运行时，进入 `waitingApproval` / `error` 状态的转换会发送一条 UserNotification。
5. `HookInstaller` 检测本地已安装的 Agent（配置目录、`PATH` 中的命令行工具、`/Applications`），并为 11 个受支持目标合并、更新或移除 SereinBar 管理的 Hook；它直接从 `Contents/Resources/serein-bar/` 读取内置插件。

`AppState` 通过初始化器接收其协作对象，以便测试注入 mock。
`notificationsEnabled` 与环形指示器的扇区配色会持久化保存在 `UserDefaults.standard` 中。

## 手动安装（可选 / 无界面）

常规安装请直接使用上方的内置导入器 —— 它覆盖全部 11 个目标，并让 SereinBar 的条目保持同步。
以下步骤仅适用于独立、无界面或自定义环境，或导入器未检测到的 Agent。上报器位于
`Plugins/serein-bar` 子模块中，各代理的详细说明见
[`Plugins/serein-bar/README.zh-CN.md`](Plugins/serein-bar/README.zh-CN.md)。简要步骤如下：

```sh
mkdir -p ~/.config/serein-bar
install -m 755 Plugins/serein-bar/scripts/report_status.py ~/.config/serein-bar/report_status.py
```

- **Antigravity**：把子模块复制到 `~/.gemini/config/plugins/serein-bar`，其中的 `hooks.json` 会自动运行随附的脚本。
- **Codex**：把 Codex 片段合并进 `~/.codex/hooks.json`，然后完成一次 Hook 信任确认（见下文）。
- **Claude Code**：把 Claude Code 片段合并进 `~/.claude/settings.json`。
- **Gemini CLI / Cursor / Windsurf / GitHub Copilot CLI / Cline / Qwen Code / Droid**：把对应 Hook 合并进上方列出的目标路径（或直接交给内置导入器）；**OpenCode** 只需 `~/.config/opencode/plugins/serein-bar.js`。
- **DeepSeek（`dsh`）**：在你的 `dsh` Hook 配置中注册同样的命令，并加上 `--agent deepseekHarness`。

### Codex Hook 信任机制

Codex CLI `0.177+` 将 `hooks` 作为 `stable` 功能提供，并移除了 `plugin_hooks`，因此
SereinBar 的 Hook 是注册在 `~/.codex/hooks.json` 中的（不再打包为 Codex 插件）。
新添加的 Hook 需要**一次性信任批准**：先交互式运行一次 `codex` 并接受 Hook 信任提示，
之后 Codex 会把 `trusted_hash` 写入 `~/.codex/config.toml` 的 `[hooks.state]` 下。自那以后，
无论交互式 `codex` 还是非交互式 `codex exec` 都会自动运行这些 Hook，无需额外参数。
若要在交互式信任之前就以自动化方式运行 `codex exec`，请显式传入 `--dangerously-bypass-hook-trust`。

### Antigravity 等待审批监听器

Antigravity 的原生 Hook 没有单独的 `PermissionRequest` 事件，因此
`Plugins/serein-bar/scripts/report_status.py` 会在 `PreToolUse` 期间派生出
一个轻量、脱离父进程、只读的监听器。它每 `0.25 s` 轮询一次当前会话的 SQLite 数据库
（`steps.status == 9`），并在 `PostToolUse` / `Stop` 时立刻取消，从而通过 HTTP 上报
`waitingApproval`。因此 macOS 端的 `SereinBar` 应用始终保持 100% 的纯 Hook 接收方定位。

应用的 **设置 → Hook / 插件导入** 卡片可一键导入全部 11 个目标，并在 *手动复制 / 测试命令*
中提供可复制的 Claude Code / Codex 片段与测试用 `curl` 命令。
对于其他任意代理，只需按
`--agent NAME --event EVENT [--session-id ID]` 的方式调用该脚本即可。

### Hook 服务端 API

服务端只监听 `127.0.0.1:47321`。

```bash
curl -s http://127.0.0.1:47321/health
# {"ok":true,"service":"SereinBar"}

curl -s -X POST http://127.0.0.1:47321/event \
  -H 'Content-Type: application/json' \
  -d '{"agent":"claudeCode","state":"waitingApproval","toolName":"Bash","detail":"Test event"}'
```

请求体字段：`agent`（可用别名：`claude`/`cc`、`codex`、`antigravity`/`agy`、`opencode`/`oc`、
`vscode`/`code`、`deepseek`/`dsh`、`gemini`/`geminicli`、`cursor`/`cursor-agent`、
`windsurf`、`copilot`/`githubcopilot`、`cline`、`qwen`/`qwencode`、`droid`/`factory`、
`zed`、`kimi`/`kimicode`、`minimax`/`minimaxcode`、`devin`、`goose`、`pi`、`crush`、
`openclaw`、`grok`、`mistral`/`vibe`、`jetbrains`/`air`、`qoder`、`codebuddy`、
`hermes`、`rex`、`magpie`）、`state`（`waitingApproval`、`delegating`、`toolCalling`、
`running`、`error`、`idle`；诸如 `permission_prompt`、`preToolUse`、`agentStop`、
`errorOccurred`、`sessionEnd`、`start`、`stop` 等 Hook 变体名称会被自动映射）、
可选的 `projectPath`、`toolName`、`detail`、`sessionId`、`timestamp`，以及委派标记
`parentAgent` / `parentSessionId`。未知路由返回 404，格式错误的请求体返回 400。

### 父级标记委派

为子进程的**整个生命周期**（包括 `Stop` 事件）设置 `SEREIN_PARENT_AGENT`（以及可选的
`SEREIN_PARENT_SESSION`）：

```sh
SEREIN_PARENT_AGENT=antigravity SEREIN_PARENT_SESSION="$conversation_id" codex exec "Review the changes"
```

这样子进程会被上报为父代理的子代理，而不会占用独立槽位。

## Magpie 状态

Magpie 是可选且被动的 —— 无需在 SereinBar 内做任何配置。实时模式下只读取轻量元数据：
网关可达性（`127.0.0.1:3425`）、来自 `GET /v1/magpie/usage?period=today` 的今日 token 总数，
以及来自 `~/.config/magpie/quotas.json` 的配额数据（用于低配额告警横幅）。
若网关不可用，token 总数默认为零。

## 多智能体协作分工

本项目由多个 AI 模型协同设计与开发完成：

- **Gemini Neon**：负责整体架构设计、任务拆解、问题排查与最终验收
- **ChatGPT 6.3（`gpt-6.3-astra`）**：负责 Swift / SwiftUI 客户端、Python 插件核心实现与单元测试
- **DeepSeek V4.1 Flash**：负责工作区整理、双语文档编写与 README 维护

## 开源协议与第三方图标版权声明

- **项目源码**：采用 **GNU Affero General Public License v3.0 or later（`AGPL-3.0-or-later`）** 开源，详见 [LICENSE](LICENSE)。
- **第三方品牌图标与商标**：**明确不受 AGPL-3.0-or-later 协议涵盖与授权。** 本项目中展示或引用的各第三方品牌标识、矢量图标及商标（包括但不限于 Google / Gemini / Antigravity、OpenAI / Codex、Anthropic / Claude、DeepSeek、OpenCode、VS Code、Magpie、Rex 及 Apple SF Symbols）均已有各自明确的版权与商标归属，仍归其各自权利方独有，仅用于状态识别与兼容展示，不代表本项目与上述任何机构存在官方关联或背书。详见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
