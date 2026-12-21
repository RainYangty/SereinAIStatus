import XCTest
import Foundation
@testable import SereinBar

final class ReleaseUpdaterTests: XCTestCase {

    // MARK: - Helpers

    private static let abcSHA256 = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
    private static let emptySHA256 = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"

    private let releasePage = "https://github.com/RainYangty/SereinBar/releases/tag/v0.2.0"
    private let zipURL = "https://github.com/RainYangty/SereinBar/releases/download/v0.2.0/SereinBar-macos-arm64.zip"
    private let sumsURL = "https://github.com/RainYangty/SereinBar/releases/download/v0.2.0/SHA256SUMS.txt"

    private func makeReleaseJSON(
        tag: String = "v0.2.0",
        draft: Bool = false,
        prerelease: Bool = false,
        assets: [[String: String]] = [
            ["name": "SereinBar-macos-arm64.zip",
             "browser_download_url": "https://github.com/RainYangty/SereinBar/releases/download/v0.2.0/SereinBar-macos-arm64.zip"],
            ["name": "SHA256SUMS.txt",
             "browser_download_url": "https://github.com/RainYangty/SereinBar/releases/download/v0.2.0/SHA256SUMS.txt"],
        ]
    ) throws -> Data {
        let object: [String: Any] = [
            "tag_name": tag,
            "name": "SereinBar \(tag)",
            "body": "Release notes for \(tag)",
            "html_url": "https://github.com/RainYangty/SereinBar/releases/tag/\(tag)",
            "draft": draft,
            "prerelease": prerelease,
            "assets": assets,
        ]
        return try JSONSerialization.data(withJSONObject: object)
    }

    private func sampleRelease() -> GitHubReleaseInfo {
        GitHubReleaseInfo(
            tagName: "v0.2.0",
            version: SemanticVersion("v0.2.0")!,
            name: "SereinBar v0.2.0",
            body: "Release notes",
            htmlURL: URL(string: "https://github.com/RainYangty/SereinBar/releases/tag/v0.2.0")!,
            assetName: "SereinBar-macos-arm64.zip",
            assetDownloadURL: URL(string: "https://github.com/RainYangty/SereinBar/releases/download/v0.2.0/SereinBar-macos-arm64.zip")!,
            checksumDownloadURL: URL(string: "https://github.com/RainYangty/SereinBar/releases/download/v0.2.0/SHA256SUMS.txt")!
        )
    }

    // MARK: - SemanticVersion parsing

    func testSemanticVersionAcceptsOptionalVPrefix() {
        let withPrefix = SemanticVersion("v0.2.0")
        let withoutPrefix = SemanticVersion("0.2.0")
        XCTAssertNotNil(withPrefix)
        XCTAssertNotNil(withoutPrefix)
        XCTAssertEqual(withPrefix, withoutPrefix)
        XCTAssertEqual(withPrefix?.description, "0.2.0")
        XCTAssertEqual(withoutPrefix?.description, "0.2.0")
        XCTAssertEqual(SemanticVersion("v1.10.0")?.description, "1.10.0")
    }

    func testSemanticVersionAcceptsBuildMetadataSuffixes() {
        let paren = SemanticVersion("v0.1.168(261221)")
        let plus = SemanticVersion("v0.1.168+261221")
        let plain = SemanticVersion("0.1.168")
        XCTAssertEqual(paren, plain)
        XCTAssertEqual(plus, plain)
        XCTAssertEqual(paren?.description, "0.1.168")
        XCTAssertEqual(SemanticVersion("0.1.200")?.displayString, "0.1.2")
        XCTAssertEqual(SemanticVersion("0.1.256")?.displayString, "0.1.256")
        XCTAssertEqual(SemanticVersion("0.1.168")?.displayString, "0.1.168")
        XCTAssertEqual(SemanticVersion("0.1.0")?.displayString, "0.1.0")
        XCTAssertGreaterThan(SemanticVersion("0.1.200")!, SemanticVersion("0.1.168")!)
        XCTAssertNil(SemanticVersion("v0.1.168()"))
        XCTAssertNil(SemanticVersion("v0.1.168+"))
    }

    func testSemanticVersionRejectsInvalidStrings() {
        for invalid in ["", "0.1", "01.2.3", "abc"] {
            XCTAssertNil(SemanticVersion(invalid), "Expected \(invalid.debugDescription) to be rejected")
        }
    }

    // MARK: - SemanticVersion comparison

