import AppKit
import Combine
import CryptoKit
import Foundation

@MainActor
final class SpeechlessUpdater: ObservableObject {
    static let shared = SpeechlessUpdater()

    struct UpdateInfo: Equatable, Sendable {
        let version: String
        let tagName: String
        let releaseTitle: String
        let notes: String
        let releasePageURL: URL
        let assetURL: URL
        let assetName: String
        let checksumURL: URL
    }

    enum State: Equatable {
        case idle
        case checking
        case upToDate(current: String, latest: String)
        case available(UpdateInfo)
        case downloading(UpdateInfo)
        case verifying(UpdateInfo)
        case installing(UpdateInfo)
        case restarting(UpdateInfo)
        case failed(String)
    }

    @Published private(set) var state: State = .idle

    private static let releasesAPI = URL(string: "https://api.github.com/repos/Frankchano0/speechless/releases/latest")!
    private static let assetPrefix = "https://github.com/Frankchano0/speechless/releases/download/"
    private var task: Task<Void, Never>?

    var isBusy: Bool {
        switch state {
        case .checking, .downloading, .verifying, .installing, .restarting:
            return true
        case .idle, .upToDate, .available, .failed:
            return false
        }
    }

    var currentVersion: String {
        Self.currentAppVersion()
    }

    init() {
        Self.removeStaleBackups()
    }

    func checkForUpdates() {
        guard !isBusy else { return }
        task?.cancel()
        state = .checking
        task = Task { [weak self] in
            await self?.performCheck()
        }
    }

    func downloadAndInstall() {
        guard case .available(let info) = state, !isBusy else { return }
        state = .downloading(info)
        task?.cancel()
        task = Task { [weak self] in
            await self?.performInstall(info)
        }
    }

    private func performCheck() async {
        do {
            let release = try await fetchLatestRelease()
            let current = currentVersion
            let latest = Self.normalizedVersion(release.tagName)
            guard Self.compareVersions(latest, current) == .orderedDescending else {
                state = .upToDate(current: current, latest: latest)
                return
            }
            state = .available(try makeUpdateInfo(release: release, version: latest))
        } catch {
            if error is CancellationError { return }
            state = .failed(error.localizedDescription)
        }
    }

