//
//  AppState.swift
//  SereinBar
//
//  Stage 3: Application state container wired to the real collectors,
//  with dependency-injection initializer kept for tests.
//

import AppKit
import SwiftUI
import Combine
import Foundation
@preconcurrency import UserNotifications

// MARK: - AppState

@MainActor
public final class AppState: ObservableObject {

    // MARK: Defaults keys

    private enum DefaultsKey {
        static let notificationsEnabled = "SereinBar.notificationsEnabled"
        static let autoUpdateEnabled = "SereinBar.autoUpdateEnabled"
        static let sectorColors = "SereinBar.sectorColors"
    }

    // MARK: Published state

    @Published public var snapshot: DashboardSnapshot = .empty {
        didSet { displayedRingAgents = allocator.allocate(liveAgents: snapshot.agents) }
    }

    private var allocator = ActiveSlotAllocator()
    @Published public private(set) var displayedRingAgents: [AgentStatusItem] = []

    /// Persisted in `UserDefaults.standard`.
    @Published public var notificationsEnabled: Bool {
        didSet {
            guard notificationsEnabled != oldValue else { return }
            UserDefaults.standard.set(notificationsEnabled, forKey: DefaultsKey.notificationsEnabled)
        }
    }
    @Published public private(set) var notificationPermission: NotificationPermissionStatus = .notDetermined
    @Published public private(set) var notificationFeedback: String?
    @Published public private(set) var notificationFeedbackIsError: Bool = false

    /// Synced switch state reflecting both user preference and macOS system notification permission.
    public var effectiveNotificationsEnabled: Bool {
        notificationsEnabled && notificationPermission.canDeliver
    }

    @Published public var refreshInterval: TimeInterval = 10.0
    @Published public var isConsoleVisible: Bool = false
    @Published public var hookServerRunning: Bool = false
    @Published public var hookPort: UInt16 = 47321
    @Published public var lastError: String?
    @Published public var autoUpdateEnabled: Bool {
        didSet { UserDefaults.standard.set(autoUpdateEnabled, forKey: DefaultsKey.autoUpdateEnabled) }
    }
    @Published public private(set) var launchAtLoginEnabled: Bool = false
    @Published public private(set) var launchAtLoginError: String?
    @Published public private(set) var updatePhase: UpdatePhase = .idle
    public var currentAppVersion: String { updater.currentVersionString }

    // MARK: Hook / plugin auto-import

    @Published public private(set) var hookStatuses: [HookTarget: HookTargetStatus] = [:]
    @Published public private(set) var hookActionMessage: String?
    @Published public private(set) var hookActionIsError: Bool = false
    public let hookHomeDirectory: URL
    public let hookApplicationsDirectory: URL
    public let hookExecutableSearchPaths: [String]

    /// Hook targets whose agents were detected on this Mac, in `HookTarget.allCases` order.
    public var detectedHookTargets: [HookTarget] {
        HookTarget.allCases.filter { hookStatuses[$0]?.detected == true }
    }

    @Published public var customSectorColors: [AgentKind: String] {
        didSet {
            let colors = Dictionary(uniqueKeysWithValues: customSectorColors.map { ($0.key.rawValue, $0.value) })
            UserDefaults.standard.set(colors, forKey: DefaultsKey.sectorColors)
        }
    }

    public func ringSectorColorHex(for kind: AgentKind) -> String {
        customSectorColors[kind] ?? kind.defaultRingSectorHex
    }

    public func ringSectorColor(for kind: AgentKind) -> Color {
        Color(hex: ringSectorColorHex(for: kind))
    }

    public func setRingSectorColor(_ hex: String, for kind: AgentKind) {
        customSectorColors[kind] = hex
    }

    public func resetRingSectorColors() {
        customSectorColors = [:]
    }

    // MARK: Dependencies

    private let magpieCollector: any MagpieCollectorProtocol
    private let hookServer: any HookServerProtocol
    private let merger: any StatusMerging
    private let updater: any ReleaseUpdating
    private let launchAtLoginManager: any LaunchAtLoginManaging
    private let notificationManager: any UserNotificationManaging
    private let enableBackgroundUpdateCheck: Bool
    private var updateTask: Task<Void, Never>?
    private var launchAtLoginErrorClearTask: Task<Void, Never>?
    private var notificationFeedbackClearTask: Task<Void, Never>?
    private var becomeActiveObserver: NSObjectProtocol?
    private var pendingEnableNotificationsAfterSettings = false

