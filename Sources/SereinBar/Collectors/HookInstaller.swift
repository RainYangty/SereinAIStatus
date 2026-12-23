//
//  HookInstaller.swift
//  SereinBar
//
//  Generates copy-paste hook snippets for Claude Code and Codex, and provides
//  the one-click, local-detection-first auto-importer used by the Settings UI
//  to install, update or remove SereinBar hooks/plugins for every major
//  hook/plugin-capable coding agent on this Mac.
//

import Foundation

// MARK: - Hook targets

public enum HookTarget: String, CaseIterable, Identifiable, Sendable, Hashable {
    case antigravity
    case claudeCode
    case codex
    case opencode
    case geminiCLI
    case cursor
    case windsurf
    case copilot
    case cline
    case qwenCode
    case droid

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .antigravity: return "Antigravity"
        case .claudeCode: return "Claude Code"
        case .codex: return "Codex"
        case .opencode: return "OpenCode"
        case .geminiCLI: return "Gemini CLI"
        case .cursor: return "Cursor"
        case .windsurf: return "Windsurf"
        case .copilot: return "GitHub Copilot CLI"
        case .cline: return "Cline"
        case .qwenCode: return "Qwen Code"
        case .droid: return "Droid"
        }
    }

    public var agentKind: AgentKind {
        switch self {
        case .antigravity: return .antigravity
        case .claudeCode: return .claudeCode
        case .codex: return .codex
        case .opencode: return .opencode
        case .geminiCLI: return .geminiCLI
        case .cursor: return .cursor
        case .windsurf: return .windsurf
        case .copilot: return .copilot
        case .cline: return .cline
        case .qwenCode: return .qwenCode
        case .droid: return .droid
        }
    }
}

public struct HookTargetStatus: Equatable, Sendable {
    public let target: HookTarget
    public let installed: Bool
    public let configPath: String
    /// True when the agent appears to be installed locally (config dir, CLI or app).
    public let detected: Bool
    /// True when hooks are written on disk but still require interactive user trust (e.g. Codex 0.177+).
    public let needsTrust: Bool
    /// Short warning badge such as "待信任" or "已禁用"; nil when the hook is healthy.
    public let warningLabel: String?
    /// Detailed explanation shown in the row tooltip.
    public let warningDetail: String?

    public init(
        target: HookTarget,
        installed: Bool,
        configPath: String,
        detected: Bool = false,
        needsTrust: Bool = false,
        warningLabel: String? = nil,
        warningDetail: String? = nil
    ) {
        self.target = target
        self.installed = installed
        self.configPath = configPath
        self.detected = detected
        self.needsTrust = needsTrust
        self.warningLabel = warningLabel
        self.warningDetail = warningDetail
    }
}

public enum HookInstallerError: LocalizedError, Equatable {
    case pluginSourceNotFound
    case invalidJSON(String)
    case ioFailed(String)

    public var errorDescription: String? {
        switch self {
        case .pluginSourceNotFound:
            return "未找到内置的 SereinBar 插件文件，请重新安装应用。"
        case .invalidJSON(let detail):
            return "Hook 配置文件不是有效的 JSON：\(detail)"
        case .ioFailed(let detail):
            return "读写 Hook 配置失败：\(detail)"
        }
    }
}

// MARK: - HookInstaller

public enum HookInstaller {

    public static let defaultPort: UInt16 = 47321

    /// Commands containing either marker are considered SereinBar-managed.
    private static let managedCommandMarkers = [
        "serein-bar/report_status.py",
        "serein-ai-status/report_status.py"
    ]

    private static let claudeEvents = [
        "SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse",
        "PostToolUseFailure", "PermissionRequest", "Notification", "Stop",
        "SubagentStart", "SubagentStop", "SessionEnd"
    ]

    private static let codexEvents = [
        "SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "Stop"
    ]

    private static let geminiEvents = [
        "SessionStart", "BeforeAgent", "BeforeTool", "AfterTool",
        "Notification", "AfterAgent", "SessionEnd"
    ]

    private static let cursorEvents = [
        "sessionStart", "beforeSubmitPrompt", "beforeShellExecution", "afterShellExecution",
        "beforeMCPExecution", "afterMCPExecution", "beforeReadFile", "afterFileEdit",
        "stop", "sessionEnd"
    ]

    private static let windsurfEvents = [
        "pre_user_prompt", "pre_run_command", "post_run_command",
        "pre_write_code", "post_write_code", "post_cascade_response"
    ]

    private static let copilotEvents = [
        "sessionStart", "userPromptSubmitted", "preToolUse", "postToolUse",
        "agentStop", "subagentStop", "errorOccurred", "sessionEnd"
    ]

    private static let clineEvents = [
        "TaskStart", "TaskResume", "PreToolUse", "PostToolUse", "TaskComplete", "TaskCancel"
    ]

    private static let qwenEvents = [
        "SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "Stop", "SessionEnd"
    ]

    private static let droidEvents = [
        "SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "Stop", "SessionEnd"
    ]

    private static let openCodeManagedMarker = "// serein-bar-managed"
    private static let clineManagedMarker = "# serein-bar-managed"

    /// Default macOS applications folder used for local agent detection.
    public static let defaultApplicationsDirectory = URL(fileURLWithPath: "/Applications", isDirectory: true)

