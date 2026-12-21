//
//  AgentModels.swift
//  SereinBar
//
//  Stage 1: Shared domain models and contracts.
//

import Foundation

// MARK: - AgentKind

public enum AgentKind: String, CaseIterable, Codable, Sendable, Hashable {
    case claudeCode = "claudeCode"
    case codex = "codex"
    case antigravity = "antigravity"
    case opencode = "opencode"
    case vscode = "vscode"
    case deepseekHarness = "deepseekHarness"
    case rex = "rex"
    case magpie = "magpie"

    // MARK: Magpie catalog — major coding agents

    case geminiCLI = "geminiCLI"
    case cursor = "cursor"
    case windsurf = "windsurf"
    case zed = "zed"
    case copilot = "copilot"
    case cline = "cline"
    case kimiCode = "kimiCode"
    case qwenCode = "qwenCode"
    case minimaxCode = "minimaxCode"
    case devin = "devin"
    case droid = "droid"
    case goose = "goose"
    case pi = "pi"
    case crush = "crush"
    case openClaw = "openClaw"
    case grok = "grok"
    case mistralVibe = "mistralVibe"
    case jetbrains = "jetbrains"
    case qoder = "qoder"
    case codeBuddy = "codeBuddy"
    case hermes = "hermes"

    case other = "other"

    public var displayName: String {
        switch self {
        case .claudeCode: return "Claude Code"
        case .codex: return "Codex"
        case .antigravity: return "Antigravity"
        case .opencode: return "OpenCode"
        case .vscode: return "VS Code"
        case .deepseekHarness: return "DeepSeek Harness"
        case .rex: return "Rex"
        case .magpie: return "Magpie"
        case .geminiCLI: return "Gemini CLI"
        case .cursor: return "Cursor"
        case .windsurf: return "Windsurf"
        case .zed: return "Zed"
        case .copilot: return "GitHub Copilot"
        case .cline: return "Cline"
        case .kimiCode: return "Kimi Code"
        case .qwenCode: return "Qwen Code"
        case .minimaxCode: return "MiniMax Code"
        case .devin: return "Devin"
        case .droid: return "Droid"
        case .goose: return "Goose"
        case .pi: return "Pi"
        case .crush: return "Crush"
        case .openClaw: return "OpenClaw"
        case .grok: return "Grok"
        case .mistralVibe: return "Mistral Vibe"
        case .jetbrains: return "JetBrains Air"
        case .qoder: return "Qoder"
        case .codeBuddy: return "CodeBuddy"
        case .hermes: return "Hermes Agent"
        case .other: return "Other"
        }
    }

    /// SF Symbol names guaranteed to exist on macOS 14 (SF Symbols 5).
    public var symbolName: String {
        switch self {
        case .claudeCode: return "sparkle"
        case .codex: return "chevron.left.forwardslash.chevron.right"
        case .antigravity: return "arrow.up.circle"
        case .opencode: return "terminal"
        case .vscode: return "curlybraces"
        case .deepseekHarness: return "wave.3.right"
        case .rex: return "lizard"
        case .magpie: return "bird"
        case .geminiCLI: return "sparkles"
        case .cursor: return "cursorarrow.rays"
        case .windsurf: return "wind"
        case .zed: return "z.square"
        case .copilot: return "eyeglasses"
        case .cline: return "robot"
        case .kimiCode: return "moon.stars"
        case .qwenCode: return "wand.and.stars"
        case .minimaxCode: return "waveform"
        case .devin: return "person.crop.circle"
        case .droid: return "gearshape.2"
        case .goose: return "bird.fill"
        case .pi: return "pi"
        case .crush: return "heart.fill"
        case .openClaw: return "pawprint.fill"
        case .grok: return "slash.circle"
        case .mistralVibe: return "flame.fill"
        case .jetbrains: return "rectangle.stack"
        case .qoder: return "q.circle"
        case .codeBuddy: return "person.2.fill"
        case .hermes: return "paperplane.fill"
        case .other: return "cpu"
        }
    }

