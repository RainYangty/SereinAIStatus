[English](README.md) | [简体中文](README.zh-CN.md)

<img src="docs/images/app-icon.png" width="92" alt="SereinBar">

# SereinBar

A native Swift/SwiftUI macOS 14+ menu bar app that visualizes local AI coding agents in real time:
a DuoBar-style **menu bar ring** plus a floating **Liquid Glass capsule console**.
SereinBar recognizes **30 AI Agent categories** with dedicated brand icons — including Claude Code,
Codex, Antigravity, OpenCode, Gemini CLI, Cursor, Windsurf, GitHub Copilot CLI, Cline, Qwen Code,
Droid, Zed, DeepSeek Harness, Kimi Code, MiniMax Code, Devin, Goose, Pi, Crush, OpenClaw, Grok,
Mistral Vibe, JetBrains Air, Qoder, CodeBuddy, Hermes Agent, VS Code, Rex and Magpie — and bundles a
**built-in one-click Hook / Plugin auto-importer** for 11 hook/plugin-capable targets.

SereinBar is **pure Hook-driven**: agents report their own lifecycle events
(`running`, `tool_calling`, `delegating`, `waitingApproval`, `idle`, `error`) to a
loopback HTTP listener, and the app renders only agents that are currently active.
Idle and offline agents are omitted; when nothing is running the console shows a
sparkles empty state and the ring shows the same symbol. There is no Notch HUD and
no third-party dependencies — only Foundation, AppKit, SwiftUI, Network and UserNotifications.

## Preview

![SereinBar Menu Bar Ring States](docs/images/menubar-states.png)

![SereinBar Floating Liquid Glass Console](docs/images/console-preview.png)

## Built-in one-click Hook / Plugin import (recommended)

`SereinBar.app` bundles the `serein-bar` plugin and `report_status.py` inside the app bundle
(`Contents/Resources/serein-bar/`), so **no manual copying, cloning or script installation is
required**.