    private func performInstall(_ info: UpdateInfo) async {
        let fileManager = FileManager.default
        let workDirectory = fileManager.temporaryDirectory
            .appendingPathComponent("SpeechlessUpdate-\(UUID().uuidString)", isDirectory: true)
        let downloadURL = workDirectory.appendingPathComponent("download.dmg")
        let mountDirectory = workDirectory.appendingPathComponent("Mount", isDirectory: true)
        let installedURL = Bundle.main.bundleURL.standardizedFileURL
        let parentURL = installedURL.deletingLastPathComponent()
        var stagingURL: URL?
        var isMounted = false

        defer {
            if isMounted {
                _ = try? Self.runProcess("/usr/bin/hdiutil", ["detach", mountDirectory.path, "-force"])
            }
            if let stagingURL, fileManager.fileExists(atPath: stagingURL.path) {
                try? fileManager.removeItem(at: stagingURL)
            }
            try? fileManager.removeItem(at: workDirectory)
        }

        do {
            guard installedURL.pathExtension.lowercased() == "app" else {
                throw SpeechlessUpdateError.installLocation
            }
            if installedURL.path.contains("/AppTranslocation/") || installedURL.path.hasPrefix("/Volumes/") {
                throw SpeechlessUpdateError.moveToApplications
            }
            guard fileManager.isWritableFile(atPath: parentURL.path) else {
                throw SpeechlessUpdateError.moveToApplications
            }
            guard let currentBundleID = Bundle.main.bundleIdentifier else {
                throw SpeechlessUpdateError.installLocation
            }

            try fileManager.createDirectory(at: workDirectory, withIntermediateDirectories: true)
            state = .downloading(info)
            try await Self.download(info.assetURL, to: downloadURL)

            state = .verifying(info)
            let (checksumData, checksumResponse) = try await URLSession.shared.data(from: info.checksumURL)
            try Self.requireSuccess(checksumResponse)
            guard let checksumText = String(data: checksumData, encoding: .utf8) else {
                throw SpeechlessUpdateError.invalidChecksum
            }
            let expected = try Self.expectedSHA256(from: checksumText, filename: info.assetName)
            let actual = try Self.sha256Hex(of: downloadURL)
            guard actual.lowercased() == expected.lowercased() else {
                throw SpeechlessUpdateError.checksumMismatch
            }

            try fileManager.createDirectory(at: mountDirectory, withIntermediateDirectories: true)
            _ = try Self.runProcess(
                "/usr/bin/hdiutil",
                ["attach", "-nobrowse", "-readonly", "-mountpoint", mountDirectory.path, downloadURL.path]
            )
            isMounted = true

            let mountedApps = try fileManager.contentsOfDirectory(
                at: mountDirectory,
                includingPropertiesForKeys: nil
            ).filter { $0.pathExtension.lowercased() == "app" }
            guard let sourceApp = mountedApps.first(where: { $0.lastPathComponent == "Speechless.app" }) ?? mountedApps.first else {
                throw SpeechlessUpdateError.appNotFoundInDMG
            }
            guard let sourceBundle = Bundle(url: sourceApp),
                  sourceBundle.bundleIdentifier == currentBundleID,
                  sourceBundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String == info.version else {
                throw SpeechlessUpdateError.unexpectedApp
            }

            state = .installing(info)
            let candidateURL = parentURL.appendingPathComponent(
                ".SpeechlessUpdate-\(UUID().uuidString).app",
                isDirectory: true
            )
            stagingURL = candidateURL
            _ = try Self.runProcess(
                "/usr/bin/ditto",
                ["--norsrc", "--noextattr", sourceApp.path, candidateURL.path]
            )
            _ = try Self.runProcess(
                "/usr/bin/codesign",
                ["--verify", "--deep", "--strict", "--verbose=2", candidateURL.path]
            )

            let backupURL = parentURL.appendingPathComponent(
                ".SpeechlessBackup-\(UUID().uuidString).app",
                isDirectory: true
            )
            try fileManager.moveItem(at: installedURL, to: backupURL)
            do {
                try fileManager.moveItem(at: candidateURL, to: installedURL)
                stagingURL = nil
            } catch {
                try? fileManager.moveItem(at: backupURL, to: installedURL)
                throw error
            }

            if isMounted {
                _ = try? Self.runProcess("/usr/bin/hdiutil", ["detach", mountDirectory.path, "-force"])
                isMounted = false
            }
            try? fileManager.removeItem(at: workDirectory)

            state = .restarting(info)
            do {
                _ = try Self.runProcess("/usr/bin/open", ["-n", installedURL.path])
            } catch {
                if fileManager.fileExists(atPath: installedURL.path) {
                    try? fileManager.removeItem(at: installedURL)
                }
                if fileManager.fileExists(atPath: backupURL.path) {
                    try? fileManager.moveItem(at: backupURL, to: installedURL)
                }
                throw error
            }
            NSApp.terminate(nil)
        } catch {
            if error is CancellationError { return }
            state = .failed(error.localizedDescription)
        }
    }

