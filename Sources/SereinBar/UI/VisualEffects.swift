//
//  VisualEffects.swift
//  SereinBar
//
//  Stage 2B: Shared Liquid Glass visual primitives, status orb, mini equalizer
//  and token formatting helpers used by the menu bar and dashboard.
//

import AppKit
import SwiftUI

// MARK: - VisualEffectBackground

/// Bridges `NSVisualEffectView` into SwiftUI for real behind-window vibrancy.
public struct VisualEffectBackground: NSViewRepresentable {
    public var material: NSVisualEffectView.Material
    public var blendingMode: NSVisualEffectView.BlendingMode
    public var state: NSVisualEffectView.State

    public init(
        material: NSVisualEffectView.Material = .hudWindow,
        blendingMode: NSVisualEffectView.BlendingMode = .behindWindow,
        state: NSVisualEffectView.State = .active
    ) {
        self.material = material
        self.blendingMode = blendingMode
        self.state = state
    }

    public func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = state
        view.isEmphasized = false
        view.wantsLayer = true
        view.shadow = nil
        view.layer?.shadowOpacity = 0
        view.layer?.cornerRadius = 0
        view.layer?.masksToBounds = true
        return view
    }

    public func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        if nsView.material != material { nsView.material = material }
        if nsView.blendingMode != blendingMode { nsView.blendingMode = blendingMode }
        if nsView.state != state { nsView.state = state }
    }
}

// MARK: - Color(hex:)

public extension Color {
    /// Creates a color from `#RGB`, `#RRGGBB` or `#RRGGBBAA` (with or without `#`).
    init(hex: String) {
        let cleaned = hex
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)

        let r, g, b, a: Double
        switch cleaned.count {
        case 8:
            r = Double((value >> 24) & 0xFF) / 255.0
            g = Double((value >> 16) & 0xFF) / 255.0
            b = Double((value >> 8) & 0xFF) / 255.0
            a = Double(value & 0xFF) / 255.0
        case 6:
            r = Double((value >> 16) & 0xFF) / 255.0
            g = Double((value >> 8) & 0xFF) / 255.0
            b = Double(value & 0xFF) / 255.0
            a = 1.0
        case 3:
            let ri = (value >> 8) & 0xF
            let gi = (value >> 4) & 0xF
            let bi = value & 0xF
            r = Double(ri * 17) / 255.0
            g = Double(gi * 17) / 255.0
            b = Double(bi * 17) / 255.0
            a = 1.0
        default:
            r = 0.55; g = 0.58; b = 0.64; a = 1.0
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }
}

// MARK: - AgentRunState UI helpers

public extension AgentRunState {
    /// Signature neon telemetry color for the state.
    var uiColor: Color {
        switch self {
        case .waitingApproval: return Color(hex: "#FFB020") // amber
        case .delegating:      return Color(hex: "#A855F7")
        case .toolCalling:     return Color(hex: "#22D3EE") // cyan
        case .running:         return Color(hex: "#34D399") // emerald / mint
        case .error:           return Color(hex: "#FF453A") // crimson
        case .completed:       return Color(hex: "#22C55E")
        case .idle:            return Color(hex: "#8E99AB") // slate
        case .offline:         return Color(hex: "#5A6270") // dim gray
        }
    }

    /// AppKit counterpart, handy for menus / attributed titles.
    var uiNSColor: NSColor {
        switch self {
        case .waitingApproval: return NSColor(srgbRed: 1.00, green: 0.69, blue: 0.13, alpha: 1)
        case .delegating:      return NSColor.systemPurple
        case .toolCalling:     return NSColor(srgbRed: 0.13, green: 0.83, blue: 0.93, alpha: 1)
        case .running:         return NSColor(srgbRed: 0.20, green: 0.83, blue: 0.60, alpha: 1)
        case .error:           return NSColor(srgbRed: 1.00, green: 0.27, blue: 0.23, alpha: 1)
        case .completed:       return NSColor(srgbRed: 34/255, green: 197/255, blue: 94/255, alpha: 1)
        case .idle:            return NSColor(srgbRed: 0.56, green: 0.60, blue: 0.67, alpha: 1)
        case .offline:         return NSColor(srgbRed: 0.35, green: 0.38, blue: 0.44, alpha: 1)
        }
    }

    /// Compact Chinese label used in the menu bar and badges.
    var uiLabel: String {
        switch self {
        case .waitingApproval: return "等待确认"
        case .delegating:      return "调用其他 Agent"
        case .toolCalling:     return "调用工具"
        case .running:         return "运行中"
        case .error:           return "异常"
        case .completed:       return "已完成"
        case .idle:            return "空闲"
        case .offline:         return "离线"
        }
    }

    /// True when the state should show a pulsing halo.
    var shouldPulse: Bool {
        isActive || self == .error
    }

    /// SF Symbol used inside compact badges.
    var uiSymbolName: String {
        switch self {
        case .waitingApproval: return "hand.raised.fill"
        case .delegating:      return "person.2.fill"
        case .toolCalling:     return "wrench.and.screwdriver.fill"
        case .running:         return "bolt.fill"
        case .error:           return "exclamationmark.triangle.fill"
        case .completed:       return "checkmark.circle.fill"
        case .idle:            return "moon.fill"
        case .offline:         return "circle.dashed"
        }
    }
}

// MARK: - StatusOrbView

/// A crisp glowing status orb with an optional pulsing halo ring.
@MainActor
public struct StatusOrbView: View {
    public let state: AgentRunState
    public let size: CGFloat

    @State private var haloActive = false

    public init(state: AgentRunState, size: CGFloat = 9) {
        self.state = state
        self.size = size
    }

    private var pulseColor: Color {
        state == .error ? state.uiColor : state.uiColor
    }

    private var pulseDuration: Double {
        state == .waitingApproval ? 1.1 : (state == .error ? 1.3 : 1.6)
    }

    public var body: some View {
        ZStack {
            if state.shouldPulse {
                Circle()
                    .stroke(pulseColor.opacity(0.75), lineWidth: max(1, size * 0.16))
                    .frame(width: size, height: size)
                    .scaleEffect(haloActive ? 2.05 : 1.05)
                    .opacity(haloActive ? 0.0 : 0.85)
            }

            Circle()
                .fill(state.uiColor.opacity(0.28))
                .frame(width: size * 1.9, height: size * 1.9)
                .blur(radius: size * 0.55)

            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            state.uiColor.opacity(1.0),
                            state.uiColor.opacity(0.78)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size, height: size)
                .overlay(
                    Circle()
                        .strokeBorder(Color.white.opacity(0.45), lineWidth: max(0.6, size * 0.08))
                )
                .shadow(color: state.uiColor.opacity(state == .offline ? 0 : 0.7), radius: size * 0.55)
        }
        .frame(width: max(size * 2.1, 14), height: max(size * 2.1, 14))
        .onAppear { restartPulse() }
        .onChange(of: state) { _, _ in restartPulse() }
    }

    private func restartPulse() {
        haloActive = false
        guard state.shouldPulse else { return }
        DispatchQueue.main.async {
            withAnimation(
                .easeInOut(duration: pulseDuration)
                .repeatForever(autoreverses: false)
            ) {
                haloActive = true
            }
        }
    }
}

