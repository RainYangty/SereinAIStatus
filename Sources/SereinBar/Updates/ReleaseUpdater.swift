import AppKit
import CryptoKit
import Foundation

public struct SemanticVersion: Comparable, Equatable, Sendable, CustomStringConvertible {
    private let core: [String]
    let prerelease: [String]

    public init?(_ value: String) {
        var version = value.hasPrefix("v") ? String(value.dropFirst()) : value
        if let open = version.firstIndex(of: "("), version.hasSuffix(")") {
            let build = version[version.index(after: open)..<version.index(before: version.endIndex)]
            guard !build.isEmpty, build.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "." || $0 == "_" || $0 == "-") }) else {
                return nil
            }
            version = String(version[..<open])
        } else if let plus = version.firstIndex(of: "+") {
            let build = version[version.index(after: plus)...]
            guard !build.isEmpty, build.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "." || $0 == "-") }) else {
                return nil
            }
            version = String(version[..<plus])
        }
        let parts = version.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        core = parts[0].components(separatedBy: ".")
        prerelease = parts.count == 2 ? parts[1].components(separatedBy: ".") : []
        func validNumber(_ text: String) -> Bool {
            !text.isEmpty && (text == "0" || !text.hasPrefix("0")) && text.allSatisfy(\.isNumber)
        }
        guard version.allSatisfy(\.isASCII), core.count == 3, core.allSatisfy(validNumber),
              prerelease.allSatisfy({ part in
                  part.allSatisfy(\.isNumber) ? validNumber(part) :
                      part.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" }
              }) else { return nil }
    }

    public var description: String {
        core.joined(separator: ".") + (prerelease.isEmpty ? "" : "-" + prerelease.joined(separator: "."))
    }

    /// Compact display version: `0.1.200` displays as `0.1.2`, while `0.1.256` / `0.1.168` keep all digits.
    public var displayString: String {
        var displayCore = core
        if let patch = Int(core[2]), patch >= 100, patch % 100 == 0 {
            displayCore[2] = String(patch / 100)
        }
        return displayCore.joined(separator: ".") + (prerelease.isEmpty ? "" : "-" + prerelease.joined(separator: "."))
    }

    public static func displayVersion(from raw: String) -> String {
        SemanticVersion(raw)?.displayString ?? raw
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        func precedes(_ left: String, _ right: String) -> Bool {
            let numeric = left.allSatisfy(\.isNumber)
            if numeric != right.allSatisfy(\.isNumber) { return numeric }
            if numeric && left.count != right.count { return left.count < right.count }
            return left < right
        }
        if lhs.core != rhs.core { return lhs.core.lexicographicallyPrecedes(rhs.core, by: precedes) }
        if lhs.prerelease.isEmpty != rhs.prerelease.isEmpty { return rhs.prerelease.isEmpty }
        return lhs.prerelease.lexicographicallyPrecedes(rhs.prerelease, by: precedes)
    }
}

public struct GitHubReleaseInfo: Equatable, Sendable {
    public let tagName: String
    public let version: SemanticVersion
    public let name: String
    public let body: String
    public let htmlURL: URL
    public let assetName: String
    public let assetDownloadURL: URL
    public let checksumDownloadURL: URL?

    public var displayTagName: String {
        let prefix = tagName.hasPrefix("v") ? "v" : ""
        let suffix: String
        if let open = tagName.firstIndex(of: "("), tagName.hasSuffix(")") {
            suffix = String(tagName[open...])
        } else if let plus = tagName.firstIndex(of: "+") {
            suffix = String(tagName[plus...])
        } else {
            suffix = ""
        }
        return "\(prefix)\(version.displayString)\(suffix)"
    }
}