    public var defaultRingSectorHex: String {
        switch self {
        case .codex: return "#22C55E"
        case .antigravity: return "#A855F7"
        case .claudeCode: return "#F97316"
        case .deepseekHarness: return "#3B82F6"
        case .geminiCLI: return "#4285F4"
        case .cursor: return "#38BDF8"
        case .windsurf: return "#06B6D4"
        case .zed: return "#3B82F6"
        case .copilot: return "#8B5CF6"
        case .cline: return "#10B981"
        case .kimiCode: return "#0EA5E9"
        case .qwenCode: return "#6366F1"
        case .minimaxCode: return "#EC4899"
        case .devin: return "#22D3EE"
        case .droid: return "#F97316"
        case .goose: return "#14B8A6"
        case .pi: return "#8B5CF6"
        case .crush: return "#F43F5E"
        case .openClaw: return "#EF4444"
        case .grok: return "#94A3B8"
        case .mistralVibe: return "#F59E0B"
        case .jetbrains: return "#EC4899"
        case .qoder: return "#3B82F6"
        case .codeBuddy: return "#10B981"
        case .hermes: return "#F59E0B"
        default: return "#9CA3AF"
        }
    }

    public var accentColorHex: String {
        switch self {
        case .claudeCode: return "#D97757"
        case .codex: return "#10A37F"
        case .antigravity: return "#4285F4"
        case .opencode: return "#F97316"
        case .vscode: return "#007ACC"
        case .deepseekHarness: return "#4D6BFE"
        case .rex: return "#A855F7"
        case .magpie: return "#F59E0B"
        case .geminiCLI: return "#4285F4"
        case .cursor: return "#38BDF8"
        case .windsurf: return "#06B6D4"
        case .zed: return "#084CCF"
        case .copilot: return "#6E40C9"
        case .cline: return "#10B981"
        case .kimiCode: return "#0EA5E9"
        case .qwenCode: return "#6366F1"
        case .minimaxCode: return "#EC4899"
        case .devin: return "#22D3EE"
        case .droid: return "#F97316"
        case .goose: return "#14B8A6"
        case .pi: return "#8B5CF6"
        case .crush: return "#F43F5E"
        case .openClaw: return "#EF4444"
        case .grok: return "#64748B"
        case .mistralVibe: return "#F59E0B"
        case .jetbrains: return "#FF318C"
        case .qoder: return "#2563EB"
        case .codeBuddy: return "#10B981"
        case .hermes: return "#D97706"
        case .other: return "#8E8E93"
        }
    }

    /// Bundle identifier of the primary macOS app for this agent, when one exists.
    public var bundleIdentifier: String? {
        switch self {
        case .claudeCode: return "com.anthropic.claudecode"
        case .codex: return nil
        case .antigravity: return "com.google.antigravity"
        case .opencode: return nil
        case .vscode: return "com.microsoft.VSCode"
        case .deepseekHarness: return nil
        case .rex: return nil
        case .magpie: return nil
        case .geminiCLI: return nil
        case .cursor: return "com.todesktop.230313mzl4w4u92"
        case .windsurf: return "com.exafunction.windsurf"
        case .zed: return "dev.zed.Zed"
        case .copilot: return nil
        case .cline: return nil
        case .kimiCode: return nil
        case .qwenCode: return nil
        case .minimaxCode: return nil
        case .devin: return nil
        case .droid: return nil
        case .goose: return nil
        case .pi: return nil
        case .crush: return nil
        case .openClaw: return nil
        case .grok: return nil
        case .mistralVibe: return nil
        case .jetbrains: return nil
        case .qoder: return nil
        case .codeBuddy: return nil
        case .hermes: return nil
        case .other: return nil
        }
    }