// MARK: - MiniEqualizerView

/// Three-bar live activity equalizer. Smooth animated bars when active,
/// calm flat dots when idle. Designed to sit in the menu bar.
@MainActor
public struct MiniEqualizerView: View {
    public let isActive: Bool
    public let color: Color
    public let height: CGFloat
    public let barWidth: CGFloat
    public let spacing: CGFloat
    public let idleColor: Color?

    public init(
        isActive: Bool,
        color: Color? = nil,
        height: CGFloat = 12,
        barWidth: CGFloat = 2.5,
        spacing: CGFloat = 2,
        idleColor: Color? = nil
    ) {
        self.isActive = isActive
        self.color = color ?? Color(hex: "#34D399")
        self.height = height
        self.barWidth = barWidth
        self.spacing = spacing
        self.idleColor = idleColor
    }

    private var bars: (Double, Double, Double) {
        guard isActive else { return (0.18, 0.18, 0.18) }
        let t = Date().timeIntervalSinceReferenceDate
        func wave(_ phase: Double, _ speed: Double) -> Double {
            let raw = sin(t * speed + phase)
            return 0.28 + 0.72 * abs(raw)
        }
        return (
            wave(0.0, 5.4),
            wave(1.9, 7.1),
            wave(3.7, 4.6)
        )
    }

    public var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isActive)) { _ in
            HStack(alignment: .center, spacing: spacing) {
                if isActive {
                    let values = bars
                    bar(values.0)
                    bar(values.1)
                    bar(values.2)
                } else {
                    ForEach(0..<3, id: \.self) { _ in
                        Capsule()
                            .fill((idleColor ?? color).opacity(0.55))
                            .frame(width: barWidth, height: max(2, barWidth))
                    }
                }
            }
            .frame(height: height, alignment: .center)
        }
    }

    private func bar(_ fraction: Double) -> some View {
        Capsule()
            .fill(
                LinearGradient(
                    colors: [color, color.opacity(0.72)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(width: barWidth, height: max(3, height * CGFloat(fraction)))
            .shadow(color: color.opacity(0.45), radius: 1.5)
    }
}

// MARK: - TokenFormatter

public enum TokenFormatter {
    /// Formats token counts compactly: `840`, `12.4K`, `1.2M`, `3.1B`.
    public static func format(_ count: Int) -> String {
        let value = Double(count)
        let sign = count < 0 ? "-" : ""
        let magnitude = abs(value)

        func trimmed(_ number: Double) -> String {
            let rounded = (number * 10).rounded() / 10
            if rounded == rounded.rounded() {
                return String(format: "%.0f", rounded)
            }
            return String(format: "%.1f", rounded)
        }

        switch magnitude {
        case 1_000_000_000...:
            return sign + trimmed(magnitude / 1_000_000_000) + "B"
        case 1_000_000...:
            return sign + trimmed(magnitude / 1_000_000) + "M"
        case 1_000...:
            return sign + trimmed(magnitude / 1_000) + "K"
        default:
            return sign + String(format: "%.0f", magnitude)
        }
    }

    /// Abbreviated input / output pair, e.g. `↑1.2K ↓340`.
    public static func pair(input: Int, output: Int) -> String {
        "↑\(format(input)) ↓\(format(output))"
    }
}

// MARK: - Shared glass card styling

public struct GlassCardModifier: ViewModifier {
    public var cornerRadius: CGFloat
    public var highlighted: Bool
    public var tint: Color

    public init(cornerRadius: CGFloat = 12, highlighted: Bool = false, tint: Color = .white) {
        self.cornerRadius = cornerRadius
        self.highlighted = highlighted
        self.tint = tint
    }

    public func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(tint.opacity(highlighted ? 0.095 : 0.05))
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.06), Color.white.opacity(0.0)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(highlighted ? 0.24 : 0.12),
                                Color.white.opacity(highlighted ? 0.08 : 0.035)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
            )
    }
}

public extension View {
    func glassCard(
        cornerRadius: CGFloat = 12,
        highlighted: Bool = false,
        tint: Color = .white
    ) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius, highlighted: highlighted, tint: tint))
    }
}

// MARK: - PercentFormatter

public enum PercentFormatter {
    /// Formats a 0...100 remaining percentage as `4%` or `4.5%`.
    public static func remaining(_ value: Double?) -> String {
        guard let value else { return "—" }
        let rounded = (value * 10).rounded() / 10
        if rounded == rounded.rounded() {
            return String(format: "%.0f%%", rounded)
        }
        return String(format: "%.1f%%", rounded)
    }
}

// MARK: - AgentBrandIcon

/// Crisp vector brand emblems tailored to each `AgentKind`.
/// Drawn in a normalized 0...100 design space via `Canvas`, with optional
/// monochrome rendering for compact menu bar contexts.
@MainActor
public struct AgentBrandIcon: View {
    public let kind: AgentKind
    public let size: CGFloat
    public let monochromeColor: Color?

    public init(kind: AgentKind, size: CGFloat = 24, monochromeColor: Color? = nil) {
        self.kind = kind
        self.size = size
        self.monochromeColor = monochromeColor
    }