public enum UpdatePhase: Equatable, Sendable {
    case idle
    case checking
    case upToDate(currentVersion: String, checkedAt: Date)
    case available(GitHubReleaseInfo)
    case downloading(GitHubReleaseInfo)
    case verifying(GitHubReleaseInfo)
    case installing(GitHubReleaseInfo)
    case readyToRelaunch(GitHubReleaseInfo)
    case manualInstallRequired(GitHubReleaseInfo, message: String)
    case failed(String)

    var isBusy: Bool {
        switch self {
        case .checking, .downloading, .verifying, .installing, .readyToRelaunch: true
        default: false
        }
    }
}

public enum InstallOutcome: Equatable, Sendable {
    case relaunching
    case revealedInFinder(URL)
}

public protocol ReleaseUpdating: Sendable {
    var currentVersionString: String { get }
    var releasesPageURL: URL { get }
    func checkLatestRelease() async throws -> GitHubReleaseInfo?
    func downloadAndInstall(_ release: GitHubReleaseInfo,
                            onPhase: @MainActor @Sendable (UpdatePhase) -> Void) async throws -> InstallOutcome
}

private struct UpdateError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

public final class GitHubReleaseUpdater: ReleaseUpdating, @unchecked Sendable {
    public let currentVersionString = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
    public let releasesPageURL = URL(string: "https://github.com/RainYangty/SereinBar/releases")!
    private let latestURL = URL(string: "https://api.github.com/repos/RainYangty/SereinBar/releases/latest")!

    public init() {}