    /// Human readable application name used as a fallback for activation.
    public var appName: String? {
        switch self {
        case .claudeCode: return "Claude Code"
        case .codex: return "Codex"
        case .antigravity: return "Antigravity"
        case .opencode: return "OpenCode"
        case .vscode: return "Visual Studio Code"
        case .deepseekHarness: return "DeepSeek Harness"
        case .rex: return "Rex"
        case .magpie: return "Magpie"
        case .geminiCLI: return nil
        case .cursor: return "Cursor"
        case .windsurf: return "Windsurf"
        case .zed: return "Zed"
        case .copilot: return nil
        case .cline: return nil
        case .kimiCode: return nil
        case .qwenCode: return nil
        case .minimaxCode: return nil
        case .devin: return nil
        case .droid: return nil
        case .goose: return nil
        case .pi: return nil
        case .crush: return nil
        case .openClaw: return nil
        case .grok: return nil
        case .mistralVibe: return nil
        case .jetbrains: return nil
        case .qoder: return "Qoder"
        case .codeBuddy: return nil
        case .hermes: return nil
        case .other: return nil
        }
    }

    /// Case-insensitive mapping from raw agent identifiers (hooks, logs, process names).
    public static func from(rawAgent: String) -> AgentKind {
        let trimmed = rawAgent.trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = AgentKind(rawValue: trimmed) {
            return exact
        }
        let lowered = trimmed.lowercased()
        if let caseInsensitive = AgentKind(rawValue: lowered) {
            return caseInsensitive
        }
        let compact = lowered
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: "-", with: "")
        switch compact {
        case "claude", "cc", "claudecode":
            return .claudeCode
        case "codex":
            return .codex
        case "antigravity", "agy":
            return .antigravity
        case "opencode", "oc", "vscodeinsiders", "openchamber":
            return .opencode
        case "vscode", "code", "vscodium":
            return .vscode
        case "deepseek", "dsh", "deepseekharness":
            return .deepseekHarness
        case "rex":
            return .rex
        case "magpie":
            return .magpie
        case "gemini", "geminicli":
            return .geminiCLI
        case "cursor", "cursorcli", "cursoragent":
            return .cursor
        case "windsurf":
            return .windsurf
        case "zed":
            return .zed
        case "copilot", "copilotcli", "githubcopilot", "githubcopilotcli":
            return .copilot
        case "cline":
            return .cline
        case "kimi", "kimicode":
            return .kimiCode
        case "qwen", "qwencode":
            return .qwenCode
        case "minimax", "minimaxcode":
            return .minimaxCode
        case "devin":
            return .devin
        case "droid", "factory":
            return .droid
        case "goose":
            return .goose
        case "pi":
            return .pi
        case "crush":
            return .crush
        case "openclaw":
            return .openClaw
        case "grok", "grokcli":
            return .grok
        case "mistral", "mistralvibe", "vibe":
            return .mistralVibe
        case "jetbrains", "jetbrainsair", "air":
            return .jetbrains
        case "qoder", "qodercn":
            return .qoder
        case "codebuddy", "workbuddy":
            return .codeBuddy
        case "hermes", "hermesagent":
            return .hermes
        default:
            return .other
        }
    }
}

// MARK: - AgentRunState

public enum AgentRunState: String, Codable, Sendable, Hashable, CaseIterable {
    case waitingApproval = "waitingApproval"
    case delegating
    case toolCalling = "toolCalling"
    case running = "running"
    case error = "error"
    case completed
    case idle = "idle"
    case offline = "offline"

    public var displayLabel: String {
        switch self {
        case .waitingApproval: return "Waiting for Approval"
        case .delegating: return "Delegating"
        case .toolCalling: return "Calling Tool"
        case .running: return "Running"
        case .error: return "Error"
        case .completed: return "Completed"
        case .idle: return "Idle"
        case .offline: return "Offline"
        }
    }

    /// Higher value = more urgent. Used for sorting / aggregation.
    public var priority: Int {
        switch self {
        case .waitingApproval: return 7
        case .error: return 6
        case .delegating: return 5
        case .toolCalling: return 4
        case .running: return 3
        case .completed: return 2
        case .idle: return 1
        case .offline: return 0
        }
    }

    public var isRingVisible: Bool { isActive || self == .error || self == .completed }

