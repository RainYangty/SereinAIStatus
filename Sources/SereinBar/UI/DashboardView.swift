//
//  DashboardView.swift
//  SereinBar
//
//  Floating Liquid Glass capsule stack (DuoBar style): each agent, settings
//  section and bottom action is its own frosted capsule,
//  with fully transparent gaps between them.
//

import AppKit
import SwiftUI

// MARK: - Console mode

enum ConsoleMode: Equatable {
    case agents
    case settings
}

// MARK: - Height reporting

private struct ConsoleHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

// Report the presentation height on each spring tick so AppKit follows SwiftUI.
private struct ConsoleHeightReporter: View, Animatable {
    var height: CGFloat
    var animatableData: CGFloat {
        get { height }
        set { height = newValue }
    }

    var body: some View {
        Color.clear.preference(key: ConsoleHeightKey.self, value: height)
    }
}

// MARK: - DashboardView

@MainActor
public struct DashboardView: View {
    private static let contentWidth: CGFloat = 316
    private static let outerPadding: CGFloat = 8
    static let panelWidth = contentWidth + 2 * outerPadding

    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var appState: AppState
    public let onHeightChange: (@MainActor (CGFloat) -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var morphNS
    @State private var agentsExpanded = true

    @State private var mode: ConsoleMode = .agents
    @State private var copiedKey: String?
    @State private var manualCopyExpanded = false

    public init(
        appState: AppState,
        onHeightChange: (@MainActor (CGFloat) -> Void)? = nil
    ) {
        self.appState = appState
        self.onHeightChange = onHeightChange
    }

    private var runningTestCurl: String {
        let payload = #"{"agent":"claudeCode","state":"running","toolName":"Bash","detail":"Running from SereinBar"}"#
        return "curl -s -X POST http://127.0.0.1:\(appState.hookPort)/event -H 'Content-Type: application/json' -d '\(payload)'"
    }

    public var body: some View {
        VStack(spacing: 8) {
            if appState.snapshot.lowQuotaWarning {
                lowQuotaCapsule
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            switch mode {
            case .agents:
                updateBanner
                agentsStack
            case .settings:
                settingsStack
            }

            bottomBar
        }
        .frame(width: Self.contentWidth)
        .fixedSize(horizontal: false, vertical: true)
        .padding(Self.outerPadding)
        .background(
            GeometryReader { proxy in
                ConsoleHeightReporter(height: proxy.size.height)
            }
        )
        .onPreferenceChange(ConsoleHeightKey.self) { height in
            guard height > 0 else { return }
            MainActor.assumeIsolated {
                onHeightChange?(height)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func setExpanded(_ expanded: Bool) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.82)) {
            agentsExpanded = expanded
        }
    }

    // MARK: Low-quota capsule

    private var lowQuotaCapsule: some View {
        LiquidGlassCapsule(
            height: 50,
            tint: Color(hex: "#FFCC00"),
            contentPadding: EdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 14)
        ) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(Color.orange.opacity(0.22))
                        .frame(width: 32, height: 32)
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color.primary)
                }