    public var body: some View {
        Canvas { context, canvasSize in
            draw(in: &context, canvasSize: canvasSize)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    // MARK: Draw dispatch

    private func draw(in context: inout GraphicsContext, canvasSize: CGSize) {
        let side = min(canvasSize.width, canvasSize.height)
        guard side > 0 else { return }
        let unit = side / 100.0
        let offset = CGPoint(
            x: (canvasSize.width - side) / 2,
            y: (canvasSize.height - side) / 2
        )

        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: offset.x + x * unit, y: offset.y + y * unit)
        }

        func drawTemplate(_ image: NSImage?, with fill: GraphicsContext.Shading) {
            guard let image else { return }
            let bounds = CGRect(origin: offset, size: CGSize(width: side, height: side))
            context.clipToLayer { mask in
                mask.draw(Image(nsImage: image), in: bounds)
            }
            context.fill(Path(bounds), with: fill)
        }

        switch kind {
        case .claudeCode:
            drawTemplate(Self.clawd, with: .color(monochromeColor ?? Color(hex: "#D97757")))
        case .codex:
            let colors = [Color(hex: "#B1A7FF"), Color(hex: "#7A9DFF"), Color(hex: "#3941FF")]
            let inset: CGFloat = 100 * 0.5 / 19
            drawTemplate(Self.codex, with: shading(colors, from: pt(50, inset), to: pt(50, 100 - inset)))
        case .antigravity:
            let colors = [Color(hex: "#288BFF"), Color(hex: "#5455F5"), Color(hex: "#963BF5")]
            drawTemplate(Self.antigravity, with: shading(colors, from: pt(0, 80), to: pt(100, 20)))
        case .deepseekHarness:
            drawTemplate(Self.deepSeek, with: .color(monochromeColor ?? Color(hex: "#4D6BFE")))
        case .opencode:
            drawOpenCode(in: &context, pt: pt, unit: unit)
        case .vscode:
            drawVSCode(in: &context, pt: pt, unit: unit)
        case .rex:
            drawRex(in: &context, pt: pt, unit: unit)
        case .magpie:
            drawMagpie(in: &context, pt: pt, unit: unit)
        case .other:
            drawOther(in: &context, pt: pt, unit: unit)
        case .geminiCLI:
            drawTemplate(Self.geminiCLI, with: shading(
                [Color(hex: "#8AB4F8"), Color(hex: "#4285F4"), Color(hex: "#9B72CB")],
                from: pt(4, 4), to: pt(20, 20)))
        case .cursor:
            drawTemplate(Self.cursor, with: shading(
                [Color(hex: "#52525B"), Color(hex: "#27272A"), Color(hex: "#111827")],
                from: pt(5, 4), to: pt(20, 21)))
        case .windsurf:
            drawTemplate(Self.windsurf, with: shading(
                [Color(hex: "#67E8F9"), Color(hex: "#06B6D4"), Color(hex: "#0E7490")],
                from: pt(3, 5), to: pt(21, 20)))
        case .zed:
            drawTemplate(Self.zed, with: shading(
                [Color(hex: "#3B82F6"), Color(hex: "#084CCF")],
                from: pt(4, 3), to: pt(20, 21)))
        case .copilot:
            drawTemplate(Self.copilot, with: shading(
                [Color(hex: "#A78BFA"), Color(hex: "#8B5CF6"), Color(hex: "#6E40C9")],
                from: pt(3, 6), to: pt(21, 20)))
        case .cline:
            drawTemplate(Self.cline, with: shading(
                [Color(hex: "#34D399"), Color(hex: "#10B981")],
                from: pt(4, 4), to: pt(20, 20)))
        case .kimiCode:
            drawTemplate(Self.kimiCode, with: shading(
                [Color(hex: "#7DD3FC"), Color(hex: "#0EA5E9")],
                from: pt(3, 3), to: pt(21, 21)))
        case .qwenCode:
            drawTemplate(Self.qwenCode, with: shading(
                [Color(hex: "#818CF8"), Color(hex: "#6366F1")],
                from: pt(4, 3), to: pt(20, 21)))
        case .minimaxCode:
            drawTemplate(Self.minimaxCode, with: shading(
                [Color(hex: "#F9A8D4"), Color(hex: "#EC4899")],
                from: pt(3, 4), to: pt(21, 20)))
        case .devin:
            drawTemplate(Self.devin, with: shading(
                [Color(hex: "#67E8F9"), Color(hex: "#22D3EE"), Color(hex: "#0891B2")],
                from: pt(4, 3), to: pt(21, 21)))
        case .droid:
            drawTemplate(Self.droid, with: shading(
                [Color(hex: "#FDBA74"), Color(hex: "#F97316")],
                from: pt(3, 3), to: pt(21, 21)))
        case .goose:
            drawTemplate(Self.goose, with: shading(
                [Color(hex: "#5EEAD4"), Color(hex: "#14B8A6")],
                from: pt(4, 5), to: pt(20, 20)))
        case .pi:
            drawTemplate(Self.pi, with: shading(
                [Color(hex: "#C4B5FD"), Color(hex: "#8B5CF6")],
                from: pt(4, 8), to: pt(20, 18)))
        case .crush:
            drawTemplate(Self.crush, with: shading(
                [Color(hex: "#FDA4AF"), Color(hex: "#F43F5E")],
                from: pt(12, 4), to: pt(12, 21)))
        case .openClaw:
            drawTemplate(Self.openClaw, with: shading(
                [Color(hex: "#FCA5A5"), Color(hex: "#EF4444")],
                from: pt(4, 3), to: pt(20, 21)))
        case .grok:
            drawTemplate(Self.grok, with: shading(
                [Color(hex: "#CBD5E1"), Color(hex: "#94A3B8"), Color(hex: "#64748B")],
                from: pt(3, 3), to: pt(21, 21)))
        case .mistralVibe:
            drawTemplate(Self.mistralVibe, with: shading(
                [Color(hex: "#FCD34D"), Color(hex: "#F59E0B")],
                from: pt(12, 3), to: pt(12, 21)))
        case .jetbrains:
            drawTemplate(Self.jetbrains, with: shading(
                [Color(hex: "#FF318C"), Color(hex: "#EC4899")],
                from: pt(3, 3), to: pt(21, 21)))
        case .qoder:
            drawTemplate(Self.qoder, with: shading(
                [Color(hex: "#60A5FA"), Color(hex: "#2563EB")],
                from: pt(3, 3), to: pt(21, 21)))
        case .codeBuddy:
            drawTemplate(Self.codeBuddy, with: shading(
                [Color(hex: "#6EE7B7"), Color(hex: "#10B981")],
                from: pt(3, 4), to: pt(21, 20)))
        case .hermes:
            drawTemplate(Self.hermes, with: shading(
                [Color(hex: "#FBBF24"), Color(hex: "#D97706")],
                from: pt(3, 3), to: pt(21, 21)))
        }
    }

    private func shading(_ colors: [Color], from: CGPoint, to: CGPoint) -> GraphicsContext.Shading {
        if let monochromeColor {
            return .color(monochromeColor)
        }
        return .linearGradient(Gradient(colors: colors), startPoint: from, endPoint: to)
    }

    /// Monochrome SVG template backing each brand mark, when one exists.
    /// Kept crisp for compact contexts (menu bar ring masks and console cards)
    /// and verified by the brand icon tests.
    public static func svgTemplate(for kind: AgentKind) -> NSImage? {
        switch kind {
        case .claudeCode: return clawd
        case .codex: return codex
        case .antigravity: return antigravity
        case .deepseekHarness: return deepSeek
        case .opencode: return openCodeTerminal
        case .vscode, .rex, .magpie, .other: return nil
        case .geminiCLI: return geminiCLI
        case .cursor: return cursor
        case .windsurf: return windsurf
        case .zed: return zed
        case .copilot: return copilot
        case .cline: return cline
        case .kimiCode: return kimiCode
        case .qwenCode: return qwenCode
        case .minimaxCode: return minimaxCode
        case .devin: return devin
        case .droid: return droid
        case .goose: return goose
        case .pi: return pi
        case .crush: return crush
        case .openClaw: return openClaw
        case .grok: return grok
        case .mistralVibe: return mistralVibe
        case .jetbrains: return jetbrains
        case .qoder: return qoder
        case .codeBuddy: return codeBuddy
        case .hermes: return hermes
        }
    }

    static let clawd = template("""
        M3 4H21V11H24V14H21V17H20V21H18V17H16V21H14V17H10V21H8V17H6V21H4V17H3V14H0V11H3Z
        M6 8V12H8V8Z M16 8V12H18V8Z
        """)

    static let antigravity = template("""
        M12 2.5C6.4 2.5 7.8 14.1 0 21.5C6.6 20.7 8 12 12 12
        C16 12 17.4 20.7 24 21.5C16.2 14.1 17.6 2.5 12 2.5Z
        """)

