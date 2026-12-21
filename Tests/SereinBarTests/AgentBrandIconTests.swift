import AppKit
import SwiftUI
import XCTest
@testable import SereinBar

final class AgentBrandIconTests: XCTestCase {
    @MainActor
    func testMonochromeRendering() throws {
        try checkTint(.black, expected: 0)
        try checkTint(.white, expected: 1)
    }

    @MainActor
    private func checkTint(_ tint: Color, expected: CGFloat) throws {
        for kind in AgentKind.allCases {
            let icon = AgentBrandIcon(kind: kind, size: 13.5, monochromeColor: tint)
            let renderer = ImageRenderer(content: icon)
            renderer.scale = 2
            let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
            var visible = 0
            for row in 0..<bitmap.pixelsHigh {
                for column in 0..<bitmap.pixelsWide {
                    let pixel = try XCTUnwrap(bitmap.colorAt(x: column, y: row)?.usingColorSpace(.sRGB))
                    guard pixel.alphaComponent > 0.5 else { continue }
                    visible += 1
                    let components = [pixel.redComponent, pixel.greenComponent, pixel.blueComponent]
                    guard components.allSatisfy({ abs($0 - expected) < 0.02 }) else {
                        return XCTFail("Unexpected tint for \(kind) at \(column), \(row): \(pixel)")
                    }
                }
            }
            XCTAssertGreaterThan(visible, 0, kind.rawValue)
        }
    }

    @MainActor
    func testSVGTemplates() throws {
        for template in [AgentBrandIcon.codex, AgentBrandIcon.antigravity, AgentBrandIcon.clawd, AgentBrandIcon.deepSeek] {
            let image = try XCTUnwrap(template)
            XCTAssertTrue(image.isValid)
            XCTAssertTrue(image.isTemplate)
            XCTAssertEqual(image.size, NSSize(width: 24, height: 24))
        }

        for tint in [Color.black, nil] {
            let renderer = ImageRenderer(content: AgentBrandIcon(kind: .codex, size: 95, monochromeColor: tint))
            renderer.scale = 2
            let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
            func pixel(_ x: CGFloat, _ y: CGFloat) throws -> NSColor {
                let color = bitmap.colorAt(x: Int((x - 2) * 9.5), y: Int((y - 2) * 9.5))
                return try XCTUnwrap(color?.usingColorSpace(.sRGB))
            }
            XCTAssertEqual(try pixel(4, 4).alphaComponent, 0)
            XCTAssertEqual(try pixel(12, 8).alphaComponent, 0)
            XCTAssertGreaterThan(try pixel(10.1, 12).alphaComponent, 0.95)
            XCTAssertGreaterThan(try pixel(14, 14.5).alphaComponent, 0.95)
            let top = try pixel(11, 3)
            let bottom = try pixel(13, 21)
            XCTAssertGreaterThan(top.alphaComponent, 0.95)
            XCTAssertGreaterThan(bottom.alphaComponent, 0.95)
            if tint == nil {
                XCTAssertGreaterThan(top.redComponent, bottom.redComponent)
                XCTAssertGreaterThan(bottom.blueComponent, 0.95)
            }
        }
    }

    // MARK: - Magpie catalog icons

    /// Every newly added Magpie agent must ship a crisp monochrome SVG template.
    @MainActor
    func testSVGTemplatesForAllMagpieAgents() throws {
        let templatedKinds: [AgentKind] = [
            .opencode, .geminiCLI, .cursor, .windsurf, .zed, .copilot, .cline,
            .kimiCode, .qwenCode, .minimaxCode, .devin, .droid, .goose, .pi,
            .crush, .openClaw, .grok, .mistralVibe, .jetbrains, .qoder,
            .codeBuddy, .hermes
        ]
        for kind in templatedKinds {
            let image = try XCTUnwrap(
                AgentBrandIcon.svgTemplate(for: kind),
                "Missing SVG template for \(kind.rawValue)"
            )
            XCTAssertTrue(image.isValid, kind.rawValue)
            XCTAssertTrue(image.isTemplate, kind.rawValue)
            XCTAssertEqual(image.size, NSSize(width: 24, height: 24), kind.rawValue)
        }

        // Legacy hand-drawn marks remain Canvas-only.
        for kind in [AgentKind.vscode, .rex, .magpie, .other] {
            XCTAssertNil(AgentBrandIcon.svgTemplate(for: kind), kind.rawValue)
        }
    }