    // MARK: Private state

    private var monitorTask: Task<Void, Never>?
    private var isRefreshing = false
    private var needsFollowUpRefresh = false
    private var lastMagpie: MagpieSnapshot = .empty
    private var didAttemptHookStart = false
    private var hookMessageClearTask: Task<Void, Never>?

    // MARK: Init

    /// Designated initializer with real production defaults; tests may inject mocks.
    public init(
        magpieCollector: any MagpieCollectorProtocol = MagpieCollector(metadataOnly: true),
        hookServer: any HookServerProtocol = HookServer(port: 47321),
        merger: any StatusMerging = StatusMerger(),
        updater: any ReleaseUpdating = GitHubReleaseUpdater(),
        launchAtLoginManager: any LaunchAtLoginManaging = LaunchAgentLoginManager(),
        notificationManager: any UserNotificationManaging = SystemUserNotificationManager(),
        enableBackgroundUpdateCheck: Bool = true,
        hookHomeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        hookApplicationsDirectory: URL = HookInstaller.defaultApplicationsDirectory,
        hookExecutableSearchPaths: [String]? = nil
    ) {
        let defaults = UserDefaults.standard
        self.updater = updater
        self.launchAtLoginManager = launchAtLoginManager
        self.notificationManager = notificationManager
        self.enableBackgroundUpdateCheck = enableBackgroundUpdateCheck
        self.hookHomeDirectory = hookHomeDirectory
        self.hookApplicationsDirectory = hookApplicationsDirectory
        self.hookExecutableSearchPaths = hookExecutableSearchPaths
            ?? HookInstaller.defaultExecutableSearchPaths(homeDirectory: hookHomeDirectory)
        self.autoUpdateEnabled = defaults.object(forKey: DefaultsKey.autoUpdateEnabled) as? Bool ?? true
        self.notificationsEnabled = defaults.object(forKey: DefaultsKey.notificationsEnabled) as? Bool ?? true
        let saved = defaults.dictionary(forKey: DefaultsKey.sectorColors) as? [String: String] ?? [:]
        self.customSectorColors = Dictionary(uniqueKeysWithValues: saved.compactMap { key, value in
            AgentKind(rawValue: key).map { ($0, value) }
        })
        self.magpieCollector = magpieCollector
        self.hookServer = hookServer
        self.merger = merger
        self.hookPort = hookServer.port
        launchAtLoginManager.syncIfEnabled()
        self.launchAtLoginEnabled = launchAtLoginManager.isEnabled
        refreshHookStatuses()
    }

    // MARK: Launch at login