    private func fetchLatestRelease() async throws -> GitHubRelease {
        var request = URLRequest(url: Self.releasesAPI, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("SpeechlessUpdater", forHTTPHeaderField: "User-Agent")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        let (data, response) = try await URLSession.shared.data(for: request)
        try Self.requireSuccess(response)
        return try JSONDecoder().decode(GitHubRelease.self, from: data)
    }

    private func makeUpdateInfo(release: GitHubRelease, version: String) throws -> UpdateInfo {
        guard let dmg = release.assets.first(where: { $0.name.lowercased().hasSuffix(".dmg") }),
              let assetURL = URL(string: dmg.browserDownloadURL),
              assetURL.absoluteString.hasPrefix(Self.assetPrefix) else {
            throw SpeechlessUpdateError.noDMGAsset
        }
        guard let checksum = release.assets.first(where: {
            let name = $0.name.lowercased()
            return name.contains("sha256") || name.contains("checksum")
        }),
              let checksumURL = URL(string: checksum.browserDownloadURL),
              checksumURL.absoluteString.hasPrefix(Self.assetPrefix) else {
            throw SpeechlessUpdateError.noChecksumAsset
        }
        guard let pageURL = URL(string: release.htmlURL) else {
            throw SpeechlessUpdateError.invalidReleaseURL
        }
        return UpdateInfo(
            version: version,
            tagName: release.tagName,
            releaseTitle: release.name ?? release.tagName,
            notes: release.body ?? "",
            releasePageURL: pageURL,
            assetURL: assetURL,
            assetName: dmg.name,
            checksumURL: checksumURL
        )
    }

    private static func download(_ url: URL, to destination: URL) async throws {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 180)
        request.setValue("SpeechlessUpdater", forHTTPHeaderField: "User-Agent")
        let (temporaryURL, response) = try await URLSession.shared.download(for: request)
        try requireSuccess(response)
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: destination.path) {
            try fileManager.removeItem(at: destination)
        }
        try fileManager.moveItem(at: temporaryURL, to: destination)
    }

    private static func requireSuccess(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw SpeechlessUpdateError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw SpeechlessUpdateError.httpStatus(http.statusCode)
        }
    }

    private static func currentAppVersion() -> String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    }

    static func normalizedVersion(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("v") || value.hasPrefix("V") {
            value.removeFirst()
        }
        if let suffix = value.firstIndex(where: { $0 == "-" || $0 == "+" }) {
            value = String(value[..<suffix])
        }
        return value
    }

    static func compareVersions(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let left = versionComponents(lhs)
        let right = versionComponents(rhs)
        for index in 0..<max(left.count, right.count) {
            let l = index < left.count ? left[index] : 0
            let r = index < right.count ? right[index] : 0
            if l < r { return .orderedAscending }
            if l > r { return .orderedDescending }
        }
        return .orderedSame
    }

    private static func versionComponents(_ raw: String) -> [Int] {
        normalizedVersion(raw).split(separator: ".").map { component in
            Int(component.prefix { $0.isNumber }) ?? 0
        }
    }

    private static func expectedSHA256(from text: String, filename: String) throws -> String {
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let parts = line.split(maxSplits: 1, whereSeparator: { $0 == " " || $0 == "\t" })
                .map(String.init)
            guard parts.count == 2 else { continue }
            let hash = parts[0]
            var name = parts[1].trimmingCharacters(in: .whitespaces)
            if name.hasPrefix("*") { name.removeFirst() }
            if name == filename, hash.count == 64, hash.allSatisfy({ $0.isHexDigit }) {
                return hash
            }
        }
        throw SpeechlessUpdateError.invalidChecksum
    }

    private static func sha256Hex(of url: URL) throws -> String {
        var hasher = SHA256()
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        while true {
            let data = try handle.read(upToCount: 1024 * 1024) ?? Data()
            if data.isEmpty { break }
            hasher.update(data: data)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func runProcess(_ executable: String, _ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw SpeechlessUpdateError.commandFailed(executable, process.terminationStatus, output)
        }
        return output
    }

    private static func removeStaleBackups() {
        let appURL = Bundle.main.bundleURL.standardizedFileURL
        guard appURL.pathExtension.lowercased() == "app" else { return }
        let parentURL = appURL.deletingLastPathComponent()
        let fileManager = FileManager.default
        guard let items = try? fileManager.contentsOfDirectory(at: parentURL, includingPropertiesForKeys: nil) else {
            return
        }
        for item in items where item.lastPathComponent.hasPrefix(".SpeechlessBackup-")
            && item.pathExtension.lowercased() == "app" {
            try? fileManager.removeItem(at: item)
        }
    }
}

private struct GitHubRelease: Decodable {
    struct Asset: Decodable {
        let name: String
        let browserDownloadURL: String

        enum CodingKeys: String, CodingKey {
            case name
            case browserDownloadURL = "browser_download_url"
        }
    }

    let tagName: String
    let name: String?
    let body: String?
    let htmlURL: String
    let assets: [Asset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlURL = "html_url"
        case assets
    }
}

private enum SpeechlessUpdateError: LocalizedError {
    case invalidResponse
    case httpStatus(Int)
    case noDMGAsset
    case noChecksumAsset
    case invalidReleaseURL
    case invalidChecksum
    case checksumMismatch
    case installLocation
    case moveToApplications
    case appNotFoundInDMG
    case unexpectedApp
    case commandFailed(String, Int32, String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "GitHub 返回了无法识别的响应。"
        case .httpStatus(let code):
            return "GitHub 请求失败（HTTP \(code)）。"
        case .noDMGAsset:
            return "最新 Release 中没有可用的 Speechless DMG 安装包。"
        case .noChecksumAsset:
            return "最新 Release 缺少 SHA-256 校验文件，已停止自动更新。"
        case .invalidReleaseURL:
            return "Release 页面地址无效。"
        case .invalidChecksum:
            return "SHA-256 校验文件格式无效。"
        case .checksumMismatch:
            return "下载的 DMG 与 SHA-256 校验值不一致，已停止安装。"
        case .installLocation:
            return "当前应用不在可更新的 .app 位置。"
        case .moveToApplications:
            return "请先将 Speechless.app 拖到「应用程序」文件夹，再使用应用内更新。"
        case .appNotFoundInDMG:
            return "DMG 中没有找到 Speechless.app。"
        case .unexpectedApp:
            return "更新包的应用标识或版本不匹配，已停止安装。"
        case .commandFailed(let executable, let code, let output):
            let detail = output.trimmingCharacters(in: .whitespacesAndNewlines)
            return detail.isEmpty
                ? "命令 \((executable as NSString).lastPathComponent) 失败（\(code)）。"
                : "命令 \((executable as NSString).lastPathComponent) 失败（\(code)）：\(detail)"
        }
    }
}