    public var isActive: Bool {
        switch self {
        case .waitingApproval, .delegating, .toolCalling, .running:
            return true
        case .completed, .error, .idle, .offline:
            return false
        }
    }
}

// MARK: - StatusSource

public enum StatusSource: String, Codable, Sendable, Hashable {
    case hook = "hook"
    case magpie = "magpie"
    case process = "process"
    case merged = "merged"
}

/// Older hook payloads and snapshots omit this boolean.
@propertyWrapper
public struct DefaultFalse: Codable, Equatable, Sendable {
    public var wrappedValue: Bool

    public init(wrappedValue: Bool = false) { self.wrappedValue = wrappedValue }

    public init(from decoder: Decoder) throws {
        wrappedValue = try decoder.singleValueContainer().decode(Bool.self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(wrappedValue)
    }
}

extension KeyedDecodingContainer {
    func decode(_ type: DefaultFalse.Type, forKey key: Key) throws -> DefaultFalse {
        try decodeIfPresent(type, forKey: key) ?? DefaultFalse()
    }
}

// MARK: - AgentStatusItem

public struct AgentStatusItem: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public var kind: AgentKind
    public var name: String
    public var state: AgentRunState
    public var model: String?
    public var projectPath: String?
    public var detail: String?
    public var pid: Int32?
    public var cpuPercent: Double?
    public var memoryMB: Double?
    public var tokensInToday: Int
    public var tokensOutToday: Int
    public var lastActiveAt: Date?
    public var source: StatusSource
    @DefaultFalse public var isSubagent: Bool

    public init(
        id: String,
        kind: AgentKind,
        name: String,
        state: AgentRunState,
        model: String? = nil,
        projectPath: String? = nil,
        detail: String? = nil,
        pid: Int32? = nil,
        cpuPercent: Double? = nil,
        memoryMB: Double? = nil,
        tokensInToday: Int = 0,
        tokensOutToday: Int = 0,
        lastActiveAt: Date? = nil,
        source: StatusSource = .merged,
        isSubagent: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.name = name
        self.state = state
        self.model = model
        self.projectPath = projectPath
        self.detail = detail
        self.pid = pid
        self.cpuPercent = cpuPercent
        self.memoryMB = memoryMB
        self.tokensInToday = tokensInToday
        self.tokensOutToday = tokensOutToday
        self.lastActiveAt = lastActiveAt
        self.source = source
        self.isSubagent = isSubagent
    }
}

// MARK: - QuotaWindow

public struct QuotaWindow: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public var name: String
    public var used: Double?
    public var resetsAt: String?
    public var display: String?

    public init(
        id: String,
        name: String,
        used: Double? = nil,
        resetsAt: String? = nil,
        display: String? = nil
    ) {
        self.id = id
        self.name = name
        self.used = used
        self.resetsAt = resetsAt
        self.display = display
    }
}

// MARK: - MagpieQuotaSummary

public struct MagpieQuotaSummary: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public var provider: String
    public var accountName: String
    public var plan: String?
    public var balanceText: String?
    public var windows: [QuotaWindow]
    public var updatedAt: Date?

    public init(
        id: String,
        provider: String,
        accountName: String,
        plan: String? = nil,
        balanceText: String? = nil,
        windows: [QuotaWindow] = [],
        updatedAt: Date? = nil
    ) {
        self.id = id
        self.provider = provider
        self.accountName = accountName
        self.plan = plan
        self.balanceText = balanceText
        self.windows = windows
        self.updatedAt = updatedAt
    }
}

// MARK: - MagpieUsageEvent