    /// Standard executable lookup locations: current `PATH` plus common Homebrew,
    /// system and per-user bin folders.
    public static func defaultExecutableSearchPaths(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> [String] {
        let environmentPath = ProcessInfo.processInfo.environment["PATH"] ?? ""
        let environmentPaths = environmentPath
            .split(separator: ":")
            .map { String($0) }
        let systemPaths = [
            "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"
        ]
        let userPaths = [".local/bin", ".bun/bin", ".npm-global/bin"].map {
            homeDirectory.appendingPathComponent($0, isDirectory: true).path
        }
        var seen = Set<String>()
        return (environmentPaths + systemPaths + userPaths).filter { seen.insert($0).inserted }
    }

    /// Resolves an absolute `python3` executable for hook commands so agents that
    /// spawn hooks without a shell or with a minimal `PATH` can still run the reporter.
    public static func resolvedPythonPath(executableSearchPaths: [String]? = nil) -> String {
        let fileManager = FileManager.default
        for path in ["/usr/bin/python3", "/opt/homebrew/bin/python3", "/usr/local/bin/python3"]
        where fileManager.isExecutableFile(atPath: path) {
            return path
        }
        let searchPaths = executableSearchPaths ?? defaultExecutableSearchPaths()
        for directory in searchPaths {
            let candidate = URL(fileURLWithPath: directory).appendingPathComponent("python3").path
            if fileManager.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return "python3"
    }

    // MARK: - Public snippets

    /// Foreground curl command that exercises `POST /event` and prints the reply.
    public static func testCurlCommand(port: UInt16 = defaultPort) -> String {
        foregroundCurl(
            port: port,
            payload: #"{"agent":"claudeCode","state":"waitingApproval","toolName":"Bash","detail":"Test event from SereinBar"}"#
        )
    }

    /// JSON fragment ready to merge into `~/.claude/settings.json` under `"hooks"`.
    public static func claudeSnippet(port: UInt16 = defaultPort) -> String {
        snippet(agent: "claudeCode", port: port, extraEvents: ["Notification", "SessionEnd"])
    }

    public static func codexSnippet(port: UInt16 = defaultPort) -> String {
        snippet(agent: "codex", port: port)
    }

    private static func snippet(agent: String, port: UInt16, extraEvents: [String] = []) -> String {
        let events = ["SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "Stop"] + extraEvents
        var hooks: [String: Any] = [:]
        for event in events {
            let command = "SEREIN_HOOK_PORT=\(port) python3 ~/.config/serein-bar/report_status.py --agent \(agent) --event \(event)"
            hooks[event] = [["hooks": [["type": "command", "command": command]]]]
        }
        return prettyJSON(["hooks": hooks])
    }

    private static func foregroundCurl(port: UInt16, payload: String) -> String {
        "curl -s -X POST http://127.0.0.1:\(port)/event -H 'Content-Type: application/json' -d '\(payload)'"
    }

    // MARK: - Plugin source location

    /// Locates the bundled `serein-bar` plugin directory. Falls back to walking
    /// up from this source file for `swift run` / `swift test` builds.
    public static func defaultPluginSourceDirectory() -> URL? {
        let fileManager = FileManager.default
        let marker = "scripts/report_status.py"

        if let bundled = Bundle.main.resourceURL?.appendingPathComponent("serein-bar"),
           fileManager.fileExists(atPath: bundled.appendingPathComponent(marker).path) {
            return bundled
        }

        var directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        while true {
            let candidate = directory.appendingPathComponent("Plugins/serein-bar")
            if fileManager.fileExists(atPath: candidate.appendingPathComponent(marker).path) {
                return candidate
            }
            let parent = directory.deletingLastPathComponent()
            if parent.path == directory.path || directory.path == "/" {
                break
            }
            directory = parent
        }
        return nil
    }

    // MARK: - Paths

    private static func sharedScriptURL(homeDirectory: URL) -> URL {
        homeDirectory.appendingPathComponent(".config/serein-bar/report_status.py")
    }

    private static func antigravityPluginDirectory(homeDirectory: URL) -> URL {
        homeDirectory.appendingPathComponent(".gemini/config/plugins/serein-bar")
    }

    private static func openCodePluginURL(homeDirectory: URL) -> URL {
        homeDirectory.appendingPathComponent(".config/opencode/plugins/serein-bar.js")
    }

    private static func clineHooksDirectory(homeDirectory: URL) -> URL {
        homeDirectory.appendingPathComponent("Documents/Cline/Hooks", isDirectory: true)
    }

    private static func clineScriptURL(homeDirectory: URL, event: String) -> URL {
        clineHooksDirectory(homeDirectory: homeDirectory).appendingPathComponent(event)
    }

    private static func configURL(for target: HookTarget, homeDirectory: URL) -> URL {
        switch target {
        case .antigravity:
            return antigravityPluginDirectory(homeDirectory: homeDirectory)
                .appendingPathComponent("plugin.json")
        case .claudeCode:
            return homeDirectory.appendingPathComponent(".claude/settings.json")
        case .codex:
            return homeDirectory.appendingPathComponent(".codex/hooks.json")
        case .opencode:
            return openCodePluginURL(homeDirectory: homeDirectory)
        case .geminiCLI:
            return homeDirectory.appendingPathComponent(".gemini/settings.json")
        case .cursor:
            return homeDirectory.appendingPathComponent(".cursor/hooks.json")
        case .windsurf:
            return homeDirectory.appendingPathComponent(".codeium/windsurf/hooks.json")
        case .copilot:
            return homeDirectory.appendingPathComponent(".copilot/hooks/serein-bar.json")
        case .cline:
            return clineHooksDirectory(homeDirectory: homeDirectory)
        case .qwenCode:
            return homeDirectory.appendingPathComponent(".qwen/settings.json")
        case .droid:
            return homeDirectory.appendingPathComponent(".factory/hooks.json")
        }
    }

    // MARK: - Local detection

    /// Heuristic local detection: true when the agent's config directory, CLI
    /// binary or macOS application exists on this Mac.
    public static func isDetected(
        target: HookTarget,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        applicationsDirectory: URL = defaultApplicationsDirectory,
        executableSearchPaths: [String]? = nil
    ) -> Bool {
        let fileManager = FileManager.default
        let searchPaths = executableSearchPaths
            ?? defaultExecutableSearchPaths(homeDirectory: homeDirectory)

        func exists(_ relativePath: String) -> Bool {
            fileManager.fileExists(atPath: homeDirectory.appendingPathComponent(relativePath).path)
        }
        func hasBinary(_ names: String...) -> Bool {
            names.contains { name in
                searchPaths.contains { directory in
                    fileManager.fileExists(
                        atPath: URL(fileURLWithPath: directory).appendingPathComponent(name).path
                    )
                }
            }
        }
        func hasApp(_ name: String) -> Bool {
            fileManager.fileExists(
                atPath: applicationsDirectory.appendingPathComponent("\(name).app").path
            )
        }

        switch target {
        case .antigravity:
            return exists(".antigravity")
                || exists(".gemini/antigravity")
                || exists(".gemini/config/plugins")
                || hasApp("Antigravity")
        case .claudeCode:
            return exists(".claude") || hasBinary("claude")
        case .codex:
            return exists(".codex")
                || hasBinary("codex")
                || hasApp("Codex")
                || fileManager.fileExists(
                    atPath: applicationsDirectory
                        .appendingPathComponent("ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app")
                        .path
                )
        case .opencode:
            return exists(".config/opencode") || hasBinary("opencode") || hasApp("OpenCode")
        case .geminiCLI:
            return exists(".gemini/settings.json") || hasBinary("gemini")
        case .cursor:
            return exists(".cursor")
                || hasBinary("cursor", "cursor-agent")
                || hasApp("Cursor")
        case .windsurf:
            return exists(".codeium/windsurf") || hasApp("Windsurf")
        case .copilot:
            return exists(".copilot") || hasBinary("copilot")
        case .cline:
            return exists("Documents/Cline")
                || exists(".cline")
                || hasBinary("cline")
                || exists("Library/Application Support/Code/User/globalStorage/saoudrizwan.claude-dev")
        case .qwenCode:
            return exists(".qwen") || hasBinary("qwen")
        case .droid:
            return exists(".factory") || hasBinary("droid")
        }
    }

    /// Only the targets whose agents are actually present on this Mac,
    /// in `HookTarget.allCases` order.
    public static func detectedTargets(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        applicationsDirectory: URL = defaultApplicationsDirectory,
        executableSearchPaths: [String]? = nil
    ) -> [HookTarget] {
        HookTarget.allCases.filter { target in
            isDetected(
                target: target,
                homeDirectory: homeDirectory,
                applicationsDirectory: applicationsDirectory,
                executableSearchPaths: executableSearchPaths
            )
        }
    }

    // MARK: - Status

    public static func status(
        for target: HookTarget,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        applicationsDirectory: URL = defaultApplicationsDirectory,
        executableSearchPaths: [String]? = nil
    ) -> HookTargetStatus {
        let fileManager = FileManager.default
        let configURL = configURL(for: target, homeDirectory: homeDirectory)
        let installed: Bool

        switch target {
        case .antigravity:
            let directory = antigravityPluginDirectory(homeDirectory: homeDirectory)
            installed = fileManager.fileExists(atPath: directory.appendingPathComponent("plugin.json").path)
                && fileManager.fileExists(atPath: directory.appendingPathComponent("hooks.json").path)
                && fileManager.fileExists(atPath: directory.appendingPathComponent("scripts/report_status.py").path)
        case .opencode:
            installed = isManagedOpenCodePlugin(at: configURL)
        case .cline:
            installed = !managedClineScriptURLs(homeDirectory: homeDirectory).isEmpty
        case .claudeCode, .codex, .geminiCLI, .cursor, .windsurf, .copilot, .qwenCode, .droid:
            installed = fileManager.fileExists(atPath: sharedScriptURL(homeDirectory: homeDirectory).path)
                && containsManagedCommand(at: configURL)
        }

        var needsTrust = false
        var warningLabel: String?
        var warningDetail: String?
        if installed {
            switch target {
            case .codex:
                if codexHooksDisabled(homeDirectory: homeDirectory) {
                    warningLabel = "已禁用"
                    warningDetail = "~/.codex/config.toml 中已关闭 hooks 功能"
                } else if codexHooksNeedTrust(homeDirectory: homeDirectory) {
                    needsTrust = true
                    warningLabel = "待信任"
                    warningDetail = "Codex Hook 尚未在终端完成首次信任授权"
                }
            case .claudeCode:
                if hasDisableAllHooks(at: configURL) {
                    warningLabel = "已禁用"
                    warningDetail = "~/.claude/settings.json 中 disableAllHooks 为 true"
                }
            case .geminiCLI:
                if geminiHooksDisabled(at: configURL) {
                    warningLabel = "已禁用"
                    warningDetail = "~/.gemini/settings.json 中 hooksConfig.enabled 为 false"
                }
            case .qwenCode:
                if hasDisableAllHooks(at: configURL) {
                    warningLabel = "已禁用"
                    warningDetail = "~/.qwen/settings.json 中 disableAllHooks 为 true"
                }
            default:
                break
            }
        }

        return HookTargetStatus(
            target: target,
            installed: installed,
            configPath: configURL.path,
            detected: isDetected(
                target: target,
                homeDirectory: homeDirectory,
                applicationsDirectory: applicationsDirectory,
                executableSearchPaths: executableSearchPaths
            ),
            needsTrust: needsTrust,
            warningLabel: warningLabel,
            warningDetail: warningDetail
        )
    }

    public static func allStatuses(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        applicationsDirectory: URL = defaultApplicationsDirectory,
        executableSearchPaths: [String]? = nil
    ) -> [HookTarget: HookTargetStatus] {
        Dictionary(uniqueKeysWithValues: HookTarget.allCases.map { target in
            (target, status(
                for: target,
                homeDirectory: homeDirectory,
                applicationsDirectory: applicationsDirectory,
                executableSearchPaths: executableSearchPaths
            ))
        })
    }

    // MARK: - Install

    public static func install(
        target: HookTarget,
        port: UInt16 = defaultPort,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        pluginSourceDirectory: URL? = nil,
        executableSearchPaths: [String]? = nil
    ) throws {
        // OpenCode's plugin is fully self-contained ESM and needs no reporter script.
        if target == .opencode {
            try installOpenCodePlugin(homeDirectory: homeDirectory, port: port)
            return
        }

        let fileManager = FileManager.default
        guard let source = pluginSourceDirectory ?? defaultPluginSourceDirectory() else {
            throw HookInstallerError.pluginSourceNotFound
        }
        let sourceScript = source.appendingPathComponent("scripts/report_status.py")
        guard fileManager.fileExists(atPath: sourceScript.path) else {
            throw HookInstallerError.pluginSourceNotFound
        }

        // Shared reporter script used by the hook commands.
        try copyFile(
            from: sourceScript,
            to: sharedScriptURL(homeDirectory: homeDirectory),
            executable: true
        )

        let pythonPath = resolvedPythonPath(executableSearchPaths: executableSearchPaths)

        switch target {
        case .antigravity:
            try installAntigravity(
                source: source,
                homeDirectory: homeDirectory,
                port: port
            )
        case .claudeCode:
            try mergeHooks(
                into: configURL(for: .claudeCode, homeDirectory: homeDirectory),
                events: claudeEvents,
                agent: "claudeCode",
                port: port,
                homeDirectory: homeDirectory,
                pythonPath: pythonPath
            )
        case .codex:
            try mergeHooks(
                into: configURL(for: .codex, homeDirectory: homeDirectory),
                events: codexEvents,
                agent: "codex",
                port: port,
                homeDirectory: homeDirectory,
                pythonPath: pythonPath
            )
        case .opencode:
            try installOpenCodePlugin(homeDirectory: homeDirectory, port: port)
        case .geminiCLI:
            try mergeHooks(
                into: configURL(for: .geminiCLI, homeDirectory: homeDirectory),
                events: geminiEvents,
                agent: "geminiCLI",
                port: port,
                homeDirectory: homeDirectory,
                pythonPath: pythonPath,
                entryStyle: .gemini,
                rootMutator: { root in
                    var hooksConfig: [String: Any] = root["hooksConfig"] as? [String: Any] ?? [:]
                    hooksConfig["enabled"] = true
                    root["hooksConfig"] = hooksConfig
                }
            )
        case .cursor:
            try mergeHooks(
                into: configURL(for: .cursor, homeDirectory: homeDirectory),
                events: cursorEvents,
                agent: "cursor",
                port: port,
                homeDirectory: homeDirectory,
                pythonPath: pythonPath,
                entryStyle: .cursor,
                ensureVersion: 1
            )
        case .windsurf:
            try mergeHooks(
                into: configURL(for: .windsurf, homeDirectory: homeDirectory),
                events: windsurfEvents,
                agent: "windsurf",
                port: port,
                homeDirectory: homeDirectory,
                pythonPath: pythonPath,
                entryStyle: .windsurf
            )
        case .copilot:
            try installCopilotHookFile(
                homeDirectory: homeDirectory,
                port: port,
                pythonPath: pythonPath
            )
        case .cline:
            try installClineHooks(
                homeDirectory: homeDirectory,
                port: port,
                pythonPath: pythonPath
            )
        case .qwenCode:
            try mergeHooks(
                into: configURL(for: .qwenCode, homeDirectory: homeDirectory),
                events: qwenEvents,
                agent: "qwenCode",
                port: port,
                homeDirectory: homeDirectory,
                pythonPath: pythonPath
            )
        case .droid:
            try mergeHooks(
                into: configURL(for: .droid, homeDirectory: homeDirectory),
                events: droidEvents,
                agent: "droid",
                port: port,
                homeDirectory: homeDirectory,
                pythonPath: pythonPath,
                layout: .topLevelEventMap
            )
        }
    }

    /// Local-detection-first bulk import: installs ONLY for agents that appear
    /// to be installed on this Mac, so no stray config folders are created.
    public static func installAll(
        port: UInt16 = defaultPort,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        applicationsDirectory: URL = defaultApplicationsDirectory,
        executableSearchPaths: [String]? = nil,
        pluginSourceDirectory: URL? = nil
    ) throws {
        let targets = detectedTargets(
            homeDirectory: homeDirectory,
            applicationsDirectory: applicationsDirectory,
            executableSearchPaths: executableSearchPaths
        )
        for target in targets {
            try install(
                target: target,
                port: port,
                homeDirectory: homeDirectory,
                pluginSourceDirectory: pluginSourceDirectory,
                executableSearchPaths: executableSearchPaths
            )
        }
    }

    // MARK: - OpenCode ESM plugin

    private static func installOpenCodePlugin(homeDirectory: URL, port: UInt16) throws {
        let url = openCodePluginURL(homeDirectory: homeDirectory)
        try writeFile(Data(openCodePluginSource(port: port).utf8), to: url)
    }

    private static func isManagedOpenCodePlugin(at url: URL) -> Bool {
        guard let content = try? String(contentsOf: url, encoding: .utf8) else { return false }
        return content.contains(openCodeManagedMarker)
    }

    private static func openCodePluginSource(port: UInt16) -> String {
        """
        // serein-bar-managed — auto-generated by SereinBar. Do not edit manually.
        // OpenCode plugin that forwards lifecycle events to the SereinBar hook server.

        const SEREIN_BAR_ENDPOINT = "http://127.0.0.1:\(port)/event";
        const SEREIN_BAR_TIMEOUT_MS = 250;

        async function postSereinBarEvent(payload) {
          const controller = new AbortController();
          const timer = setTimeout(() => controller.abort(), SEREIN_BAR_TIMEOUT_MS);
          try {
            await fetch(SEREIN_BAR_ENDPOINT, {
              method: "POST",
              headers: { "Content-Type": "application/json" },
              body: JSON.stringify({ ...payload, agent: "opencode" }),
              signal: controller.signal,
            }).catch(() => {});
          } catch {
            // SereinBar is optional; never break the host CLI.
          } finally {
            clearTimeout(timer);
          }
        }

        export const SereinBarPlugin = async ({ directory, worktree } = {}) => {
          const projectPath = (worktree && worktree !== "/" ? worktree : directory) || undefined;

          const report = (state, extra = {}) => postSereinBarEvent({
            state,
            projectPath,
            ...extra,
          });

          return {
            event: async ({ event } = {}) => {
              const properties = (event && event.properties) || {};
              const type = event && event.type;
              const sessionId = properties.sessionID || properties.sessionId || properties.id;
              if (type === "session.status") {
                const status = properties.status || {};
                const statusType = typeof status === "string" ? status : status.type;
                if (statusType === "idle") {
                  await report("idle", { sessionId, detail: "已完成" });
                } else if (statusType === "retry") {
                  await report("error", { sessionId, detail: "请求重试中" });
                } else if (statusType === "busy") {
                  await report("running", { sessionId, detail: "思考与规划中" });
                }
                return;
              }
              if (type === "session.idle") {
                await report("idle", { sessionId, detail: "已完成" });
                return;
              }
              if (type === "session.error") {
                const error = properties.error || {};
                const message = error?.data?.message || error?.message || error?.name || "执行出错";
                await report("error", { sessionId, detail: String(message) });
                return;
              }
              if (type === "permission.asked" || type === "permission.updated") {
                const permission = properties.permission || properties.tool || properties.toolName;
                await report("waiting_approval", {
                  sessionId,
                  toolName: permission || undefined,
                  detail: "等待你的批准",
                });
                return;
              }
              if (type === "permission.replied") {
                await report("running", { sessionId, detail: "继续执行中" });
              }
            },
            "tool.execute.before": async (input = {}) => {
              const toolName = input.tool || input.toolName || undefined;
              const delegated = toolName === "task" || toolName === "agent";
              void postSereinBarEvent({
                state: delegated ? "delegating" : "tool_calling",
                projectPath,
                toolName,
                sessionId: input.sessionID || input.sessionId,
                detail: delegated
                  ? `委派任务: ${toolName}`
                  : (toolName ? `调用工具: ${toolName}` : "调用工具中"),
              });
            },
            "tool.execute.after": async (input = {}) => {
              void postSereinBarEvent({
                state: "running",
                projectPath,
                toolName: input.tool || input.toolName || undefined,
                sessionId: input.sessionID || input.sessionId,
                detail: "分析工具结果",
              });
            },
            "permission.ask": async (input = {}) => {
              void postSereinBarEvent({
                state: "waiting_approval",
                projectPath,
                toolName: input.permission || input.tool || input.type || undefined,
                sessionId: input.sessionID || input.sessionId,
                detail: "等待你的批准",
              });
            },
          };
        };
        """
    }

    // MARK: - Copilot CLI dedicated hook file

    private static func installCopilotHookFile(
        homeDirectory: URL,
        port: UInt16,
        pythonPath: String
    ) throws {
        let scriptPath = sharedScriptURL(homeDirectory: homeDirectory).path
        var hooks: [String: Any] = [:]
        for event in copilotEvents {
            let command = hookCommand(
                agent: "copilot",
                event: event,
                port: port,
                pythonPath: pythonPath,
                scriptPath: scriptPath
            )
            let entry: [String: Any] = [
                "type": "command",
                "bash": command,
                "command": command
            ]
            hooks[event] = [entry]
        }
        let root: [String: Any] = ["version": 1, "hooks": hooks]
        try writeJSONObject(root, to: configURL(for: .copilot, homeDirectory: homeDirectory))
    }

    // MARK: - Cline executable hook scripts

    private static func installClineHooks(
        homeDirectory: URL,
        port: UInt16,
        pythonPath: String
    ) throws {
        let fileManager = FileManager.default
        let scriptPath = sharedScriptURL(homeDirectory: homeDirectory).path
        for event in clineEvents {
            let url = clineScriptURL(homeDirectory: homeDirectory, event: event)
            if fileManager.fileExists(atPath: url.path) {
                // Never overwrite a user-authored script.
                let existing = try? String(contentsOf: url, encoding: .utf8)
                guard existing?.contains(clineManagedMarker) == true else { continue }
            }
            try writeFile(
                Data(clineScriptSource(
                    event: event,
                    port: port,
                    pythonPath: pythonPath,
                    scriptPath: scriptPath
                ).utf8),
                to: url,
                permissions: 0o755
            )
        }
    }

    private static func clineScriptSource(
        event: String,
        port: UInt16,
        pythonPath: String,
        scriptPath: String
    ) -> String {
        let command = hookCommand(
            agent: "cline",
            event: event,
            port: port,
            pythonPath: pythonPath,
            scriptPath: scriptPath
        )
        return """
        #!/bin/sh
        # serein-bar-managed — auto-generated by SereinBar. Do not edit manually.
        exec \(command)
        """
    }

    private static func managedClineScriptURLs(homeDirectory: URL) -> [URL] {
        let fileManager = FileManager.default
        return clineEvents.compactMap { event in
            let url = clineScriptURL(homeDirectory: homeDirectory, event: event)
            guard fileManager.fileExists(atPath: url.path),
                  let content = try? String(contentsOf: url, encoding: .utf8),
                  content.contains(clineManagedMarker) else { return nil }
            return url
        }
    }

    private static func installAntigravity(
        source: URL,
        homeDirectory: URL,
        port: UInt16
    ) throws {
        let fileManager = FileManager.default
        let destination = antigravityPluginDirectory(homeDirectory: homeDirectory)
        let required = [
            "plugin.json",
            "hooks.json",
            "assets/logo.svg",
            "scripts/report_status.py"
        ]
        for relativePath in required {
            let sourceFile = source.appendingPathComponent(relativePath)
            guard fileManager.fileExists(atPath: sourceFile.path) else {
                throw HookInstallerError.pluginSourceNotFound
            }
        }

        try copyFile(
            from: source.appendingPathComponent("plugin.json"),
            to: destination.appendingPathComponent("plugin.json")
        )
        try installHooksJSON(
            from: source.appendingPathComponent("hooks.json"),
            to: destination.appendingPathComponent("hooks.json"),
            port: port
        )
        try copyFile(
            from: source.appendingPathComponent("assets/logo.svg"),
            to: destination.appendingPathComponent("assets/logo.svg")
        )
        try copyFile(
            from: source.appendingPathComponent("scripts/report_status.py"),
            to: destination.appendingPathComponent("scripts/report_status.py"),
            executable: true
        )
    }

    private static func installHooksJSON(from source: URL, to destination: URL, port: UInt16) throws {
        let data: Data
        do {
            data = try Data(contentsOf: source)
        } catch {
            throw HookInstallerError.pluginSourceNotFound
        }

        var output = data
        if port != defaultPort, let text = String(data: data, encoding: .utf8) {
            let injected = text.replacingOccurrences(
                of: "python3 ./scripts/report_status.py",
                with: "SEREIN_HOOK_PORT=\(port) python3 ./scripts/report_status.py"
            )
            output = Data(injected.utf8)
        }
        try writeFile(output, to: destination)
    }

    // MARK: - Uninstall

    public static func uninstall(
        target: HookTarget,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) throws {
        let fileManager = FileManager.default
        switch target {
        case .antigravity:
            let directory = antigravityPluginDirectory(homeDirectory: homeDirectory)
            if fileManager.fileExists(atPath: directory.path) {
                do {
                    try fileManager.removeItem(at: directory)
                } catch {
                    throw HookInstallerError.ioFailed("无法移除 \(directory.path)：\(error.localizedDescription)")
                }
            }
        case .claudeCode:
            try removeManagedHooks(
                from: configURL(for: .claudeCode, homeDirectory: homeDirectory)
            )
        case .codex:
            try removeManagedHooks(
                from: configURL(for: .codex, homeDirectory: homeDirectory)
            )
        case .opencode:
            let url = openCodePluginURL(homeDirectory: homeDirectory)
            if fileManager.fileExists(atPath: url.path) {
                do {
                    try fileManager.removeItem(at: url)
                } catch {
                    throw HookInstallerError.ioFailed("无法移除 \(url.path)：\(error.localizedDescription)")
                }
            }
        case .geminiCLI:
            try removeManagedHooks(
                from: configURL(for: .geminiCLI, homeDirectory: homeDirectory)
            )
        case .cursor:
            try removeManagedHooks(
                from: configURL(for: .cursor, homeDirectory: homeDirectory)
            )
        case .windsurf:
            try removeManagedHooks(
                from: configURL(for: .windsurf, homeDirectory: homeDirectory)
            )
        case .copilot:
            let url = configURL(for: .copilot, homeDirectory: homeDirectory)
            if fileManager.fileExists(atPath: url.path), containsManagedCommand(at: url) {
                do {
                    try fileManager.removeItem(at: url)
                } catch {
                    throw HookInstallerError.ioFailed("无法移除 \(url.path)：\(error.localizedDescription)")
                }
            }
        case .cline:
            for url in managedClineScriptURLs(homeDirectory: homeDirectory) {
                do {
                    try fileManager.removeItem(at: url)
                } catch {
                    throw HookInstallerError.ioFailed("无法移除 \(url.path)：\(error.localizedDescription)")
                }
            }
        case .qwenCode:
            try removeManagedHooks(
                from: configURL(for: .qwenCode, homeDirectory: homeDirectory)
            )
        case .droid:
            try removeManagedHooks(
                from: configURL(for: .droid, homeDirectory: homeDirectory),
                layout: .topLevelEventMap
            )
            try removeManagedHooks(
                from: homeDirectory.appendingPathComponent(".factory/settings.json")
            )
        }
    }

    // MARK: - JSON merge / removal

    /// Shape of a hook entry inside `hooks[event]` arrays.
    private enum HookEntryStyle {
        /// Claude Code style: `{ "hooks": [ { "type": "command", "command": ... } ] }`.
        case grouped
        /// Gemini CLI style: grouped entry with name/timeout and tool matchers.
        case gemini
        /// Cursor style: flat `{ "command": ... }` entry (no `type` field).
        case cursor
        /// Windsurf style: flat `{ "command": ..., "show_output": false }` entry.
        case windsurf
    }

    /// Whether events live under a top-level `"hooks"` object or directly at the root.
    private enum HookFileLayout {
        case hooksObject
        case topLevelEventMap
    }

    private static func mergeHooks(
        into url: URL,
        events: [String],
        agent: String,
        port: UInt16,
        homeDirectory: URL,
        pythonPath: String,
        entryStyle: HookEntryStyle = .grouped,
        layout: HookFileLayout = .hooksObject,
        ensureVersion: Int? = nil,
        rootMutator: ((inout [String: Any]) -> Void)? = nil
    ) throws {
        let fileManager = FileManager.default
        var root: [String: Any]
        let preservedPermissions = existingPermissions(of: url, fileManager: fileManager)

        if fileManager.fileExists(atPath: url.path) {
            let data: Data
            do {
                data = try Data(contentsOf: url)
            } catch {
                throw HookInstallerError.ioFailed("无法读取 \(url.path)：\(error.localizedDescription)")
            }
            root = try parseJSONObject(data, path: url.path)
        } else {
            root = [:]
        }

        let scriptPath = sharedScriptURL(homeDirectory: homeDirectory).path

        func buildEntry(for event: String) -> [String: Any] {
            let command = hookCommand(
                agent: agent,
                event: event,
                port: port,
                pythonPath: pythonPath,
                scriptPath: scriptPath
            )
            return hookEntry(style: entryStyle, command: command, event: event)
        }

        switch layout {
        case .hooksObject:
            var hooks: [String: Any]
            if let existing = root["hooks"] {
                guard let dictionary = existing as? [String: Any] else {
                    throw HookInstallerError.invalidJSON("\(url.path) 中的 hooks 字段不是 JSON 对象")
                }
                hooks = dictionary
            } else {
                hooks = [:]
            }

            // Prune SereinBar-managed entries from every existing event so renamed
            // or removed events never linger in the config file.
            for event in Array(hooks.keys) {
                guard let value = hooks[event], let array = value as? [Any] else { continue }
                let filtered = array.filter { !isManagedHookEntry($0) }
                if filtered.isEmpty {
                    hooks.removeValue(forKey: event)
                } else {
                    hooks[event] = filtered
                }
            }

            for event in events {
                var entries: [Any]
                if let existing = hooks[event] {
                    guard let array = existing as? [Any] else {
                        throw HookInstallerError.invalidJSON("\(url.path) 中 \(event) 的 Hook 配置不是数组")
                    }
                    entries = array
                } else {
                    entries = []
                }
                entries.append(buildEntry(for: event))
                hooks[event] = entries
            }

            root["hooks"] = hooks

        case .topLevelEventMap:
            for event in Array(root.keys) {
                guard let value = root[event], let array = value as? [Any] else { continue }
                let filtered = array.filter { !isManagedHookEntry($0) }
                if filtered.isEmpty {
                    root.removeValue(forKey: event)
                } else {
                    root[event] = filtered
                }
            }

            for event in events {
                var entries: [Any]
                if let existing = root[event] {
                    guard let array = existing as? [Any] else {
                        throw HookInstallerError.invalidJSON("\(url.path) 中 \(event) 的 Hook 配置不是数组")
                    }
                    entries = array
                } else {
                    entries = []
                }
                entries.append(buildEntry(for: event))
                root[event] = entries
            }
        }

        if let ensureVersion, root["version"] == nil {
            root["version"] = ensureVersion
        }
        if let rootMutator {
            rootMutator(&root)
        }
        try writeJSONObject(root, to: url, permissions: preservedPermissions)
    }

    private static func hookEntry(
        style: HookEntryStyle,
        command: String,
        event: String
    ) -> [String: Any] {
        switch style {
        case .grouped:
            let hook: [String: Any] = ["type": "command", "command": command]
            return ["hooks": [hook] as Any]
        case .gemini:
            let hook: [String: Any] = [
                "type": "command",
                "command": command,
                "name": "serein-bar-\(event)",
                "timeout": 5000
            ]
            var group: [String: Any] = ["hooks": [hook] as Any]
            if event == "BeforeTool" || event == "AfterTool" {
                group["matcher"] = ".*"
            }
            return group
        case .cursor:
            return ["command": command]
        case .windsurf:
            return ["command": command, "show_output": false]
        }
    }

    private static func removeManagedHooks(
        from url: URL,
        layout: HookFileLayout = .hooksObject
    ) throws {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: url.path) else { return }

        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw HookInstallerError.ioFailed("无法读取 \(url.path)：\(error.localizedDescription)")
        }
        var root = try parseJSONObject(data, path: url.path)
        var changed = false

        switch layout {
        case .hooksObject:
            guard let existing = root["hooks"], let hooks = existing as? [String: Any] else { return }
            var newHooks: [String: Any] = [:]
            for (event, value) in hooks {
                if let entries = value as? [Any] {
                    let filtered = entries.filter { !isManagedHookEntry($0) }
                    if filtered.count != entries.count { changed = true }
                    if !filtered.isEmpty {
                        newHooks[event] = filtered
                    }
                } else {
                    newHooks[event] = value
                }
            }
            guard changed else { return }

            if newHooks.isEmpty {
                root.removeValue(forKey: "hooks")
            } else {
                root["hooks"] = newHooks
            }

        case .topLevelEventMap:
            var newRoot: [String: Any] = [:]
            for (event, value) in root {
                if let entries = value as? [Any] {
                    let filtered = entries.filter { !isManagedHookEntry($0) }
                    if filtered.count != entries.count { changed = true }
                    if !filtered.isEmpty {
                        newRoot[event] = filtered
                    }
                } else {
                    newRoot[event] = value
                }
            }
            guard changed else { return }
            root = newRoot
        }

        try writeJSONObject(
            root,
            to: url,
            permissions: existingPermissions(of: url, fileManager: fileManager)
        )
    }

    private static func hookCommand(
        agent: String,
        event: String,
        port: UInt16,
        pythonPath: String,
        scriptPath: String
    ) -> String {
        let quotedScript = quoteIfNeeded(scriptPath)
        return "\(pythonPath) \(quotedScript) --port \(port) --agent \(agent) --event \(event)"
    }

    private static func quoteIfNeeded(_ value: String) -> String {
        guard value.contains(where: { $0.isWhitespace }) else { return value }
        let escaped = value.replacingOccurrences(of: "'", with: "'\\''")
        return "'\(escaped)'"
    }

    // MARK: - Managed hook detection

    private static func isManagedHookEntry(_ entry: Any) -> Bool {
        containsManagedCommandValue(entry)
    }

    private static func containsManagedCommand(at url: URL) -> Bool {
        guard let data = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: data) else {
            return false
        }
        return containsManagedCommandValue(object)
    }

