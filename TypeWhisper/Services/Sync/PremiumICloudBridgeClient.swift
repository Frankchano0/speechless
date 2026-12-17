import Foundation

struct PremiumICloudBridgeReport: Codable, Equatable, Sendable {
    let uploaded: Int
    let downloaded: Int
    let deleted: Int

    init(uploaded: Int = 0, downloaded: Int = 0, deleted: Int = 0) {
        self.uploaded = uploaded
        self.downloaded = downloaded
        self.deleted = deleted
    }
}

enum PremiumICloudBridgeError: LocalizedError {
    case serviceUnavailable

    var errorDescription: String? {
        "Cloud sync is unavailable in this build."
    }
}

protocol PremiumICloudBridging: Sendable {
    var isAvailable: Bool { get }
    var localFolderURL: URL? { get }
    func synchronize() async throws -> PremiumICloudBridgeReport
    func deleteRemotePackage() async throws
    func removeDevice(_ deviceID: String) async throws
}

struct NoopPremiumICloudBridge: PremiumICloudBridging {
    let isAvailable = false
    let localFolderURL: URL? = nil

    func synchronize() async throws -> PremiumICloudBridgeReport {
        throw PremiumICloudBridgeError.serviceUnavailable
    }

    func deleteRemotePackage() async throws {
        throw PremiumICloudBridgeError.serviceUnavailable
    }

    func removeDevice(_ deviceID: String) async throws {
        throw PremiumICloudBridgeError.serviceUnavailable
    }
}

enum PremiumICloudBridgeFactory {
    static func makeDefault() -> any PremiumICloudBridging {
        NoopPremiumICloudBridge()
    }
}

final class PremiumICloudBridgeClient: PremiumICloudBridging, @unchecked Sendable {
    let isAvailable = false
    let localFolderURL: URL? = nil

    func synchronize() async throws -> PremiumICloudBridgeReport {
        throw PremiumICloudBridgeError.serviceUnavailable
    }

    func deleteRemotePackage() async throws {
        throw PremiumICloudBridgeError.serviceUnavailable
    }

    func removeDevice(_ deviceID: String) async throws {
        throw PremiumICloudBridgeError.serviceUnavailable
    }
}