                Text("额度预警 · 剩余仅 \(PercentFormatter.remaining(appState.snapshot.lowestRemainingPercent))")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)

                Spacer(minLength: 0)
            }
        }
    }

    // MARK: Agents stack

    @ViewBuilder
    private var agentsStack: some View {
        let agents = appState.displayedRingAgents

        if agents.isEmpty {
            LiquidGlassCapsule(
                height: 56,
                contentPadding: EdgeInsets(top: 0, leading: 9, bottom: 0, trailing: 10)
            ) {
                HStack(spacing: 9) {
                    ZStack {
                        AgentIconWell()
                            .overlay { Circle().strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.5) }
                        Image(systemName: "sparkles")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(Color(hex: "#1F2937").opacity(0.82))
                    }
                    .frame(width: 38, height: 38)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("全员摸鱼中")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.primary)
                        let snapshot = appState.snapshot
                        let connection = snapshot.magpieOnline ? "Magpie 已连接" : "Magpie 离线"
                        ConsoleSubtitle(
                            color: snapshot.magpieOnline ? .green : .gray,
                            text: "LOLLYGAGGING · \(connection) · 今日 \(TokenFormatter.format(snapshot.totalTokensToday)) tok"
                        )
                    }
                    Spacer(minLength: 0)
                }
            }
        } else if agentsExpanded {
            VStack(spacing: 8) {
                agentCards(agents, expanded: true)
            }
            .transition(.identity)
        } else {
            HStack(spacing: 8) {
                agentCards(agents, expanded: false)
            }
            .transition(.identity)
        }
    }

    private func agentCards(_ agents: [AgentStatusItem], expanded: Bool) -> some View {
        let counts = Dictionary(grouping: agents, by: \.kind).mapValues(\.count)
        return ForEach(Array(agents.enumerated()), id: \.element.id) { index, agent in
            AgentGlassCapsule(item: agent, showSession: counts[agent.kind, default: 0] > 1,
                              expanded: expanded, isAnimating: appState.isConsoleVisible, morphNS: morphNS) {
                if expanded {
                    appState.activateAgent(agent)
                } else {
                    setExpanded(true)
                }
            }
            .transaction { transaction in
                if !reduceMotion {
                    // Fold the lowest row first so it clears the rising action bar.
                    let order = expanded ? index : agents.count - 1 - index
                    transaction.animation = transaction.animation?.delay(Double(order) * 0.035)
                }
            }
        }
    }

    private var hooksQuickCopyCapsule: some View {
        let detected = appState.detectedHookTargets

        return LiquidGlassCapsule(
            cornerRadius: 28,
            contentPadding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 12)
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text("Hook / 插件导入")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.primary)
                    Text("已检测 \(detected.count)")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Color.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.primary.opacity(colorScheme == .light ? 0.08 : 0.12)))
                        .fixedSize()
                    Spacer(minLength: 0)
                    Button {
                        appState.installAllHooks()
                    } label: {
                        Text("全部导入")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color.primary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color.accentColor.opacity(detected.isEmpty ? 0.06 : 0.16)))
                            .overlay(Capsule().strokeBorder(
                                Color.accentColor.opacity(detected.isEmpty ? 0.14 : 0.30),
                                lineWidth: 0.8
                            ))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(detected.isEmpty)
                    .opacity(detected.isEmpty ? 0.55 : 1)
                    .help("一键导入已检测到的本地 Agent Hook / 插件")
                }

                if detected.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Color.secondary)
                        Text("未检测到可自动导入的本地 Agent")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.secondary)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 4)
                } else {
                    ForEach(detected) { target in
                        hookTargetRow(target)
                    }
                }

                if let message = appState.hookActionMessage {
                    HStack(spacing: 5) {
                        Image(systemName: appState.hookActionIsError
                              ? "exclamationmark.circle.fill"
                              : "checkmark.circle.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(appState.hookActionIsError ? Color(hex: "#FF453A") : Color(hex: "#22C55E"))
                        Text(message)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Color.primary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .transition(.opacity)
                }

                DisclosureGroup(isExpanded: $manualCopyExpanded) {
                    VStack(alignment: .leading, spacing: 4) {
                        hookRow(
                            key: "claude",
                            kind: .claudeCode,
                            title: "Claude Code",
                            snippet: HookInstaller.claudeSnippet(port: appState.hookPort)
                        )
                        hookRow(
                            key: "codex",
                            kind: .codex,
                            title: "Codex",
                            snippet: HookInstaller.codexSnippet(port: appState.hookPort)
                        )
                        hookRow(
                            key: "curl",
                            kind: nil,
                            title: "Test curl · 等待确认",
                            snippet: HookInstaller.testCurlCommand(port: appState.hookPort)
                        )
                        hookRow(
                            key: "curlRunning",
                            kind: nil,
                            title: "Test curl · 运行中",
                            snippet: runningTestCurl
                        )
                    }
                    .padding(.top, 4)
                } label: {
                    Text("手动复制 / 测试命令")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.secondary)
                }
                .tint(Color.secondary)
            }
        }
    }

    private func hookTargetRow(_ target: HookTarget) -> some View {
        let status = appState.hookStatuses[target]
        let installed = status?.installed ?? false
        let needsTrust = installed && (status?.needsTrust ?? false)
        let hasWarning = installed && (status?.warningLabel != nil)

        return HStack(spacing: 8) {
            AgentBrandIcon(kind: target.agentKind, size: 17)

            Text(target.displayName)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color.primary)
                .lineLimit(1)

            Spacer(minLength: 4)

            HStack(spacing: 4) {
                Circle()
                    .fill(
                        hasWarning
                            ? Color(hex: "#FF9F0A")
                            : (installed ? Color(hex: "#22C55E") : Color.secondary.opacity(0.5))
                    )
                    .frame(width: 5, height: 5)
                Text(
                    hasWarning
                        ? (status?.warningLabel ?? "待信任")
                        : (installed ? "已接入" : "未接入")
                )
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.primary)
                    .fixedSize()
            }
            .help(status?.warningDetail ?? (needsTrust ? "Codex Hook 尚未在终端完成首次信任授权" : (status?.configPath ?? target.displayName)))

            if needsTrust {
                Button {
                    appState.launchCodexTrustInTerminal()
                } label: {
                    Text("终端授权")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.primary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.accentColor.opacity(0.20)))
                        .overlay(
                            Capsule().strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 0.8)
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .fixedSize()
                .help("打开终端运行 codex 以确认首次 Hook 信任")
            }

            Button {
                appState.installHook(for: target)
            } label: {
                Text(installed ? "更新" : "导入")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.primary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        Capsule().fill(Color.primary.opacity(colorScheme == .light ? 0.10 : 0.14))
                    )
                    .overlay(
                        Capsule().strokeBorder(
                            Color.primary.opacity(colorScheme == .light ? 0.10 : 0.14),
                            lineWidth: 0.8
                        )
                    )
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .fixedSize()
            .help(installed ? "更新 \(target.displayName) Hook" : "导入 \(target.displayName) Hook")

            if installed {
                Button {
                    appState.uninstallHook(for: target)
                } label: {
                    Image(systemName: "xmark.circle")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.secondary)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("移除 \(target.displayName) Hook / 插件")
            }
        }
        .padding(.vertical, 3)
    }

    private func hookRow(key: String, kind: AgentKind?, title: String, snippet: String) -> some View {
        let copied = copiedKey == key

        return HStack(spacing: 8) {
            if let kind {
                AgentBrandIcon(kind: kind, size: 17)
            } else {
                Image(systemName: "terminal")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.secondary)
                    .frame(width: 17, height: 17)
            }

            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color.primary)
                .lineLimit(1)

            Spacer(minLength: 4)

            Button {
                copyToPasteboard(snippet, key: key)
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 9, weight: .bold))
                    Text(copied ? "已复制" : "复制")
                        .font(.system(size: 10.5, weight: .semibold))
                }
                .foregroundStyle(Color.primary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    Capsule().fill(
                        copied ? Color(hex: "#34D399").opacity(0.18) : Color.primary.opacity(colorScheme == .light ? 0.10 : 0.14)
                    )
                )
                .overlay(
                    Capsule().strokeBorder(
                        copied ? Color(hex: "#34D399").opacity(0.4) : Color.primary.opacity(colorScheme == .light ? 0.10 : 0.14),
                        lineWidth: 0.8
                    )
                )
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help("复制到剪贴板")
        }
        .padding(.vertical, 3)
    }

    private func copyToPasteboard(_ text: String, key: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        withAnimation(.easeOut(duration: 0.15)) {
            copiedKey = key
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            if copiedKey == key {
                withAnimation(.easeOut(duration: 0.15)) {
                    copiedKey = nil
                }
            }
        }
    }

    @ViewBuilder
    private var updateBanner: some View {
        switch appState.updatePhase {
        case .available(let release), .downloading(let release), .verifying(let release), .installing(let release):
            LiquidGlassCapsule(height: 48, contentPadding: EdgeInsets(top: 0, leading: 14, bottom: 0, trailing: 10)) {
                HStack {
                    Image(systemName: "arrow.down.circle")
                    Text("发现新版本 \(release.displayTagName)").lineLimit(1)
                    Spacer(minLength: 0)
                    updateButton(compact: true)
                }
                .font(.system(size: 13, weight: .semibold))
            }
        default: EmptyView()
        }
    }

    private var updateStatus: String {
        switch appState.updatePhase {
        case .idle: "尚未检查更新"
        case .checking: "正在检查…"
        case .upToDate(_, let date): "已是最新版本 · \(date.formatted(date: .omitted, time: .shortened))"
        case .available(let release): "发现新版本 \(release.displayTagName)"
        case .downloading: "正在下载…"
        case .verifying: "正在验证…"
        case .installing: "正在安装…"
        case .readyToRelaunch: "正在重启…"
        case .manualInstallRequired(_, let message), .failed(let message): message
        }
    }

    private func updateButton(compact: Bool) -> some View {
        let phase = appState.updatePhase
        return Button {
            if case .available = phase {
                appState.installAvailableUpdate()
            } else {
                appState.checkForUpdates()
            }
        } label: {
            Group {
                if case .available(let release) = phase {
                    Text(compact ? "更新" : "立即安装 \(release.displayTagName)")
                } else {
                    Text(phase.isBusy ? updateStatus : "检查更新")
                }
            }
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(Color.accentColor.opacity(0.18), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(phase.isBusy)
    }

    private var updateSettings: some View {
        LiquidGlassCapsule(
            cornerRadius: 28,
            contentPadding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("软件更新").fontWeight(.semibold)
                    Spacer()
                    Text("v\(SemanticVersion.displayVersion(from: appState.currentAppVersion))")
                        .font(.system(size: 11, design: .monospaced))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.primary.opacity(0.10), in: Capsule())
                }
                HStack(spacing: 8) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .frame(width: 16, alignment: .center)
                    Text("自动检查更新")
                    Spacer(minLength: 0)
                    Toggle("自动检查更新", isOn: $appState.autoUpdateEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
                HStack(spacing: 8) {
                    if !appState.updatePhase.isBusy {
                        Text(updateStatus).font(.system(size: 11)).foregroundStyle(.secondary)
                            .lineLimit(2).help(updateStatus)
                    }
                    Spacer(minLength: 0)
                    updateButton(compact: false).fixedSize()
                    Button(action: appState.openReleasesPage) {
                        Label("打开 GitHub 发布页", systemImage: "arrow.up.right.square").labelStyle(.iconOnly)
                    }
                    .buttonStyle(.plain)
                    .help("打开 GitHub 发布页")
                }
            }
            .font(.system(size: 13, weight: .medium))
        }
    }

    @ViewBuilder
    private var notificationSyncRow: some View {
        switch appState.notificationPermission {
        case .denied:
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Color(hex: "#FF9F0A"))
                Text(appState.notificationFeedback ?? "系统设置中未允许通知")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.primary)
                    .lineLimit(2)
                Spacer(minLength: 4)
                notificationPillButton(title: "前往开启", accent: true) {
                    appState.openSystemNotificationSettings()
                }
            }
        case .notDetermined:
            HStack(spacing: 6) {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(appState.notificationFeedbackIsError ? Color(hex: "#FF9F0A") : Color.accentColor)
                Text(appState.notificationFeedback ?? "尚未授予系统通知权限")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.primary)
                    .lineLimit(2)
                Spacer(minLength: 4)
                notificationPillButton(title: "请求权限", accent: true) {
                    appState.requestNotificationPermission()
                }
                notificationPillButton(title: "测试", accent: false) {
                    appState.sendTestNotification()
                }
            }
        case .authorizedBannerMuted:
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Color(hex: "#FF9F0A"))
                Text(appState.notificationFeedback ?? "提醒样式为“无”，不会弹横幅")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.primary)
                    .lineLimit(2)
                Spacer(minLength: 4)
                notificationPillButton(title: "前往设置", accent: true) {
                    appState.openSystemNotificationSettings()
                }
            }
        case .authorized:
            if appState.notificationFeedbackIsError, let feedback = appState.notificationFeedback {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color(hex: "#FF453A"))
                    Text(feedback)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.primary)
                        .lineLimit(2)
                    Spacer(minLength: 0)
                }
            }
        case .unavailable:
            HStack(spacing: 6) {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Color.secondary)
                Text(appState.notificationFeedback ?? "当前运行环境不支持系统通知")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.primary)
                    .lineLimit(2)
                Spacer(minLength: 0)
            }
        }
    }

    private func notificationPillButton(title: String, accent: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Color.primary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    Capsule().fill(
                        accent
                            ? Color.accentColor.opacity(0.20)
                            : Color.primary.opacity(colorScheme == .light ? 0.10 : 0.14)
                    )
                )
                .overlay(
                    Capsule().strokeBorder(
                        accent
                            ? Color.accentColor.opacity(0.35)
                            : Color.primary.opacity(colorScheme == .light ? 0.10 : 0.14),
                        lineWidth: 0.8
                    )
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize()
    }

    // MARK: Settings stack

    @ViewBuilder
    private var settingsStack: some View {
        VStack(spacing: 8) {
            LiquidGlassCapsule(
                cornerRadius: 28,
                contentPadding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "bell.badge.fill")
                            .frame(width: 16, alignment: .center)
                        Text("桌面通知提醒")
                        Spacer(minLength: 0)
                        if appState.notificationPermission.canDeliver {
                            notificationPillButton(title: "测试", accent: false) {
                                appState.sendTestNotification()
                            }
                        }
                        Toggle("桌面通知提醒", isOn: Binding(
                            get: { appState.effectiveNotificationsEnabled },
                            set: { appState.setNotificationsEnabled($0) }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.primary)

                    notificationSyncRow

                    HStack(spacing: 8) {
                        Image(systemName: "power.circle.fill")
                            .frame(width: 16, alignment: .center)
                        Text("开机自启动")
                        Spacer(minLength: 0)
                        Toggle("开机自启动", isOn: Binding(
                            get: { appState.launchAtLoginEnabled },
                            set: { appState.setLaunchAtLogin($0) }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.primary)

                    if let error = appState.launchAtLoginError {
                        HStack(spacing: 5) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(Color(hex: "#FF453A"))
                            Text(error)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Color.primary)
                                .lineLimit(2)
                        }
                    }
                }
            }

            updateSettings

            LiquidGlassCapsule(
                cornerRadius: 28,
                contentPadding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)
            ) {
                VStack(spacing: 8) {
                    statusRow(
                        icon: "bird",
                        title: "Magpie 网关",
                        value: "127.0.0.1:3425",
                        online: appState.snapshot.magpieOnline,
                        onlineText: "在线",
                        offlineText: "离线"
                    )
                    statusRow(
                        icon: "antenna.radiowaves.left.and.right",
                        title: "Hook 纯插件监听模式",
                        value: "127.0.0.1:\(String(appState.hookPort))",
                        online: appState.hookServerRunning,
                        onlineText: "监听中",
                        offlineText: "未监听"
                    )

                    Button {
                        appState.refreshNow()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11, weight: .semibold))
                            Text("手动刷新")
                                .font(.system(size: 12, weight: .semibold))
                            Spacer(minLength: 0)
                            Text("立即采集")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(Color.secondary)
                        }
                        .foregroundStyle(Color.primary)
                        .padding(.horizontal, 10)
                        .frame(height: 32)
                        .background(Capsule().fill(Color.primary.opacity(colorScheme == .light ? 0.10 : 0.14)))
                        .overlay(Capsule().strokeBorder(Color.primary.opacity(colorScheme == .light ? 0.10 : 0.14), lineWidth: 0.8))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            hooksQuickCopyCapsule
        }
    }

    private func statusRow(
        icon: String,
        title: String,
        value: String,
        online: Bool,
        onlineText: String,
        offlineText: String
    ) -> some View {
        let color = online ? Color(hex: "#34D399") : Color(hex: "#8E99AB")

        return HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.secondary)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.primary)
                Text(value)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.secondary)
            }

            Spacer(minLength: 0)

            HStack(spacing: 4) {
                Circle()
                    .fill(color)
                    .frame(width: 6, height: 6)
                Text(online ? onlineText : offlineText)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Color.secondary)
            }
        }
    }

    // MARK: Bottom floating action bar

    private var bottomBar: some View {
        HStack(spacing: 8) {
            Group {
                if mode == .agents {
                    if appState.displayedRingAgents.isEmpty {
                        ConsoleAction(title: "立即刷新", icon: "arrow.clockwise") {
                            appState.refreshNow()
                        }
                    } else {
                        ConsoleAction(
                            title: agentsExpanded ? "收起" : "展开",
                            icon: agentsExpanded ? "rectangle.compress.vertical" : "rectangle.expand.vertical"
                        ) {
                            setExpanded(!agentsExpanded)
                        }
                    }
                } else {
                    ConsoleAction(title: "返回状态", icon: "chevron.left") {
                        toggleMode(.agents)
                    }
                }
            }
            .frame(maxWidth: .infinity)

            ConsoleAction(
                icon: "gearshape",
                active: mode == .settings
            ) {
                toggleMode(.settings)
            }

            ConsoleAction(
                icon: "power",
                destructive: true
            ) {
                NSApp.terminate(nil)
            }
        }
    }

    private func toggleMode(_ target: ConsoleMode) {
        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
            mode = (mode == target) ? .agents : target
        }
        if mode == .settings {
            appState.refreshHookStatuses()
            appState.refreshNotificationPermission()
        }
    }

}