    func testSemanticVersionComparesCoreComponentsNumerically() {
        let newer = SemanticVersion("1.10.0")
        let older = SemanticVersion("1.2.0")
        XCTAssertNotNil(newer)
        XCTAssertNotNil(older)
        guard let newer, let older else { return }
        XCTAssertGreaterThan(newer, older)
        XCTAssertLessThan(older, newer)
        XCTAssertFalse(newer < older)
        XCTAssertEqual(SemanticVersion("v1.10.0"), SemanticVersion("1.10.0"))
    }

    func testSemanticVersionPrereleaseSortsBeforeRelease() {
        let beta = SemanticVersion("0.2.0-beta.1")
        let release = SemanticVersion("0.2.0")
        XCTAssertNotNil(beta)
        XCTAssertNotNil(release)
        guard let beta, let release else { return }
        XCTAssertLessThan(beta, release)
        XCTAssertGreaterThan(release, beta)
        XCTAssertEqual(beta.description, "0.2.0-beta.1")
    }

    func testSemanticVersionComparesNumericPrereleaseIdentifiersByValue() {
        let alpha2 = SemanticVersion("0.2.0-alpha.2")
        let alpha10 = SemanticVersion("0.2.0-alpha.10")
        XCTAssertNotNil(alpha2)
        XCTAssertNotNil(alpha10)
        guard let alpha2, let alpha10 else { return }
        XCTAssertLessThan(alpha2, alpha10)
        XCTAssertFalse(alpha10 < alpha2)
        // Both still rank below the matching stable release.
        XCTAssertLessThan(alpha10, SemanticVersion("0.2.0")!)
    }

    // MARK: - parseReleaseJSON

    func testParseReleaseJSONReturnsExpectedReleaseInfo() throws {
        let data = try makeReleaseJSON()
        let info = try XCTUnwrap(GitHubReleaseUpdater.parseReleaseJSON(data))

        XCTAssertEqual(info.tagName, "v0.2.0")
        XCTAssertEqual(info.version, SemanticVersion("v0.2.0")!)
        XCTAssertEqual(info.version.description, "0.2.0")
        XCTAssertEqual(info.name, "SereinBar v0.2.0")
        XCTAssertEqual(info.body, "Release notes for v0.2.0")
        XCTAssertEqual(info.htmlURL.absoluteString, releasePage)
        XCTAssertEqual(info.assetName, "SereinBar-macos-arm64.zip")
        XCTAssertEqual(info.assetDownloadURL.absoluteString, zipURL)
        XCTAssertEqual(info.checksumDownloadURL?.absoluteString, sumsURL)
    }

    func testParseReleaseJSONFallsBackToAnySereinBarZipAsset() throws {
        let assets = [
            ["name": "SHA256SUMS.txt", "browser_download_url": "https://example.com/SHA256SUMS.txt"],
            ["name": "SereinBar-0.2.0-macos-arm64.zip", "browser_download_url": "https://example.com/SereinBar-0.2.0-macos-arm64.zip"],
        ]
        let data = try makeReleaseJSON(assets: assets)
        let info = try XCTUnwrap(GitHubReleaseUpdater.parseReleaseJSON(data))

        XCTAssertEqual(info.assetName, "SereinBar-0.2.0-macos-arm64.zip")
        XCTAssertEqual(info.assetDownloadURL.absoluteString, "https://example.com/SereinBar-0.2.0-macos-arm64.zip")
        XCTAssertEqual(info.checksumDownloadURL?.absoluteString, "https://example.com/SHA256SUMS.txt")
    }

    func testParseReleaseJSONPrefersExactAssetNameWhenBothArePresent() throws {
        let assets = [
            ["name": "SereinBar-x86_64.zip", "browser_download_url": "https://example.com/SereinBar-x86_64.zip"],
            ["name": "SereinBar-macos-arm64.zip", "browser_download_url": "https://example.com/SereinBar-macos-arm64.zip"],
        ]
        let data = try makeReleaseJSON(assets: assets)
        let info = try XCTUnwrap(GitHubReleaseUpdater.parseReleaseJSON(data))
        XCTAssertEqual(info.assetName, "SereinBar-macos-arm64.zip")
        XCTAssertEqual(info.assetDownloadURL.absoluteString, "https://example.com/SereinBar-macos-arm64.zip")
        XCTAssertNil(info.checksumDownloadURL)
    }