    static let deepSeek = template("""
        M23.748 4.482c-.254-.124-.364.113-.512.234-.051.039-.094.09-.137.136-.372.397-.806.657-1.373.626-.829-.046-1.537.214-2.163.848-.133-.782-.575-1.248-1.247-1.548-.352-.156-.708-.311-.955-.65-.172-.241-.219-.51-.305-.774-.055-.16-.11-.323-.293-.35-.2-.031-.278.136-.356.276-.313.572-.434 1.202-.422 1.84.027 1.436.633 2.58 1.838 3.393.137.093.172.187.129.323-.082.28-.18.552-.266.833-.055.179-.137.217-.329.14a5.526 5.526 0 01-1.736-1.18c-.857-.828-1.631-1.742-2.597-2.458a11.365 11.365 0 00-.689-.471c-.985-.957.13-1.743.388-1.836.27-.098.093-.432-.779-.428-.872.004-1.67.295-2.687.684a3.055 3.055 0 01-.465.137 9.597 9.597 0 00-2.883-.102c-1.885.21-3.39 1.102-4.497 2.623C.082 8.606-.231 10.684.152 12.85c.403 2.284 1.569 4.175 3.36 5.653 1.858 1.533 3.997 2.284 6.438 2.14 1.482-.085 3.133-.284 4.994-1.86.47.234.962.327 1.78.397.63.059 1.236-.03 1.705-.128.735-.156.684-.837.419-.961-2.155-1.004-1.682-.595-2.113-.926 1.096-1.296 2.746-2.642 3.392-7.003.05-.347.007-.565 0-.845-.004-.17.035-.237.23-.256a4.173 4.173 0 001.545-.475c1.396-.763 1.96-2.015 2.093-3.517.02-.23-.004-.467-.247-.588zM11.581 18c-2.089-1.642-3.102-2.183-3.52-2.16-.392.024-.321.471-.235.763.09.288.207.486.371.739.114.167.192.416-.113.603-.673.416-1.842-.14-1.897-.167-1.361-.802-2.5-1.86-3.301-3.307-.774-1.393-1.224-2.887-1.298-4.482-.02-.386.093-.522.477-.592a4.696 4.696 0 011.529-.039c2.132.312 3.946 1.265 5.468 2.774.868.86 1.525 1.887 2.202 2.891.72 1.066 1.494 2.082 2.48 2.914.348.292.625.514.891.677-.802.09-2.14.11-3.054-.614zm1-6.44a.306.306 0 01.415-.287.302.302 0 01.2.288.306.306 0 01-.31.307.303.303 0 01-.304-.308zm3.11 1.596c-.2.081-.399.151-.59.16a1.245 1.245 0 01-.798-.254c-.274-.23-.47-.358-.552-.758a1.73 1.73 0 01.016-.588c.07-.327-.008-.537-.239-.727-.187-.156-.426-.199-.688-.199a.559.559 0 01-.254-.078c-.11-.054-.2-.19-.114-.358.028-.054.16-.186.192-.21.356-.202.767-.136 1.146.016.352.144.618.408 1.001.782.391.451.462.576.685.914.176.265.336.537.445.848.067.195-.019.354-.25.452z
        """)

    static let codex = template("""
        M 9.064 3.344 a 4.578 4.578 0 0 1 2.285 -.312 c 1 .115 1.891 .54 2.673 1.275 c .01 .01 .024 .017 .037 .021 a .09 .09 0 0 0 .043 0 a 4.55 4.55 0 0 1 3.046 .275 l .047 .022 l .116 .057 a 4.581 4.581 0 0 1 2.188 2.399 c .209 .51 .313 1.041 .315 1.595 a 4.24 4.24 0 0 1 -.134 1.223 a .123 .123 0 0 0 .03 .115 c .594 .607 .988 1.33 1.183 2.17 c .289 1.425 -.007 2.71 -.887 3.854 l -.136 .166 a 4.548 4.548 0 0 1 -2.201 1.388 a .123 .123 0 0 0 -.081 .076 c -.191 .551 -.383 1.023 -.74 1.494 c -.9 1.187 -2.222 1.846 -3.711 1.838 c -1.187 -.006 -2.239 -.44 -3.157 -1.302 a .107 .107 0 0 0 -.105 -.024 c -.388 .125 -.78 .143 -1.204 .138 a 4.441 4.441 0 0 1 -1.945 -.466 a 4.544 4.544 0 0 1 -1.61 -1.335 c -.152 -.202 -.303 -.392 -.414 -.617 a 5.81 5.81 0 0 1 -.37 -.961 a 4.582 4.582 0 0 1 -.014 -2.298 a .124 .124 0 0 0 .006 -.056 a .085 .085 0 0 0 -.027 -.048 a 4.467 4.467 0 0 1 -1.034 -1.651 a 3.896 3.896 0 0 1 -.251 -1.192 a 5.189 5.189 0 0 1 .141 -1.6 c .337 -1.112 .982 -1.985 1.933 -2.618 c .212 -.141 .413 -.251 .601 -.33 c .215 -.089 .43 -.164 .646 -.227 a .098 .098 0 0 0 .065 -.066 a 4.51 4.51 0 0 1 .829 -1.615 a 4.535 4.535 0 0 1 1.837 -1.388 z
        M 7.9 9.5 L 10.1 12.0 L 7.9 14.5
        M 12.1 14.5 L 15.7 14.5
        """, viewBox: "2 2 20 20", strokeWidth: 1.85)

    // MARK: Magpie catalog — brand templates (24x24, monochrome masks)

    /// OpenCode — rounded terminal frame with a `>_` prompt stroke.
    static let openCodeTerminal = template("""
        M4.2 3.4H19.8A2.7 2.7 0 0 1 22.5 6.1V17.9A2.7 2.7 0 0 1 19.8 20.6H4.2A2.7 2.7 0 0 1 1.5 17.9V6.1A2.7 2.7 0 0 1 4.2 3.4Z
        M7.3 8.7L10.6 12L7.3 15.3
        M13.2 15.3H17
        """, strokeWidth: 1.85)

    /// Gemini CLI — four point Gemini spark.
    static let geminiCLI = template("""
        M12 1.4C12.6 6.6 17.4 11.4 22.6 12C17.4 12.6 12.6 17.4 12 22.6C11.4 17.4 6.6 12.6 1.4 12C6.6 11.4 11.4 6.6 12 1.4Z
        """)

    /// Cursor — pointer arrow with a notched tail.
    static let cursor = template("""
        M4.6 2.2L20.4 11.8C21.1 12.2 20.9 13.2 20.2 13.4L13.2 14.1L9.9 20.7C9.6 21.4 8.6 21.3 8.4 20.6L3.5 3.4C3.3 2.7 3.9 2 4.6 2.2Z
        """)

    /// Windsurf — twin cresting waves.
    static let windsurf = template("""
        M2 9.2C4.6 5.6 7.6 5.6 10.1 9.2C12.6 12.8 15.6 12.8 18.1 9.2C19.6 7 21.1 6.5 22.6 7.6
        M2 16.2C4.6 12.6 7.6 12.6 10.1 16.2C12.6 19.8 15.6 19.8 18.1 16.2C19.6 14 21.1 13.5 22.6 14.6
        """, strokeWidth: 2.1)

    /// Zed — ringed `Z` mark.
    static let zed = template("""
        M12 2.4A9.6 9.6 0 0 1 12 21.6A9.6 9.6 0 0 1 12 2.4Z
        M7.8 8.2H16.2L7.8 15.8H16.2
        """, strokeWidth: 1.9)

