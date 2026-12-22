import Foundation
import XCTest
@testable import SereinBar

private final class MockNotificationManager: UserNotificationManaging, @unchecked Sendable {
    var status: NotificationPermissionStatus
    var grantOnRequest: Bool = true
    var requestError: Error?
    var postError: Error?
    var requestCount = 0
    var openSettingsCount = 0
    var posted: [(identifier: String, title: String, body: String)] = []

    init(status: NotificationPermissionStatus) {
        self.status = status
    }

    func permissionStatus() async -> NotificationPermissionStatus {
        status
    }

    func requestAuthorization() async throws -> Bool {
        requestCount += 1
        if let requestError { throw requestError }
        status = grantOnRequest ? .authorized : .denied
        return grantOnRequest
    }

    func postNotification(identifier: String, title: String, body: String) async throws {
        if let postError { throw postError }
        posted.append((identifier, title, body))
    }

    @MainActor
    func openSystemNotificationSettings() {
        openSettingsCount += 1
    }
}

final class NotificationSyncTests: XCTestCase {
    private var tempHome: URL!

    override func setUpWithError() throws {
        tempHome = FileManager.default.temporaryDirectory
            .appendingPathComponent("SereinBarNotifSyncTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempHome, withIntermediateDirectories: true)
        UserDefaults.standard.removeObject(forKey: "SereinBar.notificationsEnabled")
    }

    override func tearDownWithError() throws {
        if let tempHome {
            try? FileManager.default.removeItem(at: tempHome)
        }
        UserDefaults.standard.removeObject(forKey: "SereinBar.notificationsEnabled")
    }

    @MainActor
    func testSwitchReflectsSystemDeniedAndAutoEnablesAfterReturningFromSettings() async {
        let mock = MockNotificationManager(status: .denied)
        let state = AppState(
            notificationManager: mock,
            enableBackgroundUpdateCheck: false,
            hookHomeDirectory: tempHome
        )

        await state.syncNotificationPermission()
        XCTAssertEqual(state.notificationPermission, .denied)
        // Even though UserDefaults defaults to true, effective switch must be OFF when system denied!
        XCTAssertFalse(state.effectiveNotificationsEnabled)

        await state.enableNotificationsWithPermissionCheck()
        XCTAssertFalse(state.effectiveNotificationsEnabled)
        XCTAssertTrue(state.notificationFeedbackIsError)

        state.openSystemNotificationSettings()
        XCTAssertEqual(mock.openSettingsCount, 1)

        // Simulate user enabling notifications in macOS System Settings and returning to SereinBar.
        mock.status = .authorized
        await state.syncNotificationPermission()
        XCTAssertEqual(state.notificationPermission, .authorized)
        XCTAssertTrue(state.effectiveNotificationsEnabled)
        XCTAssertFalse(state.notificationFeedbackIsError)
    }

    @MainActor
    func testNotDeterminedRequestsPermissionAndSyncsSwitch() async {
        let mock = MockNotificationManager(status: .notDetermined)
        mock.grantOnRequest = true
        let state = AppState(
            notificationManager: mock,
            enableBackgroundUpdateCheck: false,
            hookHomeDirectory: tempHome
        )

        await state.syncNotificationPermission()
        XCTAssertFalse(state.effectiveNotificationsEnabled)

        await state.enableNotificationsWithPermissionCheck()
        XCTAssertEqual(mock.requestCount, 1)
        XCTAssertEqual(state.notificationPermission, .authorized)
        XCTAssertTrue(state.effectiveNotificationsEnabled)
    }

    @MainActor
    func testSendTestNotificationRequestsAuthAndDeliversBanner() async {
        let mock = MockNotificationManager(status: .notDetermined)
        mock.grantOnRequest = true
        let state = AppState(
            notificationManager: mock,
            enableBackgroundUpdateCheck: false,
            hookHomeDirectory: tempHome
        )

        await state.performSendTestNotification()
        XCTAssertEqual(mock.requestCount, 1)
        XCTAssertEqual(mock.posted.count, 1)
        XCTAssertTrue(mock.posted[0].title.contains("通知测试"))
        XCTAssertFalse(state.notificationFeedbackIsError)
    }

    @MainActor
    func testSendTestNotificationWarnsWhenDeniedOrBannerMuted() async {
        let mock = MockNotificationManager(status: .denied)
        let state = AppState(
            notificationManager: mock,
            enableBackgroundUpdateCheck: false,
            hookHomeDirectory: tempHome
        )

        await state.performSendTestNotification()
        XCTAssertTrue(mock.posted.isEmpty)
        XCTAssertTrue(state.notificationFeedbackIsError)

        mock.status = .authorizedBannerMuted
        await state.performSendTestNotification()
        XCTAssertEqual(mock.posted.count, 1)
        // Warns user that banner style is "None" even though notification was posted.
        XCTAssertTrue(state.notificationFeedbackIsError)
    }

    @MainActor
    func testNotifyIfNeededDeliversWaitingApprovalAndErrorAlerts() async throws {
        let mock = MockNotificationManager(status: .authorized)
        let state = AppState(
            notificationManager: mock,
            enableBackgroundUpdateCheck: false,
            hookHomeDirectory: tempHome
        )
        await state.syncNotificationPermission()

        let previous = DashboardSnapshot(
            agents: [AgentStatusItem(id: "codex-1", kind: .codex, name: "Codex", state: .running)]
        )
        let current = DashboardSnapshot(
            agents: [
                AgentStatusItem(id: "codex-1", kind: .codex, name: "Codex", state: .waitingApproval, detail: "执行 rm -rf"),
                AgentStatusItem(id: "claude-1", kind: .claudeCode, name: "Claude Code", state: .error, detail: "API 超时")
            ]
        )

        state.notifyIfNeeded(previous: previous, current: current)
        try await Task.sleep(for: .milliseconds(80))

        XCTAssertEqual(mock.posted.count, 2)
        XCTAssertTrue(mock.posted.contains { $0.title.contains("Codex 等待你的批准") && $0.body == "执行 rm -rf" })
        XCTAssertTrue(mock.posted.contains { $0.title.contains("Claude Code 执行出错") && $0.body == "API 超时" })
    }
}