    func testParseReleaseJSONReturnsNilForDraftPrereleaseOrPrereleaseTag() throws {
        XCTAssertNil(try GitHubReleaseUpdater.parseReleaseJSON(makeReleaseJSON(draft: true)))
        XCTAssertNil(try GitHubReleaseUpdater.parseReleaseJSON(makeReleaseJSON(prerelease: true)))
        XCTAssertNil(try GitHubReleaseUpdater.parseReleaseJSON(makeReleaseJSON(tag: "v0.2.0-rc.1")))
    }

    func testParseReleaseJSONReturnsNilWithoutUsableZipAsset() throws {
        let onlySums = [
            ["name": "SHA256SUMS.txt", "browser_download_url": "https://example.com/SHA256SUMS.txt"],
        ]
        XCTAssertNil(try GitHubReleaseUpdater.parseReleaseJSON(makeReleaseJSON(assets: onlySums)))

        let unrelatedZip = [
            ["name": "OtherTool.zip", "browser_download_url": "https://example.com/OtherTool.zip"],
            ["name": "SereinBar-macos-arm64.dmg", "browser_download_url": "https://example.com/SereinBar-macos-arm64.dmg"],
        ]
        XCTAssertNil(try GitHubReleaseUpdater.parseReleaseJSON(makeReleaseJSON(assets: unrelatedZip)))

        let emptyAssets: [[String: String]] = []
        XCTAssertNil(try GitHubReleaseUpdater.parseReleaseJSON(makeReleaseJSON(assets: emptyAssets)))
    }

    // MARK: - parseExpectedSHA256

    func testParseExpectedSHA256MatchesTextAndBinaryFormats() {
        let hash = Self.abcSHA256
        let asset = "SereinBar-macos-arm64.zip"

        let textMode = "\(hash)  \(asset)\n"
        XCTAssertEqual(GitHubReleaseUpdater.parseExpectedSHA256(from: textMode, assetName: asset), hash)

        let binaryMode = "\(hash) *\(asset)\n"
        XCTAssertEqual(GitHubReleaseUpdater.parseExpectedSHA256(from: binaryMode, assetName: asset), hash)
    }

    func testParseExpectedSHA256FindsEntryAmongOthersAndNormalizesCase() {
        let hash = Self.abcSHA256
        let asset = "SereinBar-macos-arm64.zip"
        let text = """
        \(Self.emptySHA256)  SomeOtherFile.zip
        \(hash.uppercased())  \(asset)
        """

        XCTAssertEqual(GitHubReleaseUpdater.parseExpectedSHA256(from: text, assetName: asset), hash)
    }

    func testParseExpectedSHA256RejectsWrongFilenameOrMalformedHash() {
        let hash = Self.abcSHA256
        let asset = "SereinBar-macos-arm64.zip"

        XCTAssertNil(GitHubReleaseUpdater.parseExpectedSHA256(from: "\(hash)  OtherFile.zip\n", assetName: asset))
        XCTAssertNil(GitHubReleaseUpdater.parseExpectedSHA256(from: "\(hash)  \(asset).sig\n", assetName: asset))
        XCTAssertNil(GitHubReleaseUpdater.parseExpectedSHA256(from: "\(hash.prefix(63))  \(asset)\n", assetName: asset))
        XCTAssertNil(GitHubReleaseUpdater.parseExpectedSHA256(from: "\(String(repeating: "g", count: 64))  \(asset)\n", assetName: asset))
        XCTAssertNil(GitHubReleaseUpdater.parseExpectedSHA256(from: "\(hash)  \(asset)\n", assetName: "Other.zip"))
        XCTAssertNil(GitHubReleaseUpdater.parseExpectedSHA256(from: "", assetName: asset))
    }

    // MARK: - sha256Hex(ofFile:)

    func testSHA256HexMatchesKnownDigestsForTemporaryFile() throws {
        let file = FileManager.default.temporaryDirectory
            .appending(path: "serein-updater-sha256-\(UUID().uuidString).bin")
        defer { try? FileManager.default.removeItem(at: file) }

        try Data("abc".utf8).write(to: file)
        XCTAssertEqual(try GitHubReleaseUpdater.sha256Hex(ofFile: file), Self.abcSHA256)

        try Data().write(to: file)
        XCTAssertEqual(try GitHubReleaseUpdater.sha256Hex(ofFile: file), Self.emptySHA256)
    }

    // MARK: - AppState update flow

    @MainActor
    private func makeState(updater: MockReleaseUpdater) -> AppState {
        AppState(updater: updater, enableBackgroundUpdateCheck: false)
    }

