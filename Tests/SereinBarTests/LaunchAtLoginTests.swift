import Foundation
import XCTest
@testable import SereinBar

private final class MockLaunchAtLoginManager: LaunchAtLoginManaging, @unchecked Sendable {
    var enabled = false
    var shouldThrow: Error?
    var syncCount = 0

    var isEnabled: Bool { enabled }

    func setEnabled(_ enabled: Bool) throws {
        if let shouldThrow { throw shouldThrow }
        self.enabled = enabled
    }

    func syncIfEnabled() {
        syncCount += 1
    }
}

final class LaunchAtLoginTests: XCTestCase {
    private var tempHome: URL!

    override func setUpWithError() throws {
        tempHome = FileManager.default.temporaryDirectory
            .appendingPathComponent("SereinBarLaunchAtLoginTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempHome, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempHome {
            try? FileManager.default.removeItem(at: tempHome)
        }
    }

    func testEnableAndDisableWritesAndRemovesLaunchAgentPlist() throws {
        let appURL = URL(fileURLWithPath: "/Applications/SereinBar.app")
        let manager = LaunchAgentLoginManager(homeDirectory: tempHome, appBundleURL: appURL)

        XCTAssertFalse(manager.isEnabled)
        try manager.setEnabled(true)
        XCTAssertTrue(manager.isEnabled)

        let data = try Data(contentsOf: manager.plistURL)
        let plist = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )
        XCTAssertEqual(plist["Label"] as? String, "com.serein.bar")
        XCTAssertEqual(plist["ProgramArguments"] as? [String], ["/usr/bin/open", "-a", "/Applications/SereinBar.app"])
        XCTAssertEqual(plist["RunAtLoad"] as? Bool, true)
        XCTAssertEqual(plist["LimitLoadToSessionType"] as? String, "Aqua")

        try manager.setEnabled(false)
        XCTAssertFalse(manager.isEnabled)
        // Disabling again is an idempotent no-op.
        try manager.setEnabled(false)
        XCTAssertFalse(manager.isEnabled)
    }

    func testSyncIfEnabledUpdatesMovedAppPathAndIgnoresDisabledState() throws {
        let oldApp = URL(fileURLWithPath: "/Users/demo/build/SereinBar.app")
        let newApp = URL(fileURLWithPath: "/Applications/SereinBar.app")

        let disabledManager = LaunchAgentLoginManager(homeDirectory: tempHome, appBundleURL: newApp)
        disabledManager.syncIfEnabled()
        XCTAssertFalse(disabledManager.isEnabled)

        let oldManager = LaunchAgentLoginManager(homeDirectory: tempHome, appBundleURL: oldApp)
        try oldManager.setEnabled(true)

        let movedManager = LaunchAgentLoginManager(homeDirectory: tempHome, appBundleURL: newApp)
        movedManager.syncIfEnabled()

        let data = try Data(contentsOf: movedManager.plistURL)
        let plist = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )
        XCTAssertEqual(plist["ProgramArguments"] as? [String], ["/usr/bin/open", "-a", "/Applications/SereinBar.app"])
    }

    func testEnableRejectsNonAppBundleURL() {
        let binaryURL = URL(fileURLWithPath: "/tmp/SereinBar")
        let manager = LaunchAgentLoginManager(homeDirectory: tempHome, appBundleURL: binaryURL)

        XCTAssertThrowsError(try manager.setEnabled(true)) { error in
            XCTAssertEqual(error as? LaunchAtLoginError, .requiresAppBundle)
        }
        XCTAssertFalse(manager.isEnabled)
    }

    @MainActor
    func testAppStateReflectsLaunchAtLoginSuccessAndRevertsOnError() {
        let mock = MockLaunchAtLoginManager()
        let state = AppState(
            launchAtLoginManager: mock,
            enableBackgroundUpdateCheck: false,
            hookHomeDirectory: tempHome
        )
        XCTAssertEqual(mock.syncCount, 1)
        XCTAssertFalse(state.launchAtLoginEnabled)

        state.setLaunchAtLogin(true)
        XCTAssertTrue(state.launchAtLoginEnabled)
        XCTAssertNil(state.launchAtLoginError)

        mock.shouldThrow = LaunchAtLoginError.requiresAppBundle
        state.setLaunchAtLogin(false)
        XCTAssertTrue(state.launchAtLoginEnabled)
        XCTAssertEqual(state.launchAtLoginError, LaunchAtLoginError.requiresAppBundle.errorDescription)
    }
}