private struct ConsoleAction: View {
    var title: String? = nil
    let icon: String
    var active = false
    var destructive = false
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        let quitting = destructive && hovering
        let foreground = quitting ? Color(hex: "#FF3B30") : (active ? Color.accentColor : .primary)
        Button(action: action) {
            LiquidGlassCapsule(
                height: 38,
                highlighted: active || hovering,
                interactive: true,
                tint: active || quitting ? foreground : nil,
                contentPadding: EdgeInsets()
            ) {
                HStack(spacing: 5) {
                    Image(systemName: icon)
                    if let title { Text(title) }
                }
                .font(.system(size: title == nil ? 15 : 13, weight: .medium))
                .foregroundStyle(foreground)
            }
            .frame(maxWidth: title == nil ? nil : .infinity)
            .frame(width: title == nil ? 38 : nil)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title ?? (destructive ? "退出" : "设置"))
        .accessibilityAddTraits(active ? .isSelected : [])
        .scaleEffect(hovering ? 1.025 : 1)
        .animation(.easeOut(duration: 0.15), value: hovering)
        .onHover { hovering = $0 }
    }
}

private struct ConsoleSubtitle: View {
    let color: Color
    let text: String

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text)
                .font(.system(size: 11.5).monospacedDigit())
                .minimumScaleFactor(0.75)
                .foregroundStyle(Color.secondary)
                .lineLimit(1)
        }
    }
}