    private static func containsManagedCommandValue(_ value: Any) -> Bool {
        if let dictionary = value as? [String: Any] {
            for (key, child) in dictionary {
                if key == "command", let command = child as? String, isManagedCommand(command) {
                    return true
                }
                if containsManagedCommandValue(child) {
                    return true
                }
            }
        } else if let array = value as? [Any] {
            for child in array where containsManagedCommandValue(child) {
                return true
            }
        }
        return false
    }

    private static func isManagedCommand(_ command: String) -> Bool {
        managedCommandMarkers.contains { command.contains($0) }
    }

    // MARK: - Codex hook trust inspection & Terminal launcher

    /// Read-only inspection of `~/.codex/config.toml` to check whether every SereinBar-managed
    /// hook entry in `~/.codex/hooks.json` already has a persisted `trusted_hash` recorded by Codex.
    public static func codexHooksNeedTrust(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> Bool {
        let hooksURL = configURL(for: .codex, homeDirectory: homeDirectory)
        guard let hooksData = try? Data(contentsOf: hooksURL),
              let root = try? JSONSerialization.jsonObject(with: hooksData) as? [String: Any],
              let hooksDict = root["hooks"] as? [String: Any] else {
            return false
        }

        var requiredKeys: Set<String> = []
        for (eventName, rawEntries) in hooksDict {
            guard let entries = rawEntries as? [[String: Any]] else { continue }
            let snakeEvent = pascalToSnakeCase(eventName)
            for (entryIndex, entry) in entries.enumerated() {
                if let innerHooks = entry["hooks"] as? [[String: Any]] {
                    for (hookIndex, hook) in innerHooks.enumerated() {
                        if let command = hook["command"] as? String, isManagedCommand(command) {
                            requiredKeys.insert(":\(snakeEvent):\(entryIndex):\(hookIndex)")
                        }
                    }
                } else if let command = entry["command"] as? String, isManagedCommand(command) {
                    requiredKeys.insert(":\(snakeEvent):\(entryIndex):0")
                }
            }
        }
        guard !requiredKeys.isEmpty else { return false }

        let configTOMLURL = homeDirectory.appendingPathComponent(".codex/config.toml")
        guard let toml = try? String(contentsOf: configTOMLURL, encoding: .utf8) else {
            return true
        }

        let validPrefixes = Set([
            hooksURL.path,
            hooksURL.resolvingSymlinksInPath().path
        ])

        var trustedKeys: Set<String> = []
        var currentSuffix: String?

        for rawLine in toml.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }

            if line.hasPrefix("[") {
                currentSuffix = nil
                let headerPrefix = "[hooks.state.\""
                let headerSuffix = "\"]"
                if line.hasPrefix(headerPrefix), line.hasSuffix(headerSuffix) {
                    let start = line.index(line.startIndex, offsetBy: headerPrefix.count)
                    let end = line.index(line.endIndex, offsetBy: -headerSuffix.count)
                    if start < end {
                        let fullKey = String(line[start..<end])
                        for prefix in validPrefixes where fullKey.hasPrefix(prefix + ":") {
                            currentSuffix = String(fullKey.dropFirst(prefix.count))
                            break
                        }
                    }
                }
                continue
            }

            if let activeSuffix = currentSuffix,
               line.hasPrefix("trusted_hash"),
               let eqIndex = line.firstIndex(of: "=") {
                let value = line[line.index(after: eqIndex)...]
                    .trimmingCharacters(in: .whitespaces)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                if value.hasPrefix("sha256:"), value.count > "sha256:".count {
                    trustedKeys.insert(activeSuffix)
                }
            }
        }