    public func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try launchAtLoginManager.setEnabled(enabled)
            launchAtLoginEnabled = launchAtLoginManager.isEnabled
            launchAtLoginError = nil
        } catch {
            launchAtLoginEnabled = launchAtLoginManager.isEnabled
            launchAtLoginError = error.localizedDescription
            launchAtLoginErrorClearTask?.cancel()
            launchAtLoginErrorClearTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(4))
                guard !Task.isCancelled else { return }
                self?.launchAtLoginError = nil
            }
        }
    }

    // MARK: Hook / plugin auto-import

    public func refreshHookStatuses() {
        hookStatuses = HookInstaller.allStatuses(
            homeDirectory: hookHomeDirectory,
            applicationsDirectory: hookApplicationsDirectory,
            executableSearchPaths: hookExecutableSearchPaths
        )
    }

    public func installHook(for target: HookTarget) {
        do {
            try HookInstaller.install(
                target: target,
                port: hookPort,
                homeDirectory: hookHomeDirectory
            )
            refreshHookStatuses()
            let message: String
            switch target {
            case .antigravity:
                message = "已导入 Antigravity 插件"
            case .claudeCode:
                message = "已导入 Claude Code Hook，请重启会话生效"
            case .codex:
                if hookStatuses[.codex]?.needsTrust == true {
                    message = "已导入 Codex Hook，请点击“终端授权”完成首次信任（桌面端需重启）"
                } else {
                    message = "已导入 Codex Hook"
                }
            case .opencode:
                message = "已导入 OpenCode 插件，请重启 OpenCode 生效"
            case .geminiCLI:
                message = "已导入 Gemini CLI Hook，请重启会话生效"
            case .cursor:
                message = "已导入 Cursor Hook，请重启 Cursor 生效"
            case .windsurf:
                message = "已导入 Windsurf Hook，请重启 Windsurf 生效"
            case .copilot:
                message = "已导入 GitHub Copilot CLI Hook"
            case .cline:
                message = "已导入 Cline Hook（~/Documents/Cline/Hooks）"
            case .qwenCode:
                message = "已导入 Qwen Code Hook"
            case .droid:
                message = "已导入 Droid Hook"
            }
            setHookActionMessage(message, isError: false)
        } catch {
            refreshHookStatuses()
            setHookActionMessage("导入 \(target.displayName) 失败：\(error.localizedDescription)", isError: true)
        }
    }

    public func uninstallHook(for target: HookTarget) {
        do {
            try HookInstaller.uninstall(target: target, homeDirectory: hookHomeDirectory)
            refreshHookStatuses()
            setHookActionMessage("已移除 \(target.displayName) Hook / 插件", isError: false)
        } catch {
            refreshHookStatuses()
            setHookActionMessage("移除 \(target.displayName) 失败：\(error.localizedDescription)", isError: true)
        }
    }

    /// Installs hooks/plugins only for locally detected agents.
    public func installAllHooks() {
        let detected = detectedHookTargets
        guard !detected.isEmpty else {
            refreshHookStatuses()
            setHookActionMessage("未检测到可自动导入的本地 Agent", isError: false)
            return
        }
        do {
            try HookInstaller.installAll(
                port: hookPort,
                homeDirectory: hookHomeDirectory,
                applicationsDirectory: hookApplicationsDirectory,
                executableSearchPaths: hookExecutableSearchPaths
            )
            refreshHookStatuses()
            setHookActionMessage("已一键导入 \(detected.count) 个已检测 Agent 的 Hook / 插件", isError: false)
        } catch {
            refreshHookStatuses()
            setHookActionMessage("全部导入失败：\(error.localizedDescription)", isError: true)
        }
    }

    /// Opens an interactive Terminal window running `codex` so the user can approve
    /// Codex 0.177+'s one-time hook trust prompt.
    public func launchCodexTrustInTerminal() {
        do {
            let scriptURL = try HookInstaller.prepareCodexTrustCommandScript()
            if NSWorkspace.shared.open(scriptURL) {
                setHookActionMessage("已打开终端，请在 Codex 中确认信任 Hook（桌面端授权后需重启）", isError: false)
            } else {
                setHookActionMessage("无法启动终端程序，请手动在终端运行 codex 完成信任", isError: true)
            }
        } catch {
            setHookActionMessage("准备终端授权脚本失败：\(error.localizedDescription)", isError: true)
        }
    }

    private func setHookActionMessage(_ message: String, isError: Bool) {
        hookMessageClearTask?.cancel()
        hookActionIsError = isError
        hookActionMessage = message
        hookMessageClearTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            self?.hookActionMessage = nil
        }
    }

    // MARK: Monitoring lifecycle

    /// Starts the hook server (once) and begins the periodic refresh loop.
    public func startMonitoring() {
        guard monitorTask == nil else { return }
        refreshNotificationPermission()

        if becomeActiveObserver == nil {
            becomeActiveObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refreshHookStatuses()
                    await self?.syncNotificationPermission()
                }
            }
        }

        if enableBackgroundUpdateCheck {
            updateTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(5))
                while !Task.isCancelled, self != nil {
                    if self?.autoUpdateEnabled == true, self?.updatePhase.isBusy == false {
                        await self?.performUpdateCheck(manual: false)
                    }
                    try? await Task.sleep(for: .seconds(21600))
                }
            }
        }

        monitorTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.startHookServerIfNeeded()
                await self.performRefresh()
                let delay = max(0.25, self.refreshInterval)
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
        }
    }

    /// Cancels the refresh loop and stops the hook server.
    public func stopMonitoring() {
        monitorTask?.cancel()
        monitorTask = nil
        updateTask?.cancel()
        updateTask = nil
        if let becomeActiveObserver {
            NotificationCenter.default.removeObserver(becomeActiveObserver)
            self.becomeActiveObserver = nil
        }
        Task { [weak self] in
            guard let self else { return }
            await self.hookServer.stop()
            self.hookServerRunning = false
            self.didAttemptHookStart = false
        }
    }

    public func checkForUpdates(manual: Bool = true) {
        guard !updatePhase.isBusy else { return }
        let previous = updatePhase
        updatePhase = .checking
        Task { await performUpdateCheck(manual: manual, previous: previous) }
    }

    private func performUpdateCheck(manual: Bool, previous: UpdatePhase? = nil) async {
        let prior = previous ?? updatePhase
        if previous == nil { updatePhase = .checking }
        do {
            let release = try await updater.checkLatestRelease()
            try Task.checkCancellation()
            updatePhase = release.map(UpdatePhase.available) ??
                .upToDate(currentVersion: currentAppVersion, checkedAt: Date())
        } catch {
            updatePhase = manual ? .failed(error.localizedDescription) : prior
        }
    }

    public func installAvailableUpdate() {
        guard case .available(let release) = updatePhase else { return }
        updatePhase = .downloading(release)
        Task {
            do {
                let outcome = try await updater.downloadAndInstall(release) { [weak self] phase in
                    self?.updatePhase = phase
                }
                switch outcome {
                case .relaunching:
                    updatePhase = .readyToRelaunch(release)
                    NSApp.terminate(nil)
                case .revealedInFinder:
                    updatePhase = .manualInstallRequired(release, message: "请在访达中将 SereinBar 拖入“应用程序”")
                }
            } catch {
                updatePhase = .failed(error.localizedDescription)
            }
        }
    }

    public func openReleasesPage() {
        NSWorkspace.shared.open(updater.releasesPageURL)
    }

    /// Triggers an immediate collection cycle without waiting for the timer.
    public func refreshNow() {
        Task { [weak self] in
            await self?.performRefresh()
        }
    }

    private func startHookServerIfNeeded() async {
        guard !hookServerRunning, !didAttemptHookStart else { return }
        didAttemptHookStart = true
        do {
            await hookServer.setOnEvent { [weak self] in
                Task { @MainActor [weak self] in
                    await self?.applyHooksImmediately()
                }
            }
            try await hookServer.start()
            hookServerRunning = true
            hookPort = hookServer.port
            if let message = lastError, message.hasPrefix("Hook server failed to start") {
                lastError = nil
            }
        } catch {
            hookServerRunning = false
            lastError = "Hook server failed to start on port \(hookServer.port): \(error.localizedDescription)"
        }
    }

    private var completionTracker = CompletionFlashTracker()
    private var expiryTask: Task<Void, Never>?
    private var mergeGeneration = 0

    private func applyHooksImmediately() async {
        mergeGeneration += 1
        let generation = mergeGeneration
        let hooks = await hookServer.activeEventRecords(now: Date())
        guard generation == mergeGeneration else { return }
        let now = Date()
        let merged = merger.merge(magpie: lastMagpie, processes: [], hooks: hooks, now: now, hookOnly: true)
        let previous = snapshot
        publish(merged, now: now)
        notifyIfNeeded(previous: previous, current: snapshot)
    }

    private func publish(_ merged: DashboardSnapshot, now: Date) {
        var displayed = merged
        displayed.agents = completionTracker.update(merged.agents, now: now)
        snapshot = displayed
        expiryTask?.cancel()
        expiryTask = nil
        guard let deadline = completionTracker.nextExpiry else { return }
        expiryTask = Task { [weak self] in
            let delay = max(0, deadline.timeIntervalSinceNow)
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.publish(merged, now: Date())
        }
    }

    private func performRefresh() async {
        if isRefreshing {
            needsFollowUpRefresh = true
            return
        }
        isRefreshing = true
        defer { isRefreshing = false }

        repeat {
            needsFollowUpRefresh = false
            lastMagpie = await magpieCollector.collect()
            await applyHooksImmediately()
        } while needsFollowUpRefresh
    }

    // MARK: Agent activation

    /// Best-effort activation of the agent: focuses its macOS app when available,
    /// otherwise reveals the project directory in Finder.
    public func activateAgent(_ item: AgentStatusItem) {
        let workspace = NSWorkspace.shared

        if let bundleID = item.kind.bundleIdentifier,
           let appURL = workspace.urlForApplication(withBundleIdentifier: bundleID) {
            openApplication(at: appURL, named: item.name)
            return
        }

        if let appName = item.kind.appName, !appName.isEmpty,
           let appURL = Self.locatedApplicationURL(named: appName) {
            openApplication(at: appURL, named: item.name)
            return
        }

        if let projectPath = item.projectPath, !projectPath.isEmpty {
            let url = URL(fileURLWithPath: projectPath)
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: projectPath, isDirectory: &isDirectory) {
                if isDirectory.boolValue {
                    workspace.activateFileViewerSelecting([url])
                } else {
                    workspace.activateFileViewerSelecting([url.deletingLastPathComponent()])
                }
                return
            }
        }

        lastError = "No activatable application or project path for \(item.name)."
    }

    private func openApplication(at appURL: URL, named name: String) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: appURL, configuration: configuration) { [weak self] _, error in
            guard let error else { return }
            Task { @MainActor [weak self] in
                self?.lastError = "Failed to activate \(name): \(error.localizedDescription)"
            }
        }
    }

    /// Locates `<appName>.app` in the standard application folders.
    private static func locatedApplicationURL(named appName: String) -> URL? {
        let candidates = [
            "/Applications/\(appName).app",
            "\(NSHomeDirectory())/Applications/\(appName).app",
            "/System/Applications/\(appName).app"
        ]
        for path in candidates where FileManager.default.fileExists(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        return nil
    }

    // MARK: Notifications

    public func refreshNotificationPermission() {
        Task { [weak self] in
            await self?.syncNotificationPermission()
        }
    }

    public func syncNotificationPermission() async {
        let status = await notificationManager.permissionStatus()
        notificationPermission = status
        if status.canDeliver, pendingEnableNotificationsAfterSettings {
            pendingEnableNotificationsAfterSettings = false
            notificationsEnabled = true
            if status == .authorizedBannerMuted {
                setNotificationFeedback("系统通知已开启，但提醒样式为“无”（建议改为“横幅”）", isError: true)
            } else {
                setNotificationFeedback("已检测到系统通知开启，已自动同步启用", isError: false)
            }
        }
    }

    public func setNotificationsEnabled(_ enabled: Bool) {
        if !enabled {
            pendingEnableNotificationsAfterSettings = false
            notificationsEnabled = false
            notificationFeedback = nil
            return
        }
        Task { [weak self] in
            await self?.enableNotificationsWithPermissionCheck()
        }
    }

    public func requestNotificationPermission() {
        Task { [weak self] in
            await self?.enableNotificationsWithPermissionCheck()
        }
    }

    public func enableNotificationsWithPermissionCheck() async {
        let status = await notificationManager.permissionStatus()
        notificationPermission = status
        switch status {
        case .authorized:
            pendingEnableNotificationsAfterSettings = false
            notificationsEnabled = true
            setNotificationFeedback("桌面通知已启用", isError: false)
        case .authorizedBannerMuted:
            pendingEnableNotificationsAfterSettings = false
            notificationsEnabled = true
            setNotificationFeedback("系统提醒样式当前为“无”，建议前往系统设置改为“横幅”", isError: true)
        case .notDetermined:
            do {
                let granted = try await notificationManager.requestAuthorization()
                let updated = await notificationManager.permissionStatus()
                notificationPermission = updated
                if granted || updated.canDeliver {
                    pendingEnableNotificationsAfterSettings = false
                    notificationsEnabled = true
                    setNotificationFeedback("已获批并开启桌面通知", isError: false)
                } else {
                    notificationsEnabled = false
                    setNotificationFeedback("通知权限未授予，可在系统设置中开启", isError: true)
                }
            } catch {
                notificationsEnabled = false
                setNotificationFeedback("请求通知权限失败：\(error.localizedDescription)", isError: true)
            }
        case .denied:
            pendingEnableNotificationsAfterSettings = true
            notificationsEnabled = false
            setNotificationFeedback("系统设置中未开启通知权限，请点击“前往开启”", isError: true)
        case .unavailable:
            notificationsEnabled = false
            setNotificationFeedback("仅支持在 SereinBar.app 应用包中使用桌面通知", isError: true)
        }
    }

    public func openSystemNotificationSettings() {
        pendingEnableNotificationsAfterSettings = true
        notificationManager.openSystemNotificationSettings()
    }

    public func sendTestNotification() {
        Task { [weak self] in
            await self?.performSendTestNotification()
        }
    }

    public func performSendTestNotification() async {
        var status = await notificationManager.permissionStatus()
        notificationPermission = status

        if status == .notDetermined {
            do {
                _ = try await notificationManager.requestAuthorization()
                status = await notificationManager.permissionStatus()
                notificationPermission = status
            } catch {
                setNotificationFeedback("请求通知权限失败：\(error.localizedDescription)", isError: true)
                return
            }
        }

        switch status {
        case .authorized, .authorizedBannerMuted:
            notificationsEnabled = true
            do {
                try await notificationManager.postNotification(
                    identifier: "SereinBar.test.\(UUID().uuidString)",
                    title: "SereinBar · 通知测试",
                    body: "桌面通知正常工作！当 Agent 等待批准或执行出错时会第一时间提醒你。"
                )
                if status == .authorizedBannerMuted {
                    setNotificationFeedback("已发送（系统提醒样式为“无”，改为“横幅”才能在右上角弹窗）", isError: true)
                } else {
                    setNotificationFeedback("已发送测试通知，请留意屏幕右上角", isError: false)
                }
            } catch {
                setNotificationFeedback("发送通知失败：\(error.localizedDescription)", isError: true)
            }
        case .denied, .notDetermined:
            pendingEnableNotificationsAfterSettings = true
            notificationsEnabled = false
            setNotificationFeedback("系统设置中未开启通知权限，请先点击“前往开启”", isError: true)
        case .unavailable:
            setNotificationFeedback("仅支持在 SereinBar.app 应用包中发送桌面通知", isError: true)
        }
    }

    private func setNotificationFeedback(_ message: String, isError: Bool) {
        notificationFeedbackClearTask?.cancel()
        notificationFeedbackIsError = isError
        notificationFeedback = message
        notificationFeedbackClearTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            self?.notificationFeedback = nil
        }
    }

    /// Compares the previous and current snapshots and posts a user notification for
    /// agents that newly entered `waitingApproval` or `error`.
    public func notifyIfNeeded(previous: DashboardSnapshot, current: DashboardSnapshot) {
        guard notificationsEnabled else { return }

        var previousStates: [String: AgentRunState] = [:]
        for agent in previous.agents {
            previousStates[agent.id] = agent.state
        }

        var alerts: [AgentStatusItem] = []
        for agent in current.agents {
            let oldState = previousStates[agent.id]
            switch agent.state {
            case .waitingApproval, .error:
                if oldState != agent.state {
                    alerts.append(agent)
                }
            default:
                break
            }
        }

        guard !alerts.isEmpty else { return }
        Task { [weak self] in
            await self?.deliver(alerts)
        }
    }

    private func deliver(_ alerts: [AgentStatusItem]) async {
        let status = await notificationManager.permissionStatus()
        notificationPermission = status
        guard status.canDeliver else { return }

        for agent in alerts {
            let title: String
            let body: String
            switch agent.state {
            case .waitingApproval:
                title = "SereinBar · \(agent.name) 等待你的批准"
                body = agent.detail ?? "请前往对应工具确认并放行操作。"
            case .error:
                title = "SereinBar · \(agent.name) 执行出错"
                body = agent.detail ?? "Agent 报告了一个错误。"
            default:
                continue
            }
            let identifier = "SereinBar.\(agent.id).\(agent.state.rawValue).\(Int(Date().timeIntervalSince1970))"
            try? await notificationManager.postNotification(identifier: identifier, title: title, body: body)
        }
    }
}