    @MainActor
    func testAllBrandIconsRenderNonEmptyColoredArtwork() throws {
        for kind in AgentKind.allCases {
            let icon = AgentBrandIcon(kind: kind, size: 32)
            let renderer = ImageRenderer(content: icon)
            renderer.scale = 2
            let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
            var visible = 0
            for row in 0..<bitmap.pixelsHigh {
                for column in 0..<bitmap.pixelsWide {
                    if (bitmap.colorAt(x: column, y: row)?.alphaComponent ?? 0) > 0.2 {
                        visible += 1
                    }
                }
            }
            XCTAssertGreaterThan(visible, 20, "Empty artwork for \(kind.rawValue)")
        }
    }

    // MARK: - AgentKind aliases

    func testFromRawAgentMapsMagpieCatalogAliases() {
        let expectations: [(String, AgentKind)] = [
            ("gemini", .geminiCLI), ("geminicli", .geminiCLI), ("geminiCLI", .geminiCLI),
            ("Gemini CLI", .geminiCLI),
            ("cursor", .cursor), ("cursorcli", .cursor), ("Cursor CLI", .cursor),
            ("windsurf", .windsurf),
            ("zed", .zed),
            ("copilot", .copilot), ("copilotcli", .copilot), ("githubcopilot", .copilot),
            ("GitHub Copilot", .copilot),
            ("cline", .cline),
            ("kimi", .kimiCode), ("kimicode", .kimiCode), ("Kimi Code", .kimiCode),
            ("qwen", .qwenCode), ("qwencode", .qwenCode), ("Qwen Code", .qwenCode),
            ("minimax", .minimaxCode), ("minimaxcode", .minimaxCode), ("MiniMax Code", .minimaxCode),
            ("devin", .devin),
            ("droid", .droid), ("factory", .droid),
            ("goose", .goose),
            ("pi", .pi),
            ("crush", .crush),
            ("openclaw", .openClaw), ("OpenClaw", .openClaw),
            ("grok", .grok), ("grokcli", .grok),
            ("mistral", .mistralVibe), ("mistralvibe", .mistralVibe), ("vibe", .mistralVibe),
            ("jetbrains", .jetbrains), ("jetbrainsair", .jetbrains), ("air", .jetbrains),
            ("qoder", .qoder), ("qodercn", .qoder),
            ("codebuddy", .codeBuddy), ("workbuddy", .codeBuddy),
            ("hermes", .hermes), ("hermesagent", .hermes), ("Hermes Agent", .hermes),
            ("vscodeinsiders", .opencode), ("openchamber", .opencode),
            // Existing aliases stay intact.
            ("claude", .claudeCode), ("cc", .claudeCode), ("codex", .codex),
            ("antigravity", .antigravity), ("agy", .antigravity), ("oc", .opencode),
            ("deepseek", .deepseekHarness), ("rex", .rex), ("magpie", .magpie),
            ("something-unknown", .other)
        ]
        for (raw, expected) in expectations {
            XCTAssertEqual(AgentKind.from(rawAgent: raw), expected, "Alias \(raw)")
        }
    }

    func testMagpieCatalogMetadata() {
        XCTAssertEqual(AgentKind.geminiCLI.defaultRingSectorHex, "#4285F4")
        XCTAssertEqual(AgentKind.geminiCLI.accentColorHex, "#4285F4")
        XCTAssertEqual(AgentKind.cursor.accentColorHex, "#38BDF8")
        XCTAssertEqual(AgentKind.cursor.bundleIdentifier, "com.todesktop.230313mzl4w4u92")
        XCTAssertEqual(AgentKind.cursor.appName, "Cursor")
        XCTAssertEqual(AgentKind.windsurf.bundleIdentifier, "com.exafunction.windsurf")
        XCTAssertEqual(AgentKind.windsurf.appName, "Windsurf")
        XCTAssertEqual(AgentKind.zed.bundleIdentifier, "dev.zed.Zed")
        XCTAssertEqual(AgentKind.zed.appName, "Zed")
        XCTAssertEqual(AgentKind.qoder.appName, "Qoder")
        XCTAssertEqual(AgentKind.copilot.displayName, "GitHub Copilot")
        XCTAssertEqual(AgentKind.jetbrains.displayName, "JetBrains Air")
        XCTAssertEqual(AgentKind.hermes.displayName, "Hermes Agent")

        // Every case has a non-empty symbol and a valid hex accent.
        for kind in AgentKind.allCases {
            XCTAssertFalse(kind.symbolName.isEmpty, kind.rawValue)
            XCTAssertFalse(kind.displayName.isEmpty, kind.rawValue)
            XCTAssertTrue(kind.accentColorHex.hasPrefix("#"), kind.rawValue)
            XCTAssertTrue(kind.defaultRingSectorHex.hasPrefix("#"), kind.rawValue)
        }
    }
}
