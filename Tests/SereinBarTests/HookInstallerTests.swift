import XCTest
@testable import SereinBar

final class HookInstallerTests: XCTestCase {

    private let fileManager = FileManager.default

    private var pluginSource: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Plugins/serein-bar")
    }

    private func makeTempHome() throws -> URL {
        let url = fileManager.temporaryDirectory
            .appendingPathComponent("SereinBarTests-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: url)
        }
        return url
    }

    private func write(_ string: String, to url: URL) throws {
        try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(string.utf8).write(to: url)
    }

    private func makeEmptyApplications() throws -> URL {
        let url = fileManager.temporaryDirectory
            .appendingPathComponent("SereinBarApps-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: url)
        }
        return url
    }

    /// Creates minimal local presence markers so every hook target is detected.
    private func markAllTargetsDetected(in home: URL) throws {
        for relativePath in [
            ".gemini/config",
            ".claude",
            ".codex",
            ".config/opencode",
            ".cursor",
            ".codeium/windsurf",
            ".copilot",
            "Documents/Cline",
            ".qwen",
            ".factory"
        ] {
            try fileManager.createDirectory(
                at: home.appendingPathComponent(relativePath, isDirectory: true),
                withIntermediateDirectories: true
            )
        }
        try write("{}", to: home.appendingPathComponent(".gemini/settings.json"))
    }

    private func readJSON(_ url: URL) throws -> [String: Any] {
        let data = try Data(contentsOf: url)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func permissions(of url: URL) throws -> Int {
        let attributes = try fileManager.attributesOfItem(atPath: url.path)
        let number = try XCTUnwrap(attributes[.posixPermissions] as? NSNumber)
        return number.intValue & 0o777
    }

    private func commands(in entry: Any) -> [String] {
        if let dictionary = entry as? [String: Any] {
            var result: [String] = []
            for (key, value) in dictionary {
                if key == "command", let command = value as? String {
                    result.append(command)
                }
                result.append(contentsOf: commands(in: value))
            }
            return result
        }
        if let array = entry as? [Any] {
            return array.flatMap { commands(in: $0) }
        }
        return []
    }

    private func entries(_ hooks: [String: Any], event: String) -> [[String: Any]] {
        (hooks[event] as? [Any])?.compactMap { $0 as? [String: Any] } ?? []
    }

    private func managedEntries(_ hooks: [String: Any], event: String) -> [[String: Any]] {
        entries(hooks, event: event).filter { entry in
            commands(in: entry).contains {
                $0.contains("serein-bar/report_status.py") || $0.contains("serein-ai-status/report_status.py")
            }
        }
    }

    // MARK: - Antigravity

    func testAntigravityInstallAndUninstall() throws {
        let home = try makeTempHome()
        let pluginDir = home.appendingPathComponent(".gemini/config/plugins/serein-bar")
        let sharedScript = home.appendingPathComponent(".config/serein-bar/report_status.py")

        XCTAssertFalse(HookInstaller.status(for: .antigravity, homeDirectory: home).installed)

        try HookInstaller.install(
            target: .antigravity,
            homeDirectory: home,
            pluginSourceDirectory: pluginSource
        )

        for relativePath in [
            "plugin.json",
            "hooks.json",
            "assets/logo.svg",
            "scripts/report_status.py"
        ] {
            XCTAssertTrue(
                fileManager.fileExists(atPath: pluginDir.appendingPathComponent(relativePath).path),
                "Missing \(relativePath)"
            )
        }
        XCTAssertTrue(fileManager.fileExists(atPath: sharedScript.path))
        XCTAssertEqual(try permissions(of: pluginDir.appendingPathComponent("scripts/report_status.py")), 0o755)
        XCTAssertEqual(try permissions(of: sharedScript), 0o755)

        let status = HookInstaller.status(for: .antigravity, homeDirectory: home)
        XCTAssertTrue(status.installed)
        XCTAssertEqual(status.target, .antigravity)
        XCTAssertTrue(status.configPath.hasSuffix(".gemini/config/plugins/serein-bar/plugin.json"))

        let defaultHooks = try String(
            contentsOf: pluginDir.appendingPathComponent("hooks.json"),
            encoding: .utf8
        )
        XCTAssertTrue(defaultHooks.contains("python3 ./scripts/report_status.py"))
        XCTAssertFalse(defaultHooks.contains("SEREIN_HOOK_PORT="))

        // Custom port injection.
        let customPort: UInt16 = 55555
        try HookInstaller.install(
            target: .antigravity,
            port: customPort,
            homeDirectory: home,
            pluginSourceDirectory: pluginSource
        )
        let customHooks = try String(
            contentsOf: pluginDir.appendingPathComponent("hooks.json"),
            encoding: .utf8
        )
        let injected = "SEREIN_HOOK_PORT=\(customPort) python3 ./scripts/report_status.py"
        XCTAssertEqual(customHooks.components(separatedBy: injected).count - 1, 4)
        XCTAssertFalse(customHooks.contains("\"python3 ./scripts/report_status.py\""))

        try HookInstaller.uninstall(target: .antigravity, homeDirectory: home)
        XCTAssertFalse(fileManager.fileExists(atPath: pluginDir.path))
        XCTAssertFalse(HookInstaller.status(for: .antigravity, homeDirectory: home).installed)
    }

    // MARK: - Claude Code

    func testClaudeInstallPreservesExistingHooksAndTopLevelKeysAndIsIdempotent() throws {
        let home = try makeTempHome()
        let settingsURL = home.appendingPathComponent(".claude/settings.json")
        let existing = """
        {
          "model": "opus",
          "env": { "FOO": "bar" },
          "permissions": { "allow": ["Bash"] },
          "hooks": {
            "SessionStart": [
              { "hooks": [ { "type": "command", "command": "python3 ~/.rex/rex_hook.py" } ] }
            ],
            "Notification": [
              { "hooks": [ { "type": "command", "command": "afplay /System/Library/Sounds/Glass.aiff" } ] }
            ]
          }
        }
        """
        try write(existing, to: settingsURL)

        try HookInstaller.install(
            target: .claudeCode,
            homeDirectory: home,
            pluginSourceDirectory: pluginSource
        )
        XCTAssertTrue(HookInstaller.status(for: .claudeCode, homeDirectory: home).installed)

        let expectedEvents = [
            "SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse",
            "PostToolUseFailure", "PermissionRequest", "Notification", "Stop",
            "SubagentStart", "SubagentStop", "SessionEnd"
        ]

        func verify(_ root: [String: Any]) throws {
            XCTAssertEqual(root["model"] as? String, "opus")
            XCTAssertEqual((root["env"] as? [String: Any])?["FOO"] as? String, "bar")
            XCTAssertNotNil(root["permissions"])

            let hooks = try XCTUnwrap(root["hooks"] as? [String: Any])
            for event in expectedEvents {
                XCTAssertEqual(managedEntries(hooks, event: event).count, 1, "Duplicate or missing hook for \(event)")
                let managed = managedEntries(hooks, event: event)
                let allCommands = managed.flatMap { commands(in: $0) }
                XCTAssertTrue(allCommands.contains {
                    $0.contains("serein-bar/report_status.py")
                        && $0.contains("--agent claudeCode")
                        && $0.contains("--event \(event)")
                })
            }

            // Rex's SessionStart hook survives.
            let sessionCommands = entries(hooks, event: "SessionStart").flatMap { commands(in: $0) }
            XCTAssertTrue(sessionCommands.contains { $0.contains("rex_hook.py") })
            XCTAssertEqual(entries(hooks, event: "SessionStart").count, 2)

            // Existing non-SereinBar Notification hook survives.
            let notificationCommands = entries(hooks, event: "Notification").flatMap { commands(in: $0) }
            XCTAssertTrue(notificationCommands.contains { $0.contains("afplay") })
            XCTAssertEqual(entries(hooks, event: "Notification").count, 2)
        }

        let firstRoot = try readJSON(settingsURL)
        try verify(firstRoot)

        // Re-install must be completely idempotent.
        try HookInstaller.install(
            target: .claudeCode,
            homeDirectory: home,
            pluginSourceDirectory: pluginSource
        )
        let secondRoot = try readJSON(settingsURL)
        try verify(secondRoot)

        // Formatting guarantees.
        let written = try String(contentsOf: settingsURL, encoding: .utf8)
        XCTAssertTrue(written.hasSuffix("\n"))
        XCTAssertFalse(written.contains("\\/"))

        // Uninstall keeps Rex and unrelated top-level keys, removes only SereinBar hooks.
        try HookInstaller.uninstall(target: .claudeCode, homeDirectory: home)
        let afterUninstall = try readJSON(settingsURL)
        XCTAssertEqual(afterUninstall["model"] as? String, "opus")
        XCTAssertEqual((afterUninstall["env"] as? [String: Any])?["FOO"] as? String, "bar")
        XCTAssertNotNil(afterUninstall["permissions"])

        let hooksAfter = try XCTUnwrap(afterUninstall["hooks"] as? [String: Any])
        XCTAssertEqual(entries(hooksAfter, event: "SessionStart").count, 1)
        XCTAssertTrue(entries(hooksAfter, event: "SessionStart")
            .flatMap { commands(in: $0) }
            .contains { $0.contains("rex_hook.py") })
        XCTAssertEqual(entries(hooksAfter, event: "Notification").count, 1)
        XCTAssertTrue(entries(hooksAfter, event: "Notification")
            .flatMap { commands(in: $0) }
            .contains { $0.contains("afplay") })
        for event in expectedEvents where event != "SessionStart" && event != "Notification" {
            XCTAssertNil(hooksAfter[event], "\(event) should be cleaned up")
        }
        XCTAssertFalse(HookInstaller.status(for: .claudeCode, homeDirectory: home).installed)
    }

    func testUninstallRemovesHooksKeyWhenItBecomesEmpty() throws {
        let home = try makeTempHome()
        let settingsURL = home.appendingPathComponent(".claude/settings.json")
        try write(#"{"model":"opus"}"#, to: settingsURL)

        try HookInstaller.install(
            target: .claudeCode,
            homeDirectory: home,
            pluginSourceDirectory: pluginSource
        )
        XCTAssertNotNil(try readJSON(settingsURL)["hooks"])

        try HookInstaller.uninstall(target: .claudeCode, homeDirectory: home)
        let root = try readJSON(settingsURL)
        XCTAssertNil(root["hooks"])
        XCTAssertEqual(root["model"] as? String, "opus")
    }

    func testUninstallIsNoOpWhenConfigFileDoesNotExist() throws {
        let home = try makeTempHome()
        for target in HookTarget.allCases {
            XCTAssertNoThrow(try HookInstaller.uninstall(target: target, homeDirectory: home), "\(target)")
        }
    }

    // MARK: - Codex

    func testCodexInstallPreservesExistingHooksAndIsIdempotent() throws {
        let home = try makeTempHome()
        let hooksURL = home.appendingPathComponent(".codex/hooks.json")
        let existing = """
        {
          "version": 1,
          "hooks": {
            "SessionStart": [
              { "hooks": [ { "type": "command", "command": "python3 ~/.rex/rex_hook.py" } ] }
            ]
          }
        }
        """
        try write(existing, to: hooksURL)

        let port: UInt16 = 48123
        try HookInstaller.install(
            target: .codex,
            port: port,
            homeDirectory: home,
            pluginSourceDirectory: pluginSource
        )
        XCTAssertTrue(HookInstaller.status(for: .codex, homeDirectory: home).installed)

        let expectedEvents = ["SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "Stop"]

        func verify(_ root: [String: Any]) throws {
            XCTAssertEqual(root["version"] as? Int, 1)
            let hooks = try XCTUnwrap(root["hooks"] as? [String: Any])
            for event in expectedEvents {
                let managed = managedEntries(hooks, event: event)
                XCTAssertEqual(managed.count, 1, "Duplicate or missing hook for \(event)")
                let allCommands = managed.flatMap { commands(in: $0) }
                XCTAssertTrue(allCommands.contains {
                    $0.contains("SEREIN_HOOK_PORT=\(port)")
                        && $0.contains("--agent codex")
                        && $0.contains("--event \(event)")
                })
            }
            let sessionCommands = entries(hooks, event: "SessionStart").flatMap { commands(in: $0) }
            XCTAssertTrue(sessionCommands.contains { $0.contains("rex_hook.py") })
            XCTAssertEqual(entries(hooks, event: "SessionStart").count, 2)
            XCTAssertNil(hooks["Notification"])
            XCTAssertNil(hooks["SessionEnd"])
        }

        try verify(try readJSON(hooksURL))

        // Re-install must not duplicate entries.
        try HookInstaller.install(
            target: .codex,
            port: port,
            homeDirectory: home,
            pluginSourceDirectory: pluginSource
        )
        try verify(try readJSON(hooksURL))

        try HookInstaller.uninstall(target: .codex, homeDirectory: home)
        let afterUninstall = try readJSON(hooksURL)
        XCTAssertEqual(afterUninstall["version"] as? Int, 1)
        let hooksAfter = try XCTUnwrap(afterUninstall["hooks"] as? [String: Any])
        XCTAssertEqual(entries(hooksAfter, event: "SessionStart").count, 1)
        XCTAssertTrue(entries(hooksAfter, event: "SessionStart")
            .flatMap { commands(in: $0) }
            .contains { $0.contains("rex_hook.py") })
        for event in expectedEvents where event != "SessionStart" {
            XCTAssertNil(hooksAfter[event])
        }
        XCTAssertFalse(HookInstaller.status(for: .codex, homeDirectory: home).installed)
    }

    // MARK: - Malformed JSON

    func testMalformedJSONThrowsAndLeavesFileUntouched() throws {
        let cases: [(HookTarget, String)] = [
            (.claudeCode, ".claude/settings.json"),
            (.codex, ".codex/hooks.json"),
            (.geminiCLI, ".gemini/settings.json"),
            (.cursor, ".cursor/hooks.json"),
            (.windsurf, ".codeium/windsurf/hooks.json"),
            (.qwenCode, ".qwen/settings.json"),
            (.droid, ".factory/settings.json")
        ]

        for (target, relativePath) in cases {
            let home = try makeTempHome()
            let url = home.appendingPathComponent(relativePath)
            let original = Data("{ this is not valid json".utf8)
            try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try original.write(to: url)

            XCTAssertThrowsError(try HookInstaller.install(
                target: target,
                homeDirectory: home,
                pluginSourceDirectory: pluginSource
            )) { error in
                guard let installerError = error as? HookInstallerError,
                      case .invalidJSON = installerError else {
                    return XCTFail("Expected invalidJSON, got \(error)")
                }
            }
            XCTAssertEqual(try Data(contentsOf: url), original)

            // Non-object JSON is also rejected.
            let arrayJSON = Data("[1, 2, 3]".utf8)
            try arrayJSON.write(to: url)
            XCTAssertThrowsError(try HookInstaller.install(
                target: target,
                homeDirectory: home,
                pluginSourceDirectory: pluginSource
            )) { error in
                guard let installerError = error as? HookInstallerError,
                      case .invalidJSON = installerError else {
                    return XCTFail("Expected invalidJSON, got \(error)")
                }
            }
            XCTAssertEqual(try Data(contentsOf: url), arrayJSON)

            // Uninstall should not clobber malformed JSON either.
            XCTAssertThrowsError(try HookInstaller.uninstall(target: target, homeDirectory: home)) { error in
                guard let installerError = error as? HookInstallerError,
                      case .invalidJSON = installerError else {
                    return XCTFail("Expected invalidJSON, got \(error)")
                }
            }
            XCTAssertEqual(try Data(contentsOf: url), arrayJSON)
        }
    }

    func testMissingPluginSourceThrows() throws {
        let home = try makeTempHome()
        let missing = home.appendingPathComponent("does-not-exist")
        XCTAssertThrowsError(try HookInstaller.install(
            target: .antigravity,
            homeDirectory: home,
            pluginSourceDirectory: missing
        )) { error in
            XCTAssertEqual(error as? HookInstallerError, HookInstallerError.pluginSourceNotFound)
        }
        XCTAssertFalse(HookInstaller.status(for: .antigravity, homeDirectory: home).installed)
    }

    // MARK: - Status aggregation

    func testAllStatusesAndInstallAll() throws {
        let home = try makeTempHome()
        let apps = try makeEmptyApplications()
        try markAllTargetsDetected(in: home)

        let initial = HookInstaller.allStatuses(
            homeDirectory: home,
            applicationsDirectory: apps,
            executableSearchPaths: []
        )
        XCTAssertEqual(initial.count, HookTarget.allCases.count)
        for target in HookTarget.allCases {
            XCTAssertFalse(initial[target]?.installed ?? true)
            XCTAssertFalse(initial[target]?.configPath.isEmpty ?? true)
            XCTAssertTrue(initial[target]?.detected ?? false, "\(target) should be detected")
        }

        try HookInstaller.installAll(
            homeDirectory: home,
            applicationsDirectory: apps,
            executableSearchPaths: [],
            pluginSourceDirectory: pluginSource
        )

        let installed = HookInstaller.allStatuses(
            homeDirectory: home,
            applicationsDirectory: apps,
            executableSearchPaths: []
        )
        for target in HookTarget.allCases {
            XCTAssertTrue(installed[target]?.installed ?? false, "\(target) should be installed")
        }

        XCTAssertTrue(fileManager.fileExists(
            atPath: home.appendingPathComponent(".config/serein-bar/report_status.py").path
        ))

        for target in HookTarget.allCases {
            try HookInstaller.uninstall(target: target, homeDirectory: home)
        }
        let removed = HookInstaller.allStatuses(
            homeDirectory: home,
            applicationsDirectory: apps,
            executableSearchPaths: []
        )
        for target in HookTarget.allCases {
            XCTAssertFalse(removed[target]?.installed ?? true, "\(target) should be uninstalled")
        }
    }

    func testDefaultPluginSourceDirectoryFindsRepoPlugin() throws {
        let source = try XCTUnwrap(HookInstaller.defaultPluginSourceDirectory())
        XCTAssertTrue(fileManager.fileExists(
            atPath: source.appendingPathComponent("scripts/report_status.py").path
        ))
    }

    // MARK: - Local detection

    func testLocalDetectionIsFalseInEmptyEnvironment() throws {
        let home = try makeTempHome()
        let apps = try makeEmptyApplications()

        for target in HookTarget.allCases {
            XCTAssertFalse(
                HookInstaller.isDetected(
                    target: target,
                    homeDirectory: home,
                    applicationsDirectory: apps,
                    executableSearchPaths: []
                ),
                "\(target) should not be detected"
            )
        }
        XCTAssertTrue(HookInstaller.detectedTargets(
            homeDirectory: home,
            applicationsDirectory: apps,
            executableSearchPaths: []
        ).isEmpty)

        let statuses = HookInstaller.allStatuses(
            homeDirectory: home,
            applicationsDirectory: apps,
            executableSearchPaths: []
        )
        for target in HookTarget.allCases {
            XCTAssertFalse(statuses[target]?.detected ?? true, "\(target) detected flag")
        }
    }

    func testDetectionByConfigDirectoryAppBundleAndBinary() throws {
        // 1. Config directory / settings markers.
        let home = try makeTempHome()
        let apps = try makeEmptyApplications()
        let markers: [(HookTarget, String)] = [
            (.antigravity, ".antigravity"),
            (.claudeCode, ".claude"),
            (.codex, ".codex"),
            (.opencode, ".config/opencode"),
            (.geminiCLI, ".gemini/settings.json"),
            (.cursor, ".cursor"),
            (.windsurf, ".codeium/windsurf"),
            (.copilot, ".copilot"),
            (.cline, "Documents/Cline"),
            (.qwenCode, ".qwen"),
            (.droid, ".factory")
        ]
        for (target, marker) in markers {
            let url = home.appendingPathComponent(marker)
            if marker.hasSuffix(".json") {
                try write("{}", to: url)
            } else {
                try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
            }
            XCTAssertTrue(
                HookInstaller.isDetected(
                    target: target,
                    homeDirectory: home,
                    applicationsDirectory: apps,
                    executableSearchPaths: []
                ),
                "\(target) should be detected via \(marker)"
            )
        }

        // 2. Application bundles.
        let appsHome = try makeTempHome()
        let appsDir = try makeEmptyApplications()
        let appBundles: [(HookTarget, String)] = [
            (.antigravity, "Antigravity"),
            (.claudeCode, "Claude"),
            (.codex, "Codex"),
            (.opencode, "OpenCode"),
            (.cursor, "Cursor"),
            (.windsurf, "Windsurf")
        ]
        for (target, app) in appBundles {
            try fileManager.createDirectory(
                at: appsDir.appendingPathComponent("\(app).app"),
                withIntermediateDirectories: true
            )
            XCTAssertTrue(
                HookInstaller.isDetected(
                    target: target,
                    homeDirectory: appsHome,
                    applicationsDirectory: appsDir,
                    executableSearchPaths: []
                ),
                "\(target) should be detected via \(app).app"
            )
        }

        // 3. CLI binaries on the lookup paths.
        let binHome = try makeTempHome()
        let binDir = try makeEmptyApplications()
        for binary in ["claude", "codex", "opencode", "gemini", "cursor-agent", "copilot", "cline", "qwen", "droid"] {
            try write("#!/bin/sh\n", to: binDir.appendingPathComponent(binary))
        }
        let emptyApps = try makeEmptyApplications()
        for target in [HookTarget.claudeCode, .codex, .opencode, .geminiCLI, .cursor, .copilot, .cline, .qwenCode, .droid] {
            XCTAssertTrue(
                HookInstaller.isDetected(
                    target: target,
                    homeDirectory: binHome,
                    applicationsDirectory: emptyApps,
                    executableSearchPaths: [binDir.path]
                ),
                "\(target) should be detected via CLI binary"
            )
        }
        // Windsurf has no CLI binary requirement and no local files -> undetected.
        XCTAssertFalse(HookInstaller.isDetected(
            target: .windsurf,
            homeDirectory: binHome,
            applicationsDirectory: emptyApps,
            executableSearchPaths: [binDir.path]
        ))
    }

    func testInstallAllSkipsUndetectedTargets() throws {
        let home = try makeTempHome()
        let apps = try makeEmptyApplications()
        try fileManager.createDirectory(at: home.appendingPathComponent(".claude"), withIntermediateDirectories: true)

        XCTAssertEqual(
            HookInstaller.detectedTargets(
                homeDirectory: home,
                applicationsDirectory: apps,
                executableSearchPaths: []
            ),
            [.claudeCode]
        )

        try HookInstaller.installAll(
            homeDirectory: home,
            applicationsDirectory: apps,
            executableSearchPaths: [],
            pluginSourceDirectory: pluginSource
        )

        let statuses = HookInstaller.allStatuses(
            homeDirectory: home,
            applicationsDirectory: apps,
            executableSearchPaths: []
        )
        XCTAssertTrue(statuses[.claudeCode]?.installed ?? false)
        for target in HookTarget.allCases where target != .claudeCode {
            XCTAssertFalse(statuses[target]?.installed ?? true, "\(target) should not be installed")
        }

        // No stray config folders were created for undetected agents.
        for relativePath in [
            ".codex", ".config/opencode", ".gemini", ".cursor", ".codeium",
            ".copilot", "Documents", ".qwen", ".factory"
        ] {
            XCTAssertFalse(
                fileManager.fileExists(atPath: home.appendingPathComponent(relativePath).path),
                "\(relativePath) should not be created"
            )
        }
    }

    // MARK: - OpenCode plugin

    func testOpenCodePluginInstallAndUninstall() throws {
        let home = try makeTempHome()
        let pluginURL = home.appendingPathComponent(".config/opencode/plugins/serein-bar.js")

        XCTAssertFalse(HookInstaller.status(for: .opencode, homeDirectory: home).installed)

        // The ESM plugin is self-contained: it installs even without a plugin source.
        let port: UInt16 = 48123
        try HookInstaller.install(
            target: .opencode,
            port: port,
            homeDirectory: home,
            pluginSourceDirectory: home.appendingPathComponent("not-needed")
        )

        XCTAssertTrue(fileManager.fileExists(atPath: pluginURL.path))
        let source = try String(contentsOf: pluginURL, encoding: .utf8)
        for needle in [
            "serein-bar-managed",
            "export const SereinBarPlugin",
            "http://127.0.0.1:\(port)/event",
            "agent: \"opencode\"",
            "fetch(",
            "AbortController",
            "session.status", "session.idle", "session.error",
            "tool.execute.before", "tool.execute.after",
            "permission.asked", "permission.updated"
        ] {
            XCTAssertTrue(source.contains(needle), "OpenCode plugin missing \(needle)")
        }

        let status = HookInstaller.status(for: .opencode, homeDirectory: home)
        XCTAssertTrue(status.installed)
        XCTAssertEqual(status.configPath, pluginURL.path)

        try HookInstaller.uninstall(target: .opencode, homeDirectory: home)
        XCTAssertFalse(fileManager.fileExists(atPath: pluginURL.path))
        XCTAssertFalse(HookInstaller.status(for: .opencode, homeDirectory: home).installed)
    }

    // MARK: - Cursor

    func testCursorInstallPreservesExistingHooksAndUninstall() throws {
        let home = try makeTempHome()
        let hooksURL = home.appendingPathComponent(".cursor/hooks.json")
        let existing = """
        {
          "version": 1,
          "hooks": {
            "beforeSubmitPrompt": [
              { "command": "./scripts/user-hook.sh" }
            ],
            "afterFileEdit": [
              { "command": "./scripts/format.sh" }
            ]
          }
        }
        """
        try write(existing, to: hooksURL)

        try HookInstaller.install(target: .cursor, homeDirectory: home, pluginSourceDirectory: pluginSource)
        XCTAssertTrue(HookInstaller.status(for: .cursor, homeDirectory: home).installed)

        let expectedEvents = ["beforeSubmitPrompt", "preToolUse", "postToolUse", "stop"]
        func verify(_ root: [String: Any]) throws {
            XCTAssertEqual(root["version"] as? Int, 1)
            let hooks = try XCTUnwrap(root["hooks"] as? [String: Any])
            for event in expectedEvents {
                let managed = managedEntries(hooks, event: event)
                XCTAssertEqual(managed.count, 1, "Duplicate or missing hook for \(event)")
                XCTAssertTrue(managed.flatMap { commands(in: $0) }.contains {
                    $0.contains("serein-bar/report_status.py")
                        && $0.contains("--agent cursor")
                        && $0.contains("--event \(event)")
                })
            }
            // Existing user hooks survive.
            let promptCommands = entries(hooks, event: "beforeSubmitPrompt").flatMap { commands(in: $0) }
            XCTAssertTrue(promptCommands.contains { $0.contains("user-hook.sh") })
            XCTAssertEqual(entries(hooks, event: "beforeSubmitPrompt").count, 2)
            let editCommands = entries(hooks, event: "afterFileEdit").flatMap { commands(in: $0) }
            XCTAssertTrue(editCommands.contains { $0.contains("format.sh") })
        }

        try verify(try readJSON(hooksURL))

        // Idempotent re-install.
        try HookInstaller.install(target: .cursor, homeDirectory: home, pluginSourceDirectory: pluginSource)
        try verify(try readJSON(hooksURL))

        try HookInstaller.uninstall(target: .cursor, homeDirectory: home)
        let after = try readJSON(hooksURL)
        XCTAssertEqual(after["version"] as? Int, 1)
        let hooksAfter = try XCTUnwrap(after["hooks"] as? [String: Any])
        XCTAssertEqual(entries(hooksAfter, event: "beforeSubmitPrompt").count, 1)
        XCTAssertTrue(entries(hooksAfter, event: "beforeSubmitPrompt")
            .flatMap { commands(in: $0) }
            .contains { $0.contains("user-hook.sh") })
        XCTAssertNotNil(hooksAfter["afterFileEdit"])
        for event in expectedEvents where event != "beforeSubmitPrompt" {
            XCTAssertNil(hooksAfter[event], "\(event) should be cleaned up")
        }
        XCTAssertFalse(HookInstaller.status(for: .cursor, homeDirectory: home).installed)
    }

    func testCursorAddsVersionWhenMissing() throws {
        let home = try makeTempHome()
        let hooksURL = home.appendingPathComponent(".cursor/hooks.json")
        try write("{}", to: hooksURL)

        try HookInstaller.install(target: .cursor, homeDirectory: home, pluginSourceDirectory: pluginSource)
        XCTAssertEqual(try readJSON(hooksURL)["version"] as? Int, 1)
    }

    // MARK: - Gemini CLI

    func testGeminiCLIInstallPreservesSettingsAndUninstall() throws {
        let home = try makeTempHome()
        let settingsURL = home.appendingPathComponent(".gemini/settings.json")
        let existing = """
        {
          "theme": "GitHub",
          "hooks": {
            "BeforeTool": [
              { "hooks": [ { "type": "command", "command": "python3 ~/.gemini/user_hook.py" } ] }
            ]
          }
        }
        """
        try write(existing, to: settingsURL)

        try HookInstaller.install(target: .geminiCLI, homeDirectory: home, pluginSourceDirectory: pluginSource)
        XCTAssertTrue(HookInstaller.status(for: .geminiCLI, homeDirectory: home).installed)

        let expectedEvents = [
            "SessionStart", "BeforeAgent", "BeforeTool", "AfterTool",
            "Notification", "AfterAgent", "SessionEnd"
        ]
        func verify(_ root: [String: Any]) throws {
            XCTAssertEqual(root["theme"] as? String, "GitHub")
            let hooks = try XCTUnwrap(root["hooks"] as? [String: Any])
            for event in expectedEvents {
                let managed = managedEntries(hooks, event: event)
                XCTAssertEqual(managed.count, 1, "Duplicate or missing hook for \(event)")
                XCTAssertTrue(managed.flatMap { commands(in: $0) }.contains {
                    $0.contains("--agent geminiCLI") && $0.contains("--event \(event)")
                })
            }
            let beforeTool = entries(hooks, event: "BeforeTool").flatMap { commands(in: $0) }
            XCTAssertTrue(beforeTool.contains { $0.contains("user_hook.py") })
            XCTAssertEqual(entries(hooks, event: "BeforeTool").count, 2)
        }

        try verify(try readJSON(settingsURL))

        // Idempotent re-install.
        try HookInstaller.install(target: .geminiCLI, homeDirectory: home, pluginSourceDirectory: pluginSource)
        try verify(try readJSON(settingsURL))

        try HookInstaller.uninstall(target: .geminiCLI, homeDirectory: home)
        let after = try readJSON(settingsURL)
        XCTAssertEqual(after["theme"] as? String, "GitHub")
        let hooksAfter = try XCTUnwrap(after["hooks"] as? [String: Any])
        XCTAssertEqual(entries(hooksAfter, event: "BeforeTool").count, 1)
        XCTAssertTrue(entries(hooksAfter, event: "BeforeTool")
            .flatMap { commands(in: $0) }
            .contains { $0.contains("user_hook.py") })
        for event in expectedEvents where event != "BeforeTool" {
            XCTAssertNil(hooksAfter[event], "\(event) should be cleaned up")
        }
        XCTAssertFalse(HookInstaller.status(for: .geminiCLI, homeDirectory: home).installed)
    }

    // MARK: - Cline

    func testClineInstallPreservesUserScriptsAndUninstall() throws {
        let home = try makeTempHome()
        let hooksDir = home.appendingPathComponent("Documents/Cline/Hooks")
        let userScript = hooksDir.appendingPathComponent("TaskStart")
        let userContent = "#!/bin/sh\necho user-task-start\n"
        try write(userContent, to: userScript)
        try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: userScript.path)

        try HookInstaller.install(target: .cline, homeDirectory: home, pluginSourceDirectory: pluginSource)
        XCTAssertTrue(HookInstaller.status(for: .cline, homeDirectory: home).installed)

        // User-authored script is never overwritten.
        XCTAssertEqual(try String(contentsOf: userScript, encoding: .utf8), userContent)

        for event in ["PreToolUse", "PostToolUse", "TaskComplete"] {
            let url = hooksDir.appendingPathComponent(event)
            let content = try String(contentsOf: url, encoding: .utf8)
            XCTAssertTrue(content.contains("# serein-bar-managed"), event)
            XCTAssertTrue(content.contains("--agent cline"), event)
            XCTAssertTrue(content.contains("--event \(event)"), event)
            XCTAssertTrue(content.contains("report_status.py"), event)
            XCTAssertEqual(try permissions(of: url), 0o755, event)
        }

        // Re-install stays idempotent and still preserves the user script.
        try HookInstaller.install(target: .cline, homeDirectory: home, pluginSourceDirectory: pluginSource)
        XCTAssertEqual(try String(contentsOf: userScript, encoding: .utf8), userContent)

        try HookInstaller.uninstall(target: .cline, homeDirectory: home)
        XCTAssertTrue(fileManager.fileExists(atPath: userScript.path), "User script must survive uninstall")
        XCTAssertEqual(try String(contentsOf: userScript, encoding: .utf8), userContent)
        for event in ["PreToolUse", "PostToolUse", "TaskComplete"] {
            XCTAssertFalse(
                fileManager.fileExists(atPath: hooksDir.appendingPathComponent(event).path),
                "\(event) should be removed"
            )
        }
        XCTAssertFalse(HookInstaller.status(for: .cline, homeDirectory: home).installed)
    }

    // MARK: - Copilot, Windsurf, Qwen Code, Droid

    func testCopilotDedicatedHookFileInstallAndUninstall() throws {
        let home = try makeTempHome()
        let hookURL = home.appendingPathComponent(".copilot/hooks/serein-bar.json")

        try HookInstaller.install(
            target: .copilot,
            port: 49001,
            homeDirectory: home,
            pluginSourceDirectory: pluginSource
        )
        XCTAssertTrue(HookInstaller.status(for: .copilot, homeDirectory: home).installed)

        let root = try readJSON(hookURL)
        XCTAssertEqual(root["version"] as? Int, 1)
        let hooks = try XCTUnwrap(root["hooks"] as? [String: Any])
        for event in ["sessionStart", "userPromptSubmitted", "preToolUse", "postToolUse", "sessionEnd"] {
            let managed = managedEntries(hooks, event: event)
            XCTAssertEqual(managed.count, 1, event)
            XCTAssertTrue(managed.flatMap { commands(in: $0) }.contains {
                $0.contains("SEREIN_HOOK_PORT=49001")
                    && $0.contains("--agent copilot")
                    && $0.contains("--event \(event)")
            }, event)
        }

        try HookInstaller.uninstall(target: .copilot, homeDirectory: home)
        XCTAssertFalse(fileManager.fileExists(atPath: hookURL.path))
        XCTAssertFalse(HookInstaller.status(for: .copilot, homeDirectory: home).installed)
    }

    func testWindsurfQwenAndDroidMergeAndUninstall() throws {
        // Windsurf uses direct-style hook entries.
        let windsurfHome = try makeTempHome()
        let windsurfURL = windsurfHome.appendingPathComponent(".codeium/windsurf/hooks.json")
        try write(#"{"hooks":{"pre_user_prompt":[{"command":"./user.sh"}]}}"#, to: windsurfURL)

        try HookInstaller.install(target: .windsurf, homeDirectory: windsurfHome, pluginSourceDirectory: pluginSource)
        XCTAssertTrue(HookInstaller.status(for: .windsurf, homeDirectory: windsurfHome).installed)

        let expectedWindsurfEvents = [
            "pre_user_prompt", "pre_run_command", "post_run_command",
            "pre_write_code", "post_write_code", "post_cascade_response"
        ]
        func verifyWindsurf(_ root: [String: Any]) throws {
            let hooks = try XCTUnwrap(root["hooks"] as? [String: Any])
            for event in expectedWindsurfEvents {
                let managed = managedEntries(hooks, event: event)
                XCTAssertEqual(managed.count, 1, event)
                XCTAssertTrue(managed.flatMap { commands(in: $0) }.contains {
                    $0.contains("--agent windsurf") && $0.contains("--event \(event)")
                }, event)
            }
            let prompt = entries(hooks, event: "pre_user_prompt").flatMap { commands(in: $0) }
            XCTAssertTrue(prompt.contains { $0.contains("user.sh") })
            XCTAssertEqual(entries(hooks, event: "pre_user_prompt").count, 2)
        }
        try verifyWindsurf(try readJSON(windsurfURL))
        try HookInstaller.install(target: .windsurf, homeDirectory: windsurfHome, pluginSourceDirectory: pluginSource)
        try verifyWindsurf(try readJSON(windsurfURL))

        try HookInstaller.uninstall(target: .windsurf, homeDirectory: windsurfHome)
        let windsurfAfter = try readJSON(windsurfURL)
        let windsurfHooksAfter = try XCTUnwrap(windsurfAfter["hooks"] as? [String: Any])
        XCTAssertEqual(entries(windsurfHooksAfter, event: "pre_user_prompt").count, 1)
        XCTAssertTrue(entries(windsurfHooksAfter, event: "pre_user_prompt")
            .flatMap { commands(in: $0) }
            .contains { $0.contains("user.sh") })
        XCTAssertNil(windsurfHooksAfter["pre_run_command"])
        XCTAssertFalse(HookInstaller.status(for: .windsurf, homeDirectory: windsurfHome).installed)

        // Qwen Code & Droid merge Claude-style hooks into their settings files.
        for (target, relativePath, agent) in [
            (HookTarget.qwenCode, ".qwen/settings.json", "qwenCode"),
            (HookTarget.droid, ".factory/settings.json", "droid")
        ] {
            let home = try makeTempHome()
            let url = home.appendingPathComponent(relativePath)
            try write(#"{"preserve": true}"#, to: url)

            try HookInstaller.install(target: target, homeDirectory: home, pluginSourceDirectory: pluginSource)
            XCTAssertTrue(HookInstaller.status(for: target, homeDirectory: home).installed)

            let root = try readJSON(url)
            XCTAssertEqual(root["preserve"] as? Bool, true)
            let hooks = try XCTUnwrap(root["hooks"] as? [String: Any])
            for event in ["SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "Stop"] {
                let managed = managedEntries(hooks, event: event)
                XCTAssertEqual(managed.count, 1, "\(target) \(event)")
                XCTAssertTrue(managed.flatMap { commands(in: $0) }.contains {
                    $0.contains("--agent \(agent)") && $0.contains("--event \(event)")
                }, "\(target) \(event)")
            }

            try HookInstaller.uninstall(target: target, homeDirectory: home)
            let after = try readJSON(url)
            XCTAssertEqual(after["preserve"] as? Bool, true)
            XCTAssertNil(after["hooks"])
            XCTAssertFalse(HookInstaller.status(for: target, homeDirectory: home).installed)
        }
    }

    // MARK: - AppState integration

    @MainActor
    func testAppStateHookInstallAndUninstallUpdatesStatuses() throws {
        let home = try makeTempHome()
        let apps = try makeEmptyApplications()
        let state = AppState(
            enableBackgroundUpdateCheck: false,
            hookHomeDirectory: home,
            hookApplicationsDirectory: apps,
            hookExecutableSearchPaths: []
        )

        XCTAssertEqual(state.hookStatuses.count, HookTarget.allCases.count)
        XCTAssertFalse(state.hookStatuses[.claudeCode]?.installed ?? true)
        XCTAssertNil(state.hookActionMessage)
        XCTAssertTrue(state.detectedHookTargets.isEmpty)

        // Nothing detected yet: bulk import is a no-op with a friendly hint.
        state.installAllHooks()
        XCTAssertFalse(state.hookStatuses[.claudeCode]?.installed ?? true)
        XCTAssertFalse(state.hookActionIsError)
        XCTAssertTrue(state.hookActionMessage?.contains("未检测到") ?? false)

        state.installHook(for: .claudeCode)
        XCTAssertTrue(state.hookStatuses[.claudeCode]?.installed ?? false)
        XCTAssertFalse(state.hookActionIsError)
        XCTAssertNotNil(state.hookActionMessage)

        state.installHook(for: .codex)
        XCTAssertTrue(state.hookStatuses[.codex]?.installed ?? false)
        XCTAssertFalse(state.hookActionIsError)
        XCTAssertTrue(state.hookActionMessage?.contains("Codex") ?? false)
        XCTAssertTrue(state.hookActionMessage?.contains("确认信任") ?? false)

        state.uninstallHook(for: .claudeCode)
        XCTAssertFalse(state.hookStatuses[.claudeCode]?.installed ?? true)
        XCTAssertTrue(state.hookStatuses[.codex]?.installed ?? false)
        XCTAssertFalse(state.hookActionIsError)

        // Mark every agent as locally present, then bulk import only detected targets.
        try markAllTargetsDetected(in: home)
        state.refreshHookStatuses()
        XCTAssertEqual(state.detectedHookTargets, HookTarget.allCases)

        state.installAllHooks()
        for target in HookTarget.allCases {
            XCTAssertTrue(state.hookStatuses[target]?.installed ?? false, "\(target)")
        }
        XCTAssertFalse(state.hookActionIsError)
        let message = try XCTUnwrap(state.hookActionMessage)
        XCTAssertTrue(message.contains("已一键导入"))
        XCTAssertTrue(message.contains("\(HookTarget.allCases.count)"))

        state.uninstallHook(for: .antigravity)
        XCTAssertFalse(state.hookStatuses[.antigravity]?.installed ?? true)

        state.refreshHookStatuses()
        XCTAssertEqual(state.hookStatuses.count, HookTarget.allCases.count)
    }
}