private struct AgentIconWell: View {
    var body: some View {
        ZStack {
            Circle().fill(Color(hex: "#FBFCFF").opacity(0.95))
            Circle()
                .fill(AngularGradient(colors: [
                    Color(hex: "#BAE6FD"), Color(hex: "#E9D5FF"),
                    Color(hex: "#FBCFE8"), Color(hex: "#FEF3C7"),
                    Color(hex: "#A7F3D0"), Color(hex: "#BAE6FD")
                ], center: .center))
                .opacity(0.33)
            Circle().fill(RadialGradient(
                colors: [Color.white.opacity(0.85), .clear],
                center: .topLeading, startRadius: 0, endRadius: 28
            ))
        }
    }
}

// MARK: - AgentGlassCapsule

@MainActor
struct AgentGlassCapsule: View {
    @Environment(\.colorScheme) private var colorScheme
    let item: AgentStatusItem
    let showSession: Bool
    let expanded: Bool
    var isAnimating: Bool = true
    let morphNS: Namespace.ID
    let onActivate: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: onActivate) {
            LiquidGlassCapsule(
                height: expanded ? 56 : 44,
                highlighted: hovering,
                interactive: true,
                contentPadding: EdgeInsets()
            ) {
                HStack(spacing: 9) {
                    AgentIconWell()
                        .overlay { AgentBrandIcon(kind: item.kind, size: expanded ? 22 : 19) }
                        .overlay { AgentStatusRing(state: item.state, isAnimating: isAnimating) }
                        .matchedGeometryEffect(id: "icon-\(item.id)", in: morphNS)
                        .frame(width: expanded ? 38 : 32, height: expanded ? 38 : 32)

                    if expanded {
                        details
                            .transition(.opacity.combined(with: .offset(x: 12)))
                        Spacer(minLength: 0)
                    }
                }
                .padding(.horizontal, expanded ? 9 : 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(expanded ? "\(item.name) · \(item.state.consoleLabel)" : "展开 Agent 列表")
        .accessibilityLabel("\(item.name) · \(item.state.consoleLabel)")
    }

    private var details: some View {
        let copy = LivelyStatusCopy(item)
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(item.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.primary)
                if showSession {
                    Text(String(item.id.suffix(8)))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(Color.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.primary.opacity(colorScheme == .light ? 0.10 : 0.14), in: Capsule())
                        .fixedSize()
                }
            }
            HStack(spacing: 4) {
                Text(copy.phrase)
                    .font(.system(size: 11.5))
                    .tracking(0.2)
                    .foregroundStyle(item.state.consoleColor)
                    .fixedSize()
                if let metadata = copy.metadata {
                    Text("· \(metadata)")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.secondary)
                }
            }
        }
        .lineLimit(1)
    }
}