    /// GitHub Copilot — goggle visor with twin lenses.
    static let copilot = template("""
        M4.2 7.4H9.4C10.9 7.4 12 8.5 12 10C12 8.5 13.1 7.4 14.6 7.4H19.8C21.3 7.4 22.5 8.6 22.5 10.1V13.6C22.5 16.4 20.2 18.7 17.4 18.7H16.1C14.4 18.7 13 17.5 12.6 15.9H11.4C11 17.5 9.6 18.7 7.9 18.7H6.6C3.8 18.7 1.5 16.4 1.5 13.6V10.1C1.5 8.6 2.7 7.4 4.2 7.4Z
        M5.2 10.4H9.2V14.6H5.2Z M14.8 10.4H18.8V14.6H14.8Z
        """)

    /// Cline — friendly robot head.
    static let cline = template("""
        M6.4 7.2H17.6C19.4 7.2 20.8 8.6 20.8 10.4V16.6C20.8 18.4 19.4 19.8 17.6 19.8H6.4C4.6 19.8 3.2 18.4 3.2 16.6V10.4C3.2 8.6 4.6 7.2 6.4 7.2Z
        M11.2 3.2H12.8V7.2H11.2Z
        M8.1 11.6H10.5V14.2H8.1Z M13.5 11.6H15.9V14.2H13.5Z
        """)

    /// Kimi Code — crescent moon with a spark.
    static let kimiCode = template("""
        M12.99 2.05A10 10 0 1 0 20.56 17.18A8.5 8.5 0 1 1 12.99 2.05Z
        M20.2 2.6L20.8 4.2L22.4 4.8L20.8 5.4L20.2 7L19.6 5.4L18 4.8L19.6 4.2Z
        """)

    /// Qwen Code — hexagon with a `Q` tail.
    static let qwenCode = template("""
        M12 2.5L20.2 7.25V16.75L12 21.5L3.8 16.75V7.25Z
        M15.8 15.8L20.8 20.8
        """, strokeWidth: 1.9)

    /// MiniMax Code — equalizer bars.
    static let minimaxCode = template("""
        M2.6 10.4H5.2V13.6H2.6Z M7.2 7.2H9.8V16.8H7.2Z M11.8 4.2H14.4V19.8H11.8Z M16.4 8.4H19V15.6H16.4Z M20.6 10.4H22.6V13.6H20.6Z
        """)

    /// Devin — bold `D` monogram.
    static let devin = template("""
        M4.5 3H11.8C16.8 3 20.5 6.75 20.5 12C20.5 17.25 16.8 21 11.8 21H4.5V3Z
        M8.4 7.2V16.8H11.8C14.75 16.8 16.7 14.8 16.7 12C16.7 9.2 14.75 7.2 11.8 7.2H8.4Z
        """)

    /// Droid (Factory) — faceted hex crate.
    static let droid = template("""
        M12 2L21.4 7.4V16.6L12 22L2.6 16.6V7.4Z
        M12 7.1L16.6 9.7V14.3L12 16.9L7.4 14.3V9.7Z
        """)

    /// Goose — long-necked bird silhouette.
    static let goose = template("""
        M4.2 16.4C6.2 12.8 9.4 11.2 12.4 11.7C13.7 9.3 15.3 6.8 17.3 5C18.5 3.9 20.2 4.1 20.8 5.4C21.4 6.6 20.5 7.8 19.3 8L18.3 8.2C17.5 9.8 16.7 11.4 15.7 12.6C17.4 13.6 18.7 15.2 19.5 17.2C17.5 18.8 15 19.7 12.2 19.7C9.2 19.7 6.3 18.7 4.3 16.7Z
        """)

    /// Pi — mathematical `π` glyph.
    static let pi = template("""
        M4 8.4H20
        M9.6 8.4V17.6
        M15.1 8.4V15.6C15.1 16.8 15.9 17.5 17.2 17.5
        """, strokeWidth: 2.1)

    /// Crush — heart mark.
    static let crush = template("""
        M12 21.2C12 21.2 2.8 15.4 2.8 9.2C2.8 6.1 5.2 3.8 8.2 3.8C10 3.8 11.4 4.8 12 6C12.6 4.8 14 3.8 15.8 3.8C18.8 3.8 21.2 6.1 21.2 9.2C21.2 15.4 12 21.2 12 21.2Z
        """)

    /// OpenClaw — clawed paw print.
    static let openClaw = template("""
        M12 13C15.4 13 18 15.6 18 18.2C18 20 16.5 21.2 14.6 21.2H9.4C7.5 21.2 6 20 6 18.2C6 15.6 8.6 13 12 13Z
        M5.6 7A2.4 2.4 0 0 1 5.6 11.8A2.4 2.4 0 0 1 5.6 7Z
        M9.6 2.4A2.5 2.5 0 0 1 9.6 7.4A2.5 2.5 0 0 1 9.6 2.4Z
        M14.4 2.4A2.5 2.5 0 0 1 14.4 7.4A2.5 2.5 0 0 1 14.4 2.4Z
        M18.4 7A2.4 2.4 0 0 1 18.4 11.8A2.4 2.4 0 0 1 18.4 7Z
        """)

    /// Grok — ringed slash mark.
    static let grok = template("""
        M12 2.4A9.6 9.6 0 0 1 12 21.6A9.6 9.6 0 0 1 12 2.4Z
        M7.4 16.6L16.6 7.4
        """, strokeWidth: 1.9)

    /// Mistral Vibe — flame mark.
    static let mistralVibe = template("""
        M12 1.8C12 1.8 18.6 7.4 18.6 13.2C18.6 17 15.6 20.4 12 20.4C8.4 20.4 5.4 17 5.4 13.2C5.4 10.9 6.7 8.8 8.2 7C8.4 8.8 9 9.8 10 10.4C10 6.8 11 3.6 12 1.8Z
        """)

    /// JetBrains Air — JetBrains square with underscore cutout.
    static let jetbrains = template("""
        M3 3H21V21H3Z
        M6 16.4H12.4V18H6Z
        """)

    /// Qoder — `Q` ring with tail.
    static let qoder = template("""
        M12 2.6A9.4 9.4 0 0 1 12 21.4A9.4 9.4 0 0 1 12 2.6Z
        M15.4 15.4L21 21
        """, strokeWidth: 1.9)

    /// CodeBuddy — chat bubble with prompt chevron.
    static let codeBuddy = template("""
        M4.6 4.4H19.4A2.2 2.2 0 0 1 21.6 6.6V14.4A2.2 2.2 0 0 1 19.4 16.6H11L7 20V16.6H4.6A2.2 2.2 0 0 1 2.4 14.4V6.6A2.2 2.2 0 0 1 4.6 4.4Z
        M7 8.4L9.6 10.6L7 12.8
        M12.4 12.8H16.6
        """, strokeWidth: 1.7)

    /// Hermes Agent — messenger paper plane.
    static let hermes = template("""
        M2.4 11.1L21.6 2.8L14.6 21.2L11 13.6Z
        """)

