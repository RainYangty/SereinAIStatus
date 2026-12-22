//
//  LaunchAtLoginManager.swift
//  SereinBar
//
//  Manages user-level macOS LaunchAgent registration (`~/Library/LaunchAgents/com.serein.bar.plist`)
//  so ad-hoc signed `.app` bundles launch reliably at GUI login without requiring notarization.
//

import Foundation

public protocol LaunchAtLoginManaging: Sendable {
    var isEnabled: Bool { get }
    func setEnabled(_ enabled: Bool) throws
    func syncIfEnabled()
}

public enum LaunchAtLoginError: LocalizedError, Equatable {
    case requiresAppBundle
    case ioFailed(String)

    public var errorDescription: String? {
        switch self {
        case .requiresAppBundle:
            return "仅支持在 SereinBar.app 应用包中开启开机自启动"
        case .ioFailed(let detail):
            return "更新开机自启动配置失败：\(detail)"
        }
    }
}

public struct LaunchAgentLoginManager: LaunchAtLoginManaging, Sendable {
    public static let agentLabel = "com.serein.bar"

    private let homeDirectory: URL
    private let appBundleURL: URL

    public init(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        appBundleURL: URL = Bundle.main.bundleURL
    ) {
        self.homeDirectory = homeDirectory
        self.appBundleURL = appBundleURL
    }

    public var plistURL: URL {
        homeDirectory
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
            .appendingPathComponent("\(Self.agentLabel).plist")
    }

    public var isEnabled: Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    public func setEnabled(_ enabled: Bool) throws {
        let fileManager = FileManager.default
        if enabled {
            guard appBundleURL.pathExtension == "app" else {
                throw LaunchAtLoginError.requiresAppBundle
            }
            let agentsDir = plistURL.deletingLastPathComponent()
            do {
                try fileManager.createDirectory(at: agentsDir, withIntermediateDirectories: true)
                let plist: [String: Any] = [
                    "Label": Self.agentLabel,
                    "ProgramArguments": ["/usr/bin/open", "-a", appBundleURL.path],
                    "RunAtLoad": true,
                    "LimitLoadToSessionType": "Aqua"
                ]
                let data = try PropertyListSerialization.data(
                    fromPropertyList: plist,
                    format: .xml,
                    options: 0
                )
                try data.write(to: plistURL, options: .atomic)
            } catch let error as LaunchAtLoginError {
                throw error
            } catch {
                throw LaunchAtLoginError.ioFailed(error.localizedDescription)
            }
        } else if fileManager.fileExists(atPath: plistURL.path) {
            do {
                try fileManager.removeItem(at: plistURL)
            } catch {
                throw LaunchAtLoginError.ioFailed(error.localizedDescription)
            }
        }
    }

    /// Keeps the LaunchAgent path aligned if the user moves `SereinBar.app` (e.g. into `/Applications`).
    public func syncIfEnabled() {
        guard isEnabled, appBundleURL.pathExtension == "app" else { return }
        if let data = try? Data(contentsOf: plistURL),
           let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
           let args = plist["ProgramArguments"] as? [String],
           args == ["/usr/bin/open", "-a", appBundleURL.path] {
            return
        }
        try? setEnabled(true)
    }
}