private extension AgentRunState {
    var consoleColor: Color {
        switch self {
        case .waitingApproval, .error: return .red
        case .running, .toolCalling: return Color(hex: "#007AFF")
        case .completed: return .green
        case .delegating: return .purple
        case .idle, .offline: return .gray
        }
    }
}

private struct AgentStatusRing: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let state: AgentRunState
    var isAnimating: Bool = true

    private var paused: Bool { reduceMotion || !isAnimating }

    private static let spectrum = AngularGradient(
        colors: [
            Color(hex: "#38BDF8"), Color(hex: "#60A5FA"), Color(hex: "#818CF8"),
            Color(hex: "#C084FC"), Color(hex: "#2DD4BF"), Color(hex: "#38BDF8")
        ],
        center: .center
    )

    var body: some View {
        switch state {
        case .running, .toolCalling:
            spinningGradientRing(color: Color(hex: "#007AFF"), period: 1.5)
        case .waitingApproval:
            spinningGradientRing(color: Color(hex: "#FF3B30"), period: 1.0)
        case .completed:
            spinningGradientRing(color: Color(hex: "#22C55E"), period: 1.2)
        case .error:
            Circle().strokeBorder(Color(hex: "#FF3B30"), lineWidth: 2.2)
        case .delegating:
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused)) { context in
                let seconds = context.date.timeIntervalSinceReferenceDate
                ZStack {
                    Circle()
                        .strokeBorder(Color.purple.opacity(0.14), lineWidth: 2.2)
                    Circle()
                        .strokeBorder(Self.spectrum, lineWidth: 2.2)
                        .rotationEffect(.degrees(paused ? -45 : (seconds / 4.0) * 360))
                }
            }
        case .idle, .offline:
            Circle().strokeBorder(Color.gray.opacity(0.45), lineWidth: 2.2)
        }
    }

    @ViewBuilder
    private func spinningGradientRing(color: Color, period: Double) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: paused)) { context in
            let seconds = context.date.timeIntervalSinceReferenceDate
            let gradient = AngularGradient(
                gradient: Gradient(stops: [
                    .init(color: color.opacity(0.02), location: 0.0),
                    .init(color: color.opacity(0.18), location: 0.35),
                    .init(color: color.opacity(0.65), location: 0.72),
                    .init(color: color, location: 0.96),
                    .init(color: color.opacity(0.02), location: 1.0)
                ]),
                center: .center
            )

            ZStack {
                Circle()
                    .strokeBorder(color.opacity(0.14), lineWidth: 2.2)
                Circle()
                    .strokeBorder(gradient, lineWidth: 2.2)
                    .rotationEffect(.degrees(paused ? -45 : (seconds / period) * 360))
            }
        }
    }
}
