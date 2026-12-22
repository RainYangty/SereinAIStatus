//
//  NotificationManager.swift
//  SereinBar
//
//  Wraps macOS `UNUserNotificationCenter` permission inspection, authorization
//  requests, test/alert delivery, and deep-linking to System Settings → Notifications.
//

import AppKit
import Foundation
@preconcurrency import UserNotifications

public enum NotificationPermissionStatus: Equatable, Sendable {
    case notDetermined
    case authorized
    case authorizedBannerMuted
    case denied
    case unavailable

    public var canDeliver: Bool {
        switch self {
        case .authorized, .authorizedBannerMuted:
            return true
        case .notDetermined, .denied, .unavailable:
            return false
        }
    }
}

public protocol UserNotificationManaging: Sendable {
    func permissionStatus() async -> NotificationPermissionStatus
    func requestAuthorization() async throws -> Bool
    func postNotification(identifier: String, title: String, body: String) async throws
    @MainActor func openSystemNotificationSettings()
}

public struct SystemUserNotificationManager: UserNotificationManaging, Sendable {
    public init() {}

    private var canUseUserNotifications: Bool {
        guard let bundleID = Bundle.main.bundleIdentifier, !bundleID.isEmpty else {
            return false
        }
        return Bundle.main.bundleURL.pathExtension.lowercased() == "app"
    }

    public func permissionStatus() async -> NotificationPermissionStatus {
        guard canUseUserNotifications else { return .unavailable }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            return .notDetermined
        case .denied:
            return .denied
        case .authorized, .provisional, .ephemeral:
            if settings.alertSetting == .disabled || settings.alertStyle == .none {
                return .authorizedBannerMuted
            }
            return .authorized
        @unknown default:
            return .denied
        }
    }

    public func requestAuthorization() async throws -> Bool {
        guard canUseUserNotifications else { return false }
        await MainActor.run {
            NSApp.activate(ignoringOtherApps: true)
        }
        return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    public func postNotification(identifier: String, title: String, body: String) async throws {
        guard canUseUserNotifications else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        try await UNUserNotificationCenter.current().add(request)
    }

    @MainActor
    public func openSystemNotificationSettings() {
        let bundleID = Bundle.main.bundleIdentifier ?? "com.serein.bar"
        let candidates = [
            "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(bundleID)",
            "x-apple.systempreferences:com.apple.Notifications-Settings.extension",
            "x-apple.systempreferences:com.apple.preference.notifications"
        ]
        for raw in candidates {
            if let url = URL(string: raw), NSWorkspace.shared.open(url) {
                return
            }
        }
    }
}