        let allTrusted = requiredKeys.isSubset(of: trustedKeys)
        if !allTrusted { return true }
        // If hooks.json was rewritten after the persisted trust hashes were recorded,
        // Codex's stored hashes are stale and the new hooks require fresh approval.
        if let hooksDate = modificationDate(of: hooksURL),
           let configDate = modificationDate(of: configTOMLURL),
           hooksDate > configDate.addingTimeInterval(2) {
            return true
        }
        return false
    }

    private static func modificationDate(of url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    /// Inspects `~/.codex/config.toml` for a `[features]` switch that disables hooks.
    private static func codexHooksDisabled(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> Bool {
        let url = homeDirectory.appendingPathComponent(".codex/config.toml")
        guard let toml = try? String(contentsOf: url, encoding: .utf8) else { return false }
        var inFeatures = false
        for rawLine in toml.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix("[") {
                let rawHeader = line.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
                    .first.map(String.init) ?? line
                let header = rawHeader.trimmingCharacters(in: .whitespaces)
                if header.hasPrefix("[") && header.hasSuffix("]") && !header.hasPrefix("[[") {
                    let section = String(header.dropFirst().dropLast())
                        .trimmingCharacters(in: .whitespaces)
                    inFeatures = (section == "features")
                } else {
                    inFeatures = false
                }
                continue
            }
            let content = line.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
                .first.map(String.init) ?? line
            let parts = content.split(separator: "=", maxSplits: 1)
                .map { String($0).trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2 else { continue }
            let key = parts[0]
            let value = parts[1]
                .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                .lowercased()
            let relevantKey: Bool
            if inFeatures {
                relevantKey = (key == "hooks" || key == "codex_hooks")
            } else {
                relevantKey = (key == "features.hooks" || key == "features.codex_hooks")
            }
            if relevantKey && value == "false" {
                return true
            }
        }
        return false
    }

    private static func jsonObject(at url: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: data),
              let dictionary = object as? [String: Any] else {
            return nil
        }
        return dictionary
    }

    private static func hasDisableAllHooks(at url: URL) -> Bool {
        guard let root = jsonObject(at: url) else { return false }
        return (root["disableAllHooks"] as? Bool) == true
    }

    private static func geminiHooksDisabled(at url: URL) -> Bool {
        guard let root = jsonObject(at: url),
              let hooksConfig = root["hooksConfig"] as? [String: Any],
              let enabled = hooksConfig["enabled"] as? Bool else {
            return false
        }
        return !enabled
    }

    /// Writes a zero-TCC `.command` launcher script that opens an interactive `codex` TUI session
    /// so the user can approve Codex's official hook-trust prompt in one click.
    public static func prepareCodexTrustCommandScript(
        in directory: URL = FileManager.default.temporaryDirectory
    ) throws -> URL {
        let scriptURL = directory.appendingPathComponent("serein-codex-trust.command")
        let script = """
        #!/bin/zsh
        clear
        echo "======================================================"
        echo "  SereinBar · Codex Hook 首次信任授权"
        echo "======================================================"
        echo "1. 请在下方 Codex 弹出的 Hook 信任提示中选择确认/允许。"
        echo "2. 授权完成后按 Ctrl+C 退出终端里的 Codex 即可。"
        echo "3. 若你正在使用 Codex 桌面应用，请重启一次 Codex 桌面应用使其加载新配置。"
        echo ""
        if command -v codex >/dev/null 2>&1; then
            codex
        elif [ -x "/opt/homebrew/bin/codex" ]; then
            /opt/homebrew/bin/codex
        elif [ -x "/usr/local/bin/codex" ]; then
            /usr/local/bin/codex
        elif [ -x "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex" ]; then
            "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex"
        else
            echo "未找到 codex 命令，请确认已安装 Codex CLI。"
            read -k 1 "?按任意键关闭..."
        fi
        """
        try writeFile(Data(script.utf8), to: scriptURL, permissions: 0o755)
        return scriptURL
    }

    private static func pascalToSnakeCase(_ input: String) -> String {
        var result = ""
        for (index, char) in input.enumerated() {
            if char.isUppercase {
                if index > 0 { result.append("_") }
                result.append(char.lowercased())
            } else {
                result.append(char)
            }
        }
        return result
    }

    // MARK: - JSON helpers

    private static func parseJSONObject(_ data: Data, path: String) throws -> [String: Any] {
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data)
        } catch {
            throw HookInstallerError.invalidJSON("\(path) 无法解析：\(error.localizedDescription)")
        }
        guard let dictionary = object as? [String: Any] else {
            throw HookInstallerError.invalidJSON("\(path) 的顶层必须是 JSON 对象")
        }
        return dictionary
    }

    private static func existingPermissions(of url: URL, fileManager: FileManager) -> Int? {
        guard let attributes = try? fileManager.attributesOfItem(atPath: url.path),
              let permissions = attributes[.posixPermissions] as? NSNumber else {
            return nil
        }
        return permissions.intValue
    }

    private static func writeJSONObject(
        _ object: [String: Any],
        to url: URL,
        permissions: Int? = nil
    ) throws {
        guard JSONSerialization.isValidJSONObject(object) else {
            throw HookInstallerError.invalidJSON("\(url.path) 不是有效的 JSON 对象")
        }
        let data: Data
        do {
            data = try JSONSerialization.data(
                withJSONObject: object,
                options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            )
        } catch {
            throw HookInstallerError.ioFailed("无法序列化 \(url.path)：\(error.localizedDescription)")
        }
        guard var string = String(data: data, encoding: .utf8) else {
            throw HookInstallerError.ioFailed("无法编码 \(url.path)")
        }
        // Keep forward slashes unescaped for readability/greppability.
        string = string.replacingOccurrences(of: "\\/", with: "/")
        if !string.hasSuffix("\n") {
            string += "\n"
        }
        try writeFile(Data(string.utf8), to: url, permissions: permissions)
    }

    private static func copyFile(from source: URL, to destination: URL, executable: Bool = false) throws {
        let data: Data
        do {
            data = try Data(contentsOf: source)
        } catch {
            throw HookInstallerError.ioFailed("无法读取 \(source.path)：\(error.localizedDescription)")
        }
        try writeFile(data, to: destination, permissions: executable ? 0o755 : nil)
    }

    private static func writeFile(_ data: Data, to url: URL, permissions: Int? = nil) throws {
        let fileManager = FileManager.default
        do {
            try fileManager.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try data.write(to: url, options: .atomic)
            if let permissions {
                try fileManager.setAttributes(
                    [.posixPermissions: permissions],
                    ofItemAtPath: url.path
                )
            }
        } catch {
            throw HookInstallerError.ioFailed("无法写入 \(url.path)：\(error.localizedDescription)")
        }
    }

    private static func prettyJSON(_ object: [String: Any]) -> String {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(
                withJSONObject: object,
                options: [.prettyPrinted, .sortedKeys]
              ),
              let string = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        // `JSONSerialization` escapes forward slashes (`\/`). Keep the snippet
        // readable (and greppable) by restoring plain `/` characters.
        return string.replacingOccurrences(of: "\\/", with: "/")
    }
}