    private static func template(_ path: String, viewBox: String = "0 0 24 24", strokeWidth: CGFloat? = nil) -> NSImage? {
        let style = strokeWidth.map {
            #"fill="none" stroke="black" stroke-width="\#($0)" stroke-linecap="round" stroke-linejoin="round""#
        } ?? #"fill-rule="evenodd""#
        let svg = """
        <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="\(viewBox)">
            <path \(style) d="\(path)"/>
        </svg>
        """
        let image = NSImage(data: Data(svg.utf8))
        image?.isTemplate = true
        return image
    }

    // MARK: OpenCode — terminal >_ mark in rounded frame

    private func drawOpenCode(
        in context: inout GraphicsContext,
        pt: (CGFloat, CGFloat) -> CGPoint,
        unit: CGFloat
    ) {
        let colors = [Color(hex: "#7DD3FC"), Color(hex: "#38BDF8"), Color(hex: "#0EA5E9")]
        let shade = shading(colors, from: pt(10, 10), to: pt(90, 90))

        let frame = Path(roundedRect: CGRect(x: pt(12, 16).x, y: pt(12, 16).y, width: 76 * unit, height: 68 * unit), cornerRadius: 16 * unit)
        context.stroke(
            frame,
            with: shade,
            style: StrokeStyle(lineWidth: 7.0 * unit, lineCap: .round, lineJoin: .round)
        )

        var chevron = Path()
        chevron.move(to: pt(30, 38))
        chevron.addLine(to: pt(45, 50))
        chevron.addLine(to: pt(30, 62))
        context.stroke(
            chevron,
            with: shade,
            style: StrokeStyle(lineWidth: 8.0 * unit, lineCap: .round, lineJoin: .round)
        )

        var underscore = Path()
        underscore.move(to: pt(54, 64))
        underscore.addLine(to: pt(72, 64))
        context.stroke(
            underscore,
            with: shade,
            style: StrokeStyle(lineWidth: 8.0 * unit, lineCap: .round)
        )
    }

    // MARK: VS Code — folded ribbon mark

    private func drawVSCode(
        in context: inout GraphicsContext,
        pt: (CGFloat, CGFloat) -> CGPoint,
        unit: CGFloat
    ) {
        let colors = [Color(hex: "#1BA1E2"), Color(hex: "#007ACC"), Color(hex: "#0062A8")]

        var ribbon = Path()
        ribbon.move(to: pt(78, 12))
        ribbon.addLine(to: pt(94, 25))
        ribbon.addLine(to: pt(94, 75))
        ribbon.addLine(to: pt(78, 88))
        ribbon.addLine(to: pt(42, 60))
        ribbon.addLine(to: pt(26, 76))
        ribbon.addLine(to: pt(11, 62))
        ribbon.addLine(to: pt(11, 38))
        ribbon.addLine(to: pt(26, 24))
        ribbon.addLine(to: pt(42, 40))
        ribbon.closeSubpath()

        context.fill(ribbon, with: shading(colors, from: pt(12, 12), to: pt(92, 88)))
    }

    // MARK: Rex — amber crown / split-pane orchestrator

    private func drawRex(
        in context: inout GraphicsContext,
        pt: (CGFloat, CGFloat) -> CGPoint,
        unit: CGFloat
    ) {
        let colors = [Color(hex: "#FDE047"), Color(hex: "#FBBF24"), Color(hex: "#F59E0B")]

        var crown = Path()
        crown.move(to: pt(16, 72))
        crown.addLine(to: pt(12, 28))
        crown.addLine(to: pt(32, 49))
        crown.addLine(to: pt(50, 20))
        crown.addLine(to: pt(68, 49))
        crown.addLine(to: pt(88, 28))
        crown.addLine(to: pt(84, 72))
        crown.closeSubpath()

        context.fill(crown, with: shading(colors, from: pt(50, 20), to: pt(50, 74)))

        // Base bar
        let base = Path(
            roundedRect: CGRect(x: pt(18, 74).x, y: pt(18, 74).y, width: 64 * unit, height: 9 * unit),
            cornerRadius: 4.5 * unit
        )
        context.fill(base, with: shading(colors, from: pt(18, 74), to: pt(82, 83)))

        // Split-pane divider
        let divider = Path(
            roundedRect: CGRect(x: pt(48, 34).x, y: pt(48, 34).y, width: 4 * unit, height: 30 * unit),
            cornerRadius: 2 * unit
        )
        context.fill(
            divider,
            with: .color(monochromeColor == nil ? Color.black.opacity(0.28) : Color.clear)
        )
    }

    // MARK: Magpie — emerald origami bird

    private func drawMagpie(
        in context: inout GraphicsContext,
        pt: (CGFloat, CGFloat) -> CGPoint,
        unit: CGFloat
    ) {
        let colors = [Color(hex: "#34D399"), Color(hex: "#10B981"), Color(hex: "#059669")]

        var bird = Path()
        bird.move(to: pt(10, 66))
        bird.addLine(to: pt(34, 38))
        bird.addLine(to: pt(52, 52))
        bird.addLine(to: pt(90, 24))
        bird.addLine(to: pt(66, 72))
        bird.addLine(to: pt(46, 62))
        bird.closeSubpath()

        context.fill(bird, with: shading(colors, from: pt(30, 22), to: pt(70, 76)))

        // Origami fold highlight
        var fold = Path()
        fold.move(to: pt(34, 38))
        fold.addLine(to: pt(52, 52))
        fold.addLine(to: pt(66, 72))
        context.stroke(
            fold,
            with: .color(Color.white.opacity(monochromeColor == nil ? 0.35 : 0.0)),
            style: StrokeStyle(lineWidth: 2.4 * unit, lineCap: .round, lineJoin: .round)
        )
    }

    // MARK: Other — geometric 4-point AI spark

    private func drawOther(
        in context: inout GraphicsContext,
        pt: (CGFloat, CGFloat) -> CGPoint,
        unit: CGFloat
    ) {
        let colors = [Color(hex: "#E2E8F0"), Color(hex: "#B6C2D4"), Color(hex: "#94A3B8")]

        var spark = Path()
        spark.move(to: pt(50, 8))
        spark.addQuadCurve(to: pt(92, 50), control: pt(56, 44))
        spark.addQuadCurve(to: pt(50, 92), control: pt(56, 56))
        spark.addQuadCurve(to: pt(8, 50), control: pt(44, 56))
        spark.addQuadCurve(to: pt(50, 8), control: pt(44, 44))
        spark.closeSubpath()

        context.fill(spark, with: shading(colors, from: pt(20, 12), to: pt(80, 88)))
    }
}

// MARK: - LiquidGlassCapsule