    public func checkLatestRelease() async throws -> GitHubReleaseInfo? {
        var request = URLRequest(url: latestURL)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("SereinBar/\(currentVersionString)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        if (response as? HTTPURLResponse)?.statusCode == 404 { return nil }
        try validate(response)
        guard let current = SemanticVersion(currentVersionString) else { throw UpdateError("无法识别当前版本") }
        guard let release = try Self.parseReleaseJSON(data), release.version > current else { return nil }
        return release
    }

    private func validate(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
    }

    public static func parseReleaseJSON(_ data: Data) throws -> GitHubReleaseInfo? {
        struct Release: Decodable {
            struct Asset: Decodable {
                let name: String
                let browserDownloadUrl: URL
            }
            let draft, prerelease: Bool
            let tagName, name, body: String?
            let htmlUrl: URL?
            let assets: [Asset]?
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let release = try decoder.decode(Release.self, from: data)
        guard !release.draft, !release.prerelease, let tag = release.tagName,
              let version = SemanticVersion(tag), version.prerelease.isEmpty,
              let page = release.htmlUrl, let assets = release.assets,
              let zip = assets.first(where: { $0.name == "SereinBar-macos-arm64.zip" })
                ?? assets.first(where: { $0.name.contains("SereinBar") && $0.name.hasSuffix(".zip") })
        else { return nil }
        return GitHubReleaseInfo(
            tagName: tag, version: version, name: release.name ?? tag, body: release.body ?? "",
            htmlURL: page, assetName: zip.name, assetDownloadURL: zip.browserDownloadUrl,
            checksumDownloadURL: assets.first { $0.name == "SHA256SUMS.txt" }?.browserDownloadUrl
        )
    }

    public static func parseExpectedSHA256(from checksumText: String, assetName: String) -> String? {
        for line in checksumText.split(whereSeparator: \.isNewline) {
            let fields = line.split(maxSplits: 1, whereSeparator: \.isWhitespace)
            guard fields.count == 2, fields[0].count == 64, fields[0].allSatisfy(\.isHexDigit) else { continue }
            let file = fields[1].trimmingCharacters(in: .whitespaces)
            if file == assetName || file == "*\(assetName)" { return fields[0].lowercased() }
        }
        return nil
    }

    public static func sha256Hex(ofFile url: URL) throws -> String {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var hash = SHA256()
        while let chunk = try file.read(upToCount: 1 << 20), !chunk.isEmpty { hash.update(data: chunk) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    public func downloadAndInstall(
        _ release: GitHubReleaseInfo, onPhase: @MainActor @Sendable (UpdatePhase) -> Void
    ) async throws -> InstallOutcome {
        let files = FileManager.default
        let temp = files.temporaryDirectory.appending(path: UUID().uuidString)
        try files.createDirectory(at: temp, withIntermediateDirectories: false)
        var keepFiles = false
        defer { if !keepFiles { try? files.removeItem(at: temp) } }

        await onPhase(.downloading(release))
        let (download, response) = try await URLSession.shared.download(from: release.assetDownloadURL)
        try validate(response)
        let zip = temp.appending(path: "update.zip")
        try files.moveItem(at: download, to: zip)
        await onPhase(.verifying(release))
        if let url = release.checksumDownloadURL {
            let (data, response) = try await URLSession.shared.data(from: url)
            try validate(response)
            guard let expected = Self.parseExpectedSHA256(from: String(decoding: data, as: UTF8.self),
                                                          assetName: release.assetName) else {
                throw UpdateError("未找到 \(release.assetName) 的 SHA-256 校验值")
            }
            guard try Self.sha256Hex(ofFile: zip) == expected else { throw UpdateError("更新包 SHA-256 校验失败") }
        }

        let directory = temp.appending(path: "extracted")
        try run("/usr/bin/ditto", ["-xk", zip.path, directory.path], failure: "更新包解压失败")
        try files.removeItem(at: zip)
        let app = directory.appending(path: "SereinBar.app")
        let expectedAppPath = directory.resolvingSymlinksInPath().appending(path: "SereinBar.app").path
        guard files.fileExists(atPath: app.path), app.resolvingSymlinksInPath().path == expectedAppPath,
              Bundle(url: app)?.bundleIdentifier == "com.serein.bar" else {
            throw UpdateError("更新包中缺少有效的 SereinBar.app")
        }
        try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path], failure: "应用签名验证失败")

        await onPhase(.installing(release))
        let target = Bundle.main.bundleURL
        guard target.pathExtension == "app", files.isWritableFile(atPath: target.deletingLastPathComponent().path) else {
            await MainActor.run { NSWorkspace.shared.activateFileViewerSelecting([app]) }
            keepFiles = true
            return .revealedInFinder(app)
        }
        let script = temp.appending(path: "install.sh")
        try Self.helper.write(to: script, atomically: true, encoding: .utf8)
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/sh")
        helper.arguments = [script.path, String(ProcessInfo.processInfo.processIdentifier), app.path, target.path, temp.path]
        helper.currentDirectoryURL = URL(fileURLWithPath: "/")
        helper.standardInput = FileHandle.nullDevice
        helper.standardOutput = FileHandle.nullDevice
        helper.standardError = FileHandle.nullDevice
        try helper.run()
        keepFiles = true
        return .relaunching
    }

    private func run(_ command: String, _ arguments: [String], failure: String) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: command)
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw UpdateError(failure) }
    }

    private static let helper = """
    set -eu
    PID=$1
    STAGED=$2
    TARGET=$3
    TEMP=$4
    BACKUP="$TARGET.bak"
    trap '/bin/rm -rf "$TEMP"' EXIT
    remaining=15
    while kill -0 "$PID" 2>/dev/null; do
        [ "$remaining" -gt 0 ] || exit 1
        sleep 1
        remaining=$((remaining - 1))
    done
    if [ -e "$BACKUP" ] || [ -L "$BACKUP" ] || ! /bin/mv "$TARGET" "$BACKUP"; then
        /usr/bin/open -n "$TARGET"
        exit 1
    fi
    if ! /bin/mv "$STAGED" "$TARGET"; then
        /bin/mv "$BACKUP" "$TARGET"
    else
        /bin/rm -rf "$BACKUP"
        /usr/bin/xattr -dr com.apple.quarantine "$TARGET" 2>/dev/null || true
    fi
    /usr/bin/open -n "$TARGET"
    """
}