1. Open **SereinBar → Settings** (the gear button in the console's bottom action bar).
2. Find the **Hook / 插件导入 (Hook / Plugin Import)** card. SereinBar automatically detects which
   supported agents are installed on your Mac (config folder, CLI on `PATH`, or macOS app in
   `/Applications`) and lists **only the locally detected options**.
3. Click **导入 (Import)** / **更新 (Update)** for a single agent, or **全部导入 (Import All)** to
   configure every detected agent at once.

Every import is safe and reversible:

- **Merges instead of overwriting** — existing user settings and other tools' hooks (such as Rex)
  are preserved; SereinBar only manages entries that point at
  `~/.config/serein-bar/report_status.py` (or its own generated plugin files).
- **Idempotent, zero duplicates** — re-running **更新 (Update)** replaces only SereinBar's own
  hook entry in place, so the same event is never registered twice.
- **One-click removal** — installed targets show a `×` button that removes just the
  SereinBar-managed hooks, plugin files and scripts.
- **Manual snippets still available** — expand *手动复制 / 测试命令* for copy-ready Claude Code /
  Codex snippets and test `curl` commands.

### 11 auto-importable Hook / Plugin targets

| # | Agent | Target path | Notes |
|---|---|---|---|
| 1 | **Antigravity** | `~/.gemini/config/plugins/serein-bar/` | Installs the full plugin (`plugin.json`, `hooks.json`, `assets/logo.svg`, `scripts/report_status.py`) |
| 2 | **Claude Code** | `~/.claude/settings.json` | Merges the full Claude Code lifecycle hook set |
| 3 | **Codex** | `~/.codex/hooks.json` | Newly added hooks need a one-time trust prompt on Codex 0.177+ (see below) |
| 4 | **OpenCode** | `~/.config/opencode/plugins/serein-bar.js` | Zero-dependency native ESM plugin — no reporter script needed |
| 5 | **Gemini CLI** | `~/.gemini/settings.json` | `SessionStart`, `BeforeAgent`, `BeforeTool`, `AfterTool`, `Notification`, `AfterAgent`, `SessionEnd` |
| 6 | **Cursor** | `~/.cursor/hooks.json` | `beforeSubmitPrompt`, `preToolUse`, `postToolUse`, `stop` |
| 7 | **Windsurf** | `~/.codeium/windsurf/hooks.json` | `pre_user_prompt`, `pre_run_command` / `post_run_command`, `pre_write_code` / `post_write_code`, `post_cascade_response` |
| 8 | **GitHub Copilot CLI** | `~/.copilot/hooks/serein-bar.json` | Supports `userPromptSubmitted`, `preToolUse`, `postToolUse`, `agentStop`, `subagentStop`, `errorOccurred`, `sessionEnd` |
| 9 | **Cline** | `~/Documents/Cline/Hooks/` | Writes executable `TaskStart`, `PreToolUse`, `PostToolUse`, `TaskComplete` hook scripts; never overwrites user-authored scripts |
| 10 | **Qwen Code** | `~/.qwen/settings.json` | Claude-style lifecycle hook set |
| 11 | **Droid** | `~/.factory/settings.json` | Claude-style lifecycle hook set |

For hook-based targets SereinBar also installs the shared reporter to
`~/.config/serein-bar/report_status.py` (mode `755`); OpenCode uses its self-contained ESM plugin
instead. Codex CLI `0.177+` keeps hooks in `~/.codex/hooks.json` and requires a one-time trust
approval — run interactive `codex` once and accept the prompt.

Beyond these 11 import targets, SereinBar recognizes **30 AI Agent categories** with dedicated
brand icons for the ring, console and hook server — including Zed, DeepSeek Harness, Kimi Code,
MiniMax Code, Devin, Goose, Pi, Crush, OpenClaw, Grok, Mistral Vibe, JetBrains Air, Qoder,
CodeBuddy, Hermes Agent, VS Code, Rex, Magpie and more.

## Don't know how to set it up? Let your AI do it (optional)

Most people do not need this: once SereinBar is running, just open **Settings → Hook / 插件导入**
and click **全部导入 (Import All)**. For a headless Mac, a custom setup, or an agent the importer
does not cover, copy this prompt into an agent that can run commands on your Mac, such as
Antigravity, Codex, Claude Code or DeepSeek.

```text
Install and launch SereinBar on my Mac and configure my installed AI agents.

1. Download SereinBar-macos-arm64.zip and SHA256SUMS.txt from GitHub Releases,
   verify the checksum, unzip and launch SereinBar.app. To build from source
   instead, run git clone --recursive https://github.com/RainYangty/SereinBar.git
   and ./Scripts/build_app.sh --open from the repo root. The app bundle already
   ships the serein-bar plugin and report_status.py, so no plugin clone is needed.
2. Prefer the built-in importer: open SereinBar → Settings → Hook / 插件导入
   (Hook / Plugin Import). It lists only the supported agents detected locally;
   click 全部导入 (Import All), or 导入 / 更新 (Import / Update) per agent.
3. Only if an agent is not detected or you need a headless/custom setup:
   read Plugins/serein-bar/README.md, install
   Plugins/serein-bar/scripts/report_status.py as
   ~/.config/serein-bar/report_status.py with mode 755, then merge that agent's
   hooks config (e.g. ~/.claude/settings.json, ~/.codex/hooks.json,
   ~/.gemini/config/plugins/serein-bar/). Back up files before editing,
   preserve existing settings and other tools' hooks, avoid duplicates
   and ask me about conflicts.
4. Remind me to run codex interactively once to review and trust the new hooks.
5. Check http://127.0.0.1:47321/health for ok=true and service=SereinBar.
   Report the result, files changed and any steps I still need to take.
```

## Clone (only for source builds)

Release downloads of `SereinBar.app` already include the bundled plugin — you do not need to clone
anything to use the one-click importer. For source builds, the agent reporter lives in the
`Plugins/serein-bar` submodule:

```bash
git clone --recursive https://github.com/RainYangty/SereinBar.git
# or, in an existing checkout:
git submodule update --init --recursive
```

## Build & run

GitHub Actions (`.github/workflows/ci-release.yml`) is **tag-driven** and no longer builds on every push to `main`: it runs only when a version tag such as `v0.2.0` is pushed, or when the workflow is manually dispatched (`workflow_dispatch`) with a version tag. Each run tests the project, builds `SereinBar-macos-arm64.zip` and `SHA256SUMS.txt`, and publishes a GitHub Release for that tag. On Apple silicon, download a version from [Releases](https://github.com/RainYangty/SereinBar/releases) — or let the [built-in updater](#built-in-auto-update) do it for you.

Requirements: macOS 14+, Xcode command line tools (Swift 5.10+).

```bash
./Scripts/build_app.sh --open                  # release build + ad-hoc signed build/SereinBar.app
./Scripts/build_app.sh --version 0.2.0 --open  # stamp a specific version (or SEREIN_VERSION=0.2.0)
swift test                                     # unit tests
```

`build_app.sh` runs `swift build -c release`, assembles `build/SereinBar.app`
(`LSUIElement = true`, bundle id `com.serein.bar`), bundles the runtime
`serein-bar` plugin into `Contents/Resources/serein-bar/`, ad-hoc signs it and
optionally opens it. `CFBundleShortVersionString` comes from `--version` (or the
`SEREIN_VERSION` environment variable), falling back to the latest git tag, or
`0.1.0` when there is none. The app lives only in the menu bar; quit it from the
right-click status item menu.

For development:

```bash
swift build
swift run SereinBar        # no .app bundle, notifications disabled
swift test
```

## Built-in auto-update

SereinBar updates itself from [GitHub Releases](https://github.com/RainYangty/SereinBar/releases)
of `RainYangty/SereinBar`:

- **Background checks** — when the *自动检查更新* toggle in Settings (软件更新) is on
  (the default), SereinBar quietly checks for a newer stable release about every 6 hours.
  Drafts, prereleases and `-rc` / `-beta` tags are ignored, and a failed background check
  never surfaces an error.
- **Manual check** — the **检查更新** (Check for Updates) button in Settings checks right away
  and reports either the latest version or the error; the arrow button opens the Releases page.
  When a newer release is found, the console shows a banner with a one-click install button.
- **Verified download** — the updater downloads `SereinBar-macos-arm64.zip`, verifies its SHA-256
  against `SHA256SUMS.txt` from the same release, unpacks it, and checks the code signature
  (`codesign --verify --deep --strict`) before installing anything.
- **One-click install & relaunch** — when SereinBar runs from a writable `.app` location it swaps
  the bundle in place and relaunches itself; otherwise it reveals the verified app in Finder so
  you can drag it into *Applications*.

## How it works

```
Sources/SereinBar/
├── App/
│   ├── AppState.swift          @MainActor ObservableObject: refresh loop, hook wiring, merge, notifications
│   └── SereinBarApp.swift @main NSApplication (.accessory) + AppDelegate
├── Models/
│   ├── AgentModels.swift       AgentKind (30 agent categories + aliases), AgentRunState, AgentStatusItem, HookEventPayload, DashboardSnapshot, quotas
│   ├── ActiveSlotAllocator.swift, CompletionFlashTracker.swift, LivelyStatusCopy.swift
├── Protocols/
│   └── CollectorProtocols.swift  collector / server / merger protocols + snapshot DTOs
├── Collectors/
│   ├── HookServer.swift        loopback HTTP server (default 127.0.0.1:47321) for agent hooks
│   ├── StatusMerger.swift      merges hook events and gateway metadata into a DashboardSnapshot
│   ├── HookInstaller.swift     built-in local agent detection + one-click Hook / plugin auto-importer
│   │                           (11 targets: install / update / remove) + copy-ready snippets
│   ├── MagpieCollector.swift   metadata-only Magpie status (online, today's tokens, quota warning)
│   └── ProcessProbe.swift      legacy process detection, unused in live mode (tests only)
├── UI/
│   ├── MenuBarController.swift   NSStatusItem live ring, popover console, right-click menu
│   ├── DashboardView.swift       agent console + settings/hook-import/update views
│   └── VisualEffects.swift       glass effects, brand icons, formatters
└── Updates/
    └── ReleaseUpdater.swift      GitHub Releases updater: semantic versions, SHA-256 + code signature checks
Tests/SereinBarTests/       unit tests for hooks, merger, installer, updater, UI helpers
Scripts/build_app.sh             release build + ad-hoc signed .app bundle (bundles serein-bar into Resources)
Plugins/serein-bar/        hook reporter submodule, packaged into SereinBar.app for one-click import
```

1. `HookServer` retains active hooks for 600 s, errors for 60 s and idle/completed events for 15 s. `Stop` replaces the active record immediately.
2. `StatusMerger` hides children and shows their parent as delegating until all children finish. Approval takes priority. A parent session ID keeps the same slot across hook expiry or concurrent sessions.
3. Refresh runs every second and immediately after a hook. Live mode reads only hook events plus metadata-only Magpie status.
4. `AppState` publishes the `DashboardSnapshot`; the ring and console update reactively, and transitions into `waitingApproval` / `error` post a UserNotification when running from a `.app` bundle.
5. `HookInstaller` detects locally installed agents (config folder, CLI on `PATH`, `/Applications`) and merges, updates or removes SereinBar-managed hooks for the 11 supported targets, reading the bundled plugin from `Contents/Resources/serein-bar/`.

`AppState` takes its collaborators through its initializer so tests can inject mocks.
`notificationsEnabled` and ring sector colors persist in `UserDefaults.standard`.

## Manual installation (optional / headless)

Normal installs should use the built-in importer above — it covers all 11 targets and keeps
SereinBar's entries in sync. The steps below remain for standalone, headless or custom setups, or
for agents the importer does not detect. The reporter is the `Plugins/serein-bar` submodule — see
[`Plugins/serein-bar/README.md`](Plugins/serein-bar/README.md) for per-agent details. In short:

```sh
mkdir -p ~/.config/serein-bar
install -m 755 Plugins/serein-bar/scripts/report_status.py ~/.config/serein-bar/report_status.py
```

- **Antigravity**: copy the submodule to `~/.gemini/config/plugins/serein-bar`; its `hooks.json` runs the bundled script automatically.
- **Codex**: merge the Codex snippet into `~/.codex/hooks.json`, then approve the hooks once (see below).
- **Claude Code**: merge the Claude Code snippet into `~/.claude/settings.json`.
- **Gemini CLI / Cursor / Windsurf / GitHub Copilot CLI / Cline / Qwen Code / Droid**: merge the equivalent hooks into the target path listed above (or let the built-in importer do it); **OpenCode** only needs `~/.config/opencode/plugins/serein-bar.js`.
- **DeepSeek (`dsh`)**: register the same command with `--agent deepseekHarness` in your `dsh` hook config.

### Codex hook trust

Codex CLI `0.177+` ships `hooks` as `stable` and has removed `plugin_hooks`, so
SereinBar hooks are registered in `~/.codex/hooks.json` (not packaged as a
Codex plugin). Newly added hooks require a **one-time trust approval**: run
interactive `codex` once and accept the hook trust prompt, after which Codex
writes `trusted_hash` into `~/.codex/config.toml` under `[hooks.state]`. From
then on both interactive `codex` and non-interactive `codex exec` run the hooks
automatically with no extra flags. For automated `codex exec` runs before
interactive trust, pass `--dangerously-bypass-hook-trust` explicitly.

### Antigravity waiting-approval watcher

Antigravity's native hooks include no separate `PermissionRequest` event, so
`Plugins/serein-bar/scripts/report_status.py` spawns a lightweight,
detached, read-only watcher during `PreToolUse`. It polls the active
conversation's SQLite database (`steps.status == 9`) every `0.25 s` and is
cancelled immediately on `PostToolUse` / `Stop`, reporting `waitingApproval`
over HTTP. The macOS `SereinBar` app therefore remains a 100% pure Hook
receiver.

The app's **Settings → Hook / 插件导入** card can import all 11 targets in one click, and also
exposes copy-ready Claude Code / Codex snippets plus test `curl` commands under
*手动复制 / 测试命令*. For any other agent, invoke the script with
`--agent NAME --event EVENT [--session-id ID]`.

### Hook server API

The server listens on `127.0.0.1:47321` only.

```bash
curl -s http://127.0.0.1:47321/health
# {"ok":true,"service":"SereinBar"}

curl -s -X POST http://127.0.0.1:47321/event \
  -H 'Content-Type: application/json' \
  -d '{"agent":"claudeCode","state":"waitingApproval","toolName":"Bash","detail":"Test event"}'
```

Payload: `agent` (aliases: `claude`/`cc`, `codex`, `antigravity`/`agy`, `opencode`/`oc`,
`vscode`/`code`, `deepseek`/`dsh`, `gemini`/`geminicli`, `cursor`/`cursor-agent`,
`windsurf`, `copilot`/`githubcopilot`, `cline`, `qwen`/`qwencode`, `droid`/`factory`,
`zed`, `kimi`/`kimicode`, `minimax`/`minimaxcode`, `devin`, `goose`, `pi`, `crush`,
`openclaw`, `grok`, `mistral`/`vibe`, `jetbrains`/`air`, `qoder`, `codebuddy`,
`hermes`, `rex`, `magpie`), `state` (`waitingApproval`, `delegating`, `toolCalling`,
`running`, `error`, `idle`; hook variants such as `permission_prompt`, `preToolUse`,
`agentStop`, `errorOccurred`, `sessionEnd`, `start`, `stop` are mapped automatically),
optional `projectPath`, `toolName`, `detail`, `sessionId`, `timestamp`, and delegation
tags `parentAgent` / `parentSessionId`. Unknown routes return 404; malformed payloads
return 400.

### Parent-tag delegation

Set `SEREIN_PARENT_AGENT` (and optionally `SEREIN_PARENT_SESSION`) on a child
process for its entire lifetime, including `Stop`:

```sh
SEREIN_PARENT_AGENT=antigravity SEREIN_PARENT_SESSION="$conversation_id" codex exec "Review the changes"
```

The child is reported as a subagent of the parent instead of taking its own slot.

## Magpie status

Magpie is optional and passive — no configuration is needed inside SereinBar.
In live mode only lightweight metadata is read: gateway reachability
(`127.0.0.1:3425`), today's token total from `GET /v1/magpie/usage?period=today`,
and quota data from `~/.config/magpie/quotas.json` for the low-quota warning banner.
If the gateway is unavailable the total defaults to zero.

## Built with Multi-Agent Collaboration

This project was designed and built through a multi-agent workflow:

- **Gemini Neon** — architecture design, task decomposition, debugging, and final review
- **ChatGPT 6.3 (`gpt-6.3-astra`)** — Swift / SwiftUI & Python implementation and test engineering
- **DeepSeek V4.1 Flash** — repository cleanup, bilingual documentation, and README authoring

## License & Third-Party Trademarks

- **Source Code**: Licensed under the **GNU Affero General Public License v3.0 or later (`AGPL-3.0-or-later`)** — see [LICENSE](LICENSE).
- **Third-Party Brand Icons & Trademarks**: **Explicitly excluded from AGPL-3.0-or-later.** All third-party brand logos, icons, and trademarks rendered or referenced by this project (including Google / Gemini / Antigravity, OpenAI / Codex, Anthropic / Claude, DeepSeek, OpenCode, VS Code, Magpie, Rex, and Apple SF Symbols) already have their own copyright and trademark ownership, remain the sole property of their respective owners, and are used strictly for identification and compatibility purposes. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). This project is not affiliated with or endorsed by any of those entities.