@MainActor
public struct LiquidGlassCapsule<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    public var cornerRadius: CGFloat?
    public var height: CGFloat?
    public var highlighted: Bool
    public var interactive: Bool
    public var tint: Color?
    public var contentPadding: EdgeInsets
    private let content: Content

    public init(
        cornerRadius: CGFloat? = nil,
        height: CGFloat? = nil,
        highlighted: Bool = false,
        interactive: Bool = false,
        tint: Color? = nil,
        contentPadding: EdgeInsets = EdgeInsets(top: 0, leading: 14, bottom: 0, trailing: 14),
        @ViewBuilder content: () -> Content
    ) {
        self.cornerRadius = cornerRadius
        self.height = height
        self.highlighted = highlighted
        self.interactive = interactive
        self.tint = tint
        self.contentPadding = contentPadding
        self.content = content()
    }

    public var body: some View {
        if let cornerRadius {
            surface(in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            surface(in: Capsule())
        }
    }

    @ViewBuilder
    private func surface<S: InsettableShape>(in shape: S) -> some View {
        let label = content
            .padding(contentPadding)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .contentShape(shape)

        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            let glass = tint.map { Glass.regular.tint($0.opacity(highlighted ? 0.14 : 0.10)) } ?? .regular
            label
                .glassEffect(interactive ? glass.interactive() : glass, in: shape)
                // Clip the outer ambient drop shadow `.glassEffect` renders outside
                // `shape`; the fill, refraction, and inner specular rim stay intact.
                .clipShape(shape)
        } else {
            fallbackSurface(label: label, in: shape)
        }
        #else
        fallbackSurface(label: label, in: shape)
        #endif
    }

    @ViewBuilder
    private func fallbackSurface<V: View, S: InsettableShape>(label: V, in shape: S) -> some View {
        let light = colorScheme == .light
        label
            .background {
                VisualEffectBackground(material: light ? .popover : .hudWindow)
                    .overlay(Color.white.opacity(light ? 0.14 : 0.06))
                    .overlay((tint ?? (highlighted ? Color.white : .clear))
                        .opacity(highlighted ? 0.14 : 0.10))
            }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: light
                            ? [.white.opacity(0.88), .black.opacity(0.10)]
                            : [.white.opacity(0.36), .white.opacity(0.08)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.6
                )
            }
    }
}

// MARK: - Menu bar and console rings

/// Angles increase clockwise in SwiftUI's downward-positive coordinate space.
struct RingSegment: Shape {
    let middle: Double
    let sweep: Double

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        path.addArc(center: center, radius: min(rect.width, rect.height) / 2,
                    startAngle: .degrees(middle - sweep / 2),
                    endAngle: .degrees(middle + sweep / 2), clockwise: false)
        return path
    }
}

public enum MenuBarRingCarousel {
    public struct Frame: Equatable, Sendable {
        public let primaryIndex: Int
        public let secondaryIndex: Int?
        public let crossfadeProgress: Double
        public let isAlertLocked: Bool

        func lineWidth(at index: Int, count: Int) -> CGFloat {
            count == 1 ? 2.2 : 1.85 + (isAlertLocked ? 0.80 : 0.70) * focusWeight(at: index)
        }

        func focusWeight(at index: Int) -> Double {
            if index == primaryIndex { return 1 - crossfadeProgress }
            return index == secondaryIndex ? crossfadeProgress : 0
        }
    }

    public static func resolve(
        agents: [AgentStatusItem],
        time: TimeInterval,
        cycleDuration: TimeInterval = 2.4,
        fadeDuration: TimeInterval = 0.28
    ) -> Frame? {
        guard !agents.isEmpty else { return nil }
        let urgent = agents.indices.filter {
            agents[$0].state == .waitingApproval || agents[$0].state == .error
        }
        let locked = !urgent.isEmpty
        let indices = locked ? urgent : Array(agents.indices)
        let cycles = time / cycleDuration
        guard indices.count > 1, cycleDuration > 0, cycles.isFinite else {
            return Frame(primaryIndex: indices[0], secondaryIndex: nil,
                         crossfadeProgress: 0, isAlertLocked: locked)
        }

        // Snap decimal boundaries such as 7.2 / 2.4 to whole cycles.
        let position = abs(cycles - cycles.rounded()) <= cycles.ulp ? cycles.rounded() : cycles
        let whole = floor(position)
        let slot = Int(whole.truncatingRemainder(dividingBy: Double(indices.count)))
        let current = (slot + indices.count) % indices.count
        let remaining = (1 - (position - whole)) * cycleDuration
        let fade = min(fadeDuration, cycleDuration)
        guard fade > 0, fade - remaining > max(time.ulp, cycleDuration.ulp) * 2 else {
            return Frame(primaryIndex: indices[current], secondaryIndex: nil,
                         crossfadeProgress: 0, isAlertLocked: locked)
        }
        let t = 1 - remaining / fade
        return Frame(primaryIndex: indices[current], secondaryIndex: indices[(current + 1) % indices.count],
                     crossfadeProgress: t * t * (3 - 2 * t), isAlertLocked: locked)
    }
}

/// Core Graphics renderer for the status item's native image. An `NSImage`
/// image handler is composited by AppKit at its natural size on every display,
/// so it is not subject to the 22-point status-button snapshot bounds.
@MainActor
public enum MenuBarRingRenderer {
    static let frameInterval = 1.0 / 24
    public static let imageSize = NSSize(width: 34, height: 28)