    @MainActor
    private func waitForPhaseToSettle(_ state: AppState, timeout: TimeInterval = 5) async {
        let deadline = Date().addingTimeInterval(timeout)
        while case .checking = state.updatePhase, Date() < deadline {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }

    @MainActor
    func testManualCheckTransitionsToAvailableWhenReleaseExists() async {
        let release = sampleRelease()
        let updater = MockReleaseUpdater(outcome: .release(release))
        let state = makeState(updater: updater)
        XCTAssertEqual(state.updatePhase, .idle)

        state.checkForUpdates(manual: true)
        XCTAssertEqual(state.updatePhase, .checking)
        await waitForPhaseToSettle(state)

        XCTAssertEqual(state.updatePhase, .available(release))
        let checkCount = await updater.checkCount
        XCTAssertEqual(checkCount, 1)
    }

    @MainActor
    func testManualCheckTransitionsToUpToDateWhenNoNewerReleaseExists() async {
        let updater = MockReleaseUpdater(outcome: .upToDate)
        let state = makeState(updater: updater)

        state.checkForUpdates(manual: true)
        XCTAssertEqual(state.updatePhase, .checking)
        await waitForPhaseToSettle(state)

        guard case .upToDate(let currentVersion, _) = state.updatePhase else {
            return XCTFail("Expected .upToDate, got \(state.updatePhase)")
        }
        XCTAssertEqual(currentVersion, "0.1.0")
    }

    @MainActor
    func testManualCheckTransitionsToFailedWhenCheckThrows() async {
        let updater = MockReleaseUpdater(outcome: .failure("Mock check failure"))
        let state = makeState(updater: updater)

        state.checkForUpdates(manual: true)
        await waitForPhaseToSettle(state)

        guard case .failed(let message) = state.updatePhase else {
            return XCTFail("Expected .failed, got \(state.updatePhase)")
        }
        XCTAssertEqual(message, "Mock check failure")
    }

    @MainActor
    func testBackgroundCheckFailurePreservesIdlePhaseSilently() async {
        let updater = MockReleaseUpdater(outcome: .failure("network down"))
        let state = makeState(updater: updater)
        XCTAssertEqual(state.updatePhase, .idle)

        state.checkForUpdates(manual: false)
        XCTAssertEqual(state.updatePhase, .checking)
        await waitForPhaseToSettle(state)

        XCTAssertEqual(state.updatePhase, .idle)
        let checkCount = await updater.checkCount
        XCTAssertEqual(checkCount, 1)
    }

    @MainActor
    func testBackgroundCheckFailurePreservesUpToDatePhaseSilently() async {
        let updater = MockReleaseUpdater(outcome: .upToDate)
        let state = makeState(updater: updater)

        state.checkForUpdates(manual: true)
        await waitForPhaseToSettle(state)
        let priorPhase = state.updatePhase
        guard case .upToDate = priorPhase else {
            return XCTFail("Expected .upToDate before background check, got \(priorPhase)")
        }

        await updater.setOutcome(.failure("network down"))
        state.checkForUpdates(manual: false)
        XCTAssertEqual(state.updatePhase, .checking)
        await waitForPhaseToSettle(state)

        XCTAssertEqual(state.updatePhase, priorPhase)
    }
}

// MARK: - Mocks

private struct StubUpdateError: LocalizedError {
    let errorDescription: String?

    init(_ message: String) {
        errorDescription = message
    }
}

private actor MockReleaseUpdater: ReleaseUpdating {
    enum Outcome: Sendable {
        case release(GitHubReleaseInfo)
        case upToDate
        case failure(String)
    }

    let currentVersionString = "0.1.0"
    let releasesPageURL = URL(string: "https://example.com/releases")!

    private var outcome: Outcome
    private(set) var checkCount = 0

    init(outcome: Outcome) {
        self.outcome = outcome
    }

    func setOutcome(_ newOutcome: Outcome) {
        outcome = newOutcome
    }

    func checkLatestRelease() async throws -> GitHubReleaseInfo? {
        checkCount += 1
        switch outcome {
        case .release(let info):
            return info
        case .upToDate:
            return nil
        case .failure(let message):
            throw StubUpdateError(message)
        }
    }

    func downloadAndInstall(
        _ release: GitHubReleaseInfo,
        onPhase: @MainActor @Sendable (UpdatePhase) -> Void
    ) async throws -> InstallOutcome {
        throw StubUpdateError("downloadAndInstall is not exercised by these tests")
    }
}