public struct MagpieUsageEvent: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public var timestamp: Date
    public var agent: String
    public var provider: String
    public var model: String
    public var tokensIn: Int
    public var tokensOut: Int
    public var cacheRead: Int
    public var latencyMs: Int
    public var statusCode: Int
    public var error: String?

    public init(
        id: String,
        timestamp: Date,
        agent: String,
        provider: String,
        model: String,
        tokensIn: Int = 0,
        tokensOut: Int = 0,
        cacheRead: Int = 0,
        latencyMs: Int = 0,
        statusCode: Int = 200,
        error: String? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.agent = agent
        self.provider = provider
        self.model = model
        self.tokensIn = tokensIn
        self.tokensOut = tokensOut
        self.cacheRead = cacheRead
        self.latencyMs = latencyMs
        self.statusCode = statusCode
        self.error = error
    }
}

// MARK: - HookEventPayload

public struct HookEventPayload: Codable, Equatable, Sendable {
    public var agent: String
    public var state: String
    public var projectPath: String?
    public var toolName: String?
    public var detail: String?
    public var sessionId: String?
    public var parentAgent: String?
    public var parentSessionId: String?
    public var timestamp: Date?
    @DefaultFalse public var isSubagent: Bool

    public init(
        agent: String,
        state: String,
        projectPath: String? = nil,
        toolName: String? = nil,
        detail: String? = nil,
        sessionId: String? = nil,
        timestamp: Date? = nil,
        isSubagent: Bool = false,
        parentAgent: String? = nil,
        parentSessionId: String? = nil
    ) {
        self.agent = agent
        self.state = state
        self.projectPath = projectPath
        self.toolName = toolName
        self.detail = detail
        self.sessionId = sessionId
        self.parentAgent = parentAgent
        self.parentSessionId = parentSessionId
        self.timestamp = timestamp
        self.isSubagent = isSubagent
    }
}

// MARK: - Console labels

public extension AgentRunState {
    /// Clean Chinese label shared by the floating console.
    var consoleLabel: String {
        switch self {
        case .waitingApproval: return "等待批准"
        case .delegating:      return "调用其他 Agent"
        case .toolCalling:     return "调用工具"
        case .running:         return "运行中"
        case .error:           return "异常"
        case .completed:       return "已完成"
        case .idle:            return "空闲"
        case .offline:         return "未运行"
        }
    }
}

// MARK: - DashboardSnapshot

public struct DashboardSnapshot: Equatable, Sendable {
    public var agents: [AgentStatusItem]
    public var quotas: [MagpieQuotaSummary]
    public var recentEvents: [MagpieUsageEvent]
    public var totalTokensToday: Int
    public var activeCount: Int
    public var waitingCount: Int
    public var errorCount: Int
    public var magpieOnline: Bool
    public var lastUpdatedAt: Date
    /// True when any quota window has <= 5% remaining.
    public var lowQuotaWarning: Bool
    /// Smallest remaining percentage across all quota windows (0...100), if any.
    public var lowestRemainingPercent: Double?

    public init(
        agents: [AgentStatusItem] = [],
        quotas: [MagpieQuotaSummary] = [],
        recentEvents: [MagpieUsageEvent] = [],
        totalTokensToday: Int = 0,
        activeCount: Int = 0,
        waitingCount: Int = 0,
        errorCount: Int = 0,
        magpieOnline: Bool = false,
        lastUpdatedAt: Date = Date(),
        lowQuotaWarning: Bool = false,
        lowestRemainingPercent: Double? = nil
    ) {
        self.agents = agents
        self.quotas = quotas
        self.recentEvents = recentEvents
        self.totalTokensToday = totalTokensToday
        self.activeCount = activeCount
        self.waitingCount = waitingCount
        self.errorCount = errorCount
        self.magpieOnline = magpieOnline
        self.lastUpdatedAt = lastUpdatedAt
        self.lowQuotaWarning = lowQuotaWarning
        self.lowestRemainingPercent = lowestRemainingPercent
    }

    public static let empty = DashboardSnapshot(
        agents: [],
        quotas: [],
        recentEvents: [],
        totalTokensToday: 0,
        activeCount: 0,
        waitingCount: 0,
        errorCount: 0,
        magpieOnline: false,
        lastUpdatedAt: Date(timeIntervalSince1970: 0),
        lowQuotaWarning: false,
        lowestRemainingPercent: nil
    )
}