    public static func image(
        agents: [AgentStatusItem],
        lowQuotaWarning: Bool,
        time: TimeInterval = Date.timeIntervalSinceReferenceDate
    ) -> NSImage {
        let agents = Array(agents.prefix(3))
        let frame = MenuBarRingCarousel.resolve(agents: agents, time: time)
        let icons = frame.map { frame in
            [frame.primaryIndex, frame.secondaryIndex].compactMap { index -> (CGImage, Double)? in
                guard let index, let mask = iconMask(for: agents[index].kind) else { return nil }
                return (mask, frame.focusWeight(at: index))
            }
        } ?? []
        return NSImage(size: imageSize, flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.saveGState()
            defer { context.restoreGState() }
            let diameter: CGFloat = 25
            let center = CGPoint(x: rect.midX, y: rect.midY - 0.5)
            let radius = diameter / 2

            func drawArc(_ segment: RingSegment, color: NSColor, lineWidth: CGFloat) {
                context.setStrokeColor(color.cgColor)
                context.setLineWidth(lineWidth)
                context.setLineCap(.round)
                let points = arcPoints(center: center, radius: radius,
                                       middle: segment.middle, sweep: segment.sweep)
                guard let first = points.first else { return }
                context.beginPath()
                context.move(to: first)
                for point in points.dropFirst() { context.addLine(to: point) }
                context.strokePath()
            }

            guard let frame else {
                let idle = lowQuotaWarning ? NSColor(calibratedRed: 1, green: 0.8, blue: 0, alpha: 1)
                                           : NSColor.labelColor
                let alpha = lowQuotaWarning ? 0.75 + 0.25 * sin(time * 3) : 0.32
                drawArc(MenuBarRingView.outerArc(index: 0, count: 0),
                        color: idle.withAlphaComponent(alpha), lineWidth: 2.1)
                drawSFSymbol("sparkles", in: CGRect(x: center.x - 6.75, y: center.y - 6.75,
                                                      width: 13.5, height: 13.5),
                              color: NSColor.labelColor.withAlphaComponent(0.65), context: context)
                return true
            }

            for (index, agent) in agents.enumerated() {
                let segment = MenuBarRingView.outerArc(index: index, count: agents.count)
                let focus = frame.focusWeight(at: index)
                let stroke = frame.lineWidth(at: index, count: agents.count)
                let opacity = 0.72 + 0.28 * focus
                switch agent.state {
                case .waitingApproval, .error:
                    let alpha = 0.20 + 0.80 * (0.5 + 0.5 * sin(time * 2 * .pi * 2.4))
                    drawArc(segment, color: NSColor(srgbRed: 1, green: 59/255, blue: 48/255, alpha: alpha), lineWidth: stroke)
                case .completed:
                    drawArc(segment, color: agent.state.uiNSColor.withAlphaComponent(completionOpacity(time)), lineWidth: stroke)
                case .running, .toolCalling:
                    let alpha = 0.78 + 0.22 * sin(time * 2 * .pi * 0.8)
                    drawArc(segment, color: NSColor(calibratedRed: 0.231, green: 0.51, blue: 0.965, alpha: alpha * opacity), lineWidth: stroke)
                case .delegating:
                    let colors = [
                        NSColor(calibratedRed: 0.22, green: 0.741, blue: 0.973, alpha: 1),
                        NSColor(calibratedRed: 0.376, green: 0.647, blue: 0.98, alpha: 1),
                        NSColor(calibratedRed: 0.655, green: 0.482, blue: 0.98, alpha: 1),
                        NSColor(calibratedRed: 0.957, green: 0.286, blue: 0.706, alpha: 1),
                        NSColor(calibratedRed: 0.984, green: 0.749, blue: 0.141, alpha: 1),
                        NSColor(calibratedRed: 0.22, green: 0.741, blue: 0.973, alpha: 1)
                    ]
                    let segments = 30
                    let angle = (time * 55).truncatingRemainder(dividingBy: 360) / 360
                    for part in 0..<segments {
                        let fraction = (Double(part) + 0.5) / Double(segments)
                        let colorPosition = (fraction + angle + 1).truncatingRemainder(dividingBy: 1) * 5
                        let lower = Int(floor(colorPosition))
                        let blend = CGFloat(colorPosition - floor(colorPosition))
                        let color = blendColors(colors[lower], colors[min(lower + 1, colors.count - 1)], blend)
                        let mini = RingSegment(middle: segment.middle - segment.sweep / 2 + segment.sweep * (fraction),
                                               sweep: segment.sweep / Double(segments) + 0.35)
                        drawArc(mini, color: color.withAlphaComponent(opacity), lineWidth: stroke)
                    }
                case .idle, .offline:
                    drawArc(segment, color: NSColor.labelColor.withAlphaComponent(0.32), lineWidth: agents.count == 1 ? 2.1 : stroke)
                }
            }

            for (mask, weight) in icons {
                let side = 14.5 * (0.92 + 0.08 * weight)
                let bounds = CGRect(x: -side / 2, y: -side / 2, width: side, height: side)
                context.saveGState()
                context.translateBy(x: center.x, y: center.y)
                context.scaleBy(x: 1, y: -1)
                context.clip(to: bounds, mask: mask)
                context.setAlpha(weight)
                context.setFillColor(NSColor.labelColor.cgColor)
                context.fill(bounds)
                context.restoreGState()
            }
            return true
        }
    }

    // Cache the alpha artwork independently of the current menu bar appearance.
    private static var masks: [AgentKind: CGImage] = [:]

    private static func iconMask(for kind: AgentKind) -> CGImage? {
        if let mask = masks[kind] { return mask }
        let renderer = ImageRenderer(content: AgentBrandIcon(kind: kind, size: 14.5, monochromeColor: .white))
        renderer.scale = 4
        let mask = renderer.cgImage
        masks[kind] = mask
        return mask
    }

    nonisolated private static func arcPoints(center: CGPoint, radius: CGFloat, middle: Double, sweep: Double) -> [CGPoint] {
        let count = max(8, Int(abs(sweep) / 8))
        return (0...count).map { index in
            let angle = (middle - sweep / 2 + sweep * Double(index) / Double(count)) * .pi / 180
            return CGPoint(x: center.x + radius * CGFloat(cos(angle)), y: center.y + radius * CGFloat(sin(angle)))
        }
    }

    nonisolated private static func blendColors(_ a: NSColor, _ b: NSColor, _ amount: CGFloat) -> NSColor {
        let a = a.usingColorSpace(.sRGB) ?? a
        let b = b.usingColorSpace(.sRGB) ?? b
        return NSColor(calibratedRed: a.redComponent + (b.redComponent - a.redComponent) * amount,
                       green: a.greenComponent + (b.greenComponent - a.greenComponent) * amount,
                       blue: a.blueComponent + (b.blueComponent - a.blueComponent) * amount,
                       alpha: 1)
    }

    nonisolated private static func drawSFSymbol(_ name: String, in rect: CGRect, color: NSColor, context: CGContext) {
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(paletteColors: [color.withAlphaComponent(1)])) else { return }
        context.saveGState()
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: color.alphaComponent,
                   respectFlipped: true, hints: nil)
        context.restoreGState()
    }
}

private func completionOpacity(_ time: TimeInterval) -> Double {
    0.22 + 0.78 * (0.5 + 0.5 * sin(time * 2 * .pi * 2.0))
}

struct AgentLightArc: View {
    let state: AgentRunState
    let time: TimeInterval
    let segment: RingSegment

    var lineWidth: CGFloat = 1.9

    private var stroke: StrokeStyle { StrokeStyle(lineWidth: lineWidth, lineCap: .round) }

    @ViewBuilder var body: some View {
        switch state {
        case .waitingApproval, .error:
            let red = Color(hex: "#FF3B30")
            segment.stroke(red, style: stroke)
                .opacity(0.20 + 0.80 * (0.5 + 0.5 * sin(time * 2 * .pi * 2.4)))
        case .completed:
            segment.stroke(state.uiColor, style: stroke).opacity(completionOpacity(time))
        case .delegating:
            let colors = ["#38BDF8", "#60A5FA", "#A78BFA", "#F472B6", "#FBBF24", "#38BDF8"]
                .map { Color(hex: $0) }
            let spin = (time * 55).truncatingRemainder(dividingBy: 360)
            segment.stroke(AngularGradient(colors: colors, center: .center,
                                           angle: .degrees(spin)), style: stroke)
        case .running, .toolCalling:
            segment.stroke(Color(hex: "#3B82F6"), style: stroke)
                .opacity(0.78 + 0.22 * sin(time * 2 * .pi * 0.8))
        case .idle, .offline:
            segment.stroke(Color.primary.opacity(0.32), lineWidth: 1.85)
        }
    }
}

@MainActor
public struct MenuBarRingView: View {
    @ObservedObject var appState: AppState

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        let agents = appState.displayedRingAgents
        let warning = appState.snapshot.lowQuotaWarning
        TimelineView(.animation(minimumInterval: MenuBarRingRenderer.frameInterval,
                                paused: agents.isEmpty && !warning)) { tick in
            Image(nsImage: MenuBarRingRenderer.image(agents: agents, lowQuotaWarning: warning,
                                                     time: tick.date.timeIntervalSinceReferenceDate))
                .fixedSize()
        }
    }

    nonisolated static func outerArc(index: Int, count: Int) -> RingSegment {
        let totalSweep = 264.0
        guard count > 1 else { return RingSegment(middle: -90, sweep: totalSweep) }
        let gap = count == 2 ? 16.0 : 14.0
        let sweep = (totalSweep - Double(count - 1) * gap) / Double(count)
        let middle = 270 - totalSweep / 2 + sweep / 2 + Double(index) * (sweep + gap)
        return RingSegment(middle: middle, sweep: sweep)
    }
}
