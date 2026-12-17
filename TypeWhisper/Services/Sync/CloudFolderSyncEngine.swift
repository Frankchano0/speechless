import Foundation

enum CloudFolderSyncProvider: String, Equatable, Sendable {
    case iCloudDrive = "iCloud Drive"
    case oneDrive = "OneDrive"
    case dropbox = "Dropbox"
    case custom = "Custom Folder"

    var displayName: String { rawValue }

    static func detect(folderURL: URL) -> CloudFolderSyncProvider { .custom }
}

struct CloudFolderSyncState: Codable, Equatable, Sendable {
    var deviceId: String
    var knownLocalItemIDs: Set<String>
    var exportedItemVersions: [String: String]
    var appliedOperationIDs: Set<String>
    var lastSyncAt: Date?
    var historyGeneration: String

    init(
        deviceId: String = UUID().uuidString,
        knownLocalItemIDs: Set<String> = [],
        exportedItemVersions: [String: String] = [:],
        appliedOperationIDs: Set<String> = [],
        lastSyncAt: Date? = nil,
        historyGeneration: String = "history-v1"
    ) {
        self.deviceId = deviceId
        self.knownLocalItemIDs = knownLocalItemIDs
        self.exportedItemVersions = exportedItemVersions
        self.appliedOperationIDs = appliedOperationIDs
        self.lastSyncAt = lastSyncAt
        self.historyGeneration = historyGeneration
    }
}

struct CloudFolderSyncResult: Equatable, Sendable {
    let operationsRead: Int
    let operationsWritten: Int
    let mutationsApplied: Int
    let syncedAt: Date
    let diagnostics: [CloudFolderSyncDiagnostic]
    let devices: [CloudFolderSyncDeviceRecord]
    let packageFingerprint: CloudFolderSyncPackageFingerprint?
    let requiresFollowUpSync: Bool
}

struct CloudFolderSyncDiagnostic: Equatable, Sendable {
    enum Kind: String, Sendable {
        case unreadableFile
        case malformedOperation
        case malformedDevice
        case unsupportedSchema
        case audioTransferFailed
    }

    let kind: Kind
    let fileName: String

    var isTransient: Bool {
        kind == .unreadableFile || kind == .audioTransferFailed
    }
}

struct CloudFolderSyncManifest: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let createdBy: String
    let updatedAt: Date
}

struct CloudFolderSyncDeviceRecord: Codable, Equatable, Sendable {
    let deviceId: String
    let historyOriginDeviceID: String?
    let platform: String
    let appVersion: String
    let updatedAt: Date
    let name: String?
    let capabilities: [String]?

    static let speakerTranscriptCapability = "history.transcript.v1"

    var syncsSpeakerTranscripts: Bool {
        capabilities?.contains(Self.speakerTranscriptCapability) == true
    }

    init(
        deviceId: String,
        historyOriginDeviceID: String? = nil,
        platform: String,
        appVersion: String,
        updatedAt: Date,
        name: String? = nil,
        capabilities: [String]? = nil
    ) {
        self.deviceId = deviceId
        self.historyOriginDeviceID = historyOriginDeviceID
        self.platform = platform
        self.appVersion = appVersion
        self.updatedAt = updatedAt
        self.name = name
        self.capabilities = capabilities
    }
}

struct CloudFolderSyncOperation: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case upsert
        case delete
    }

    let schemaVersion: Int
    let operationId: String
    let deviceId: String
    var itemId: String
    let kind: Kind
    let updatedAt: Date
    let deletedAt: Date?
    var dictionary: UserDataSyncDictionaryEntry?
    let snippet: UserDataSyncSnippet?
    let historyPayloadVersion: Int?
    let historyGeneration: String?
    let historyComponent: UserDataSyncHistoryComponent?
    let historyContent: UserDataSyncHistoryContentV1?
    let historyInbox: UserDataSyncHistoryInboxV1?
    let historyAudio: UserDataSyncHistoryAudioV1?
    var historyTranscript: UserDataSyncHistoryTranscriptV1? = nil
    var historySpeakers: UserDataSyncHistorySpeakersV1? = nil
}

enum CloudFolderSyncError: LocalizedError {
    case missingStore
    case notEntitled
    case incompleteMigrationHistory

    var errorDescription: String? {
        switch self {
        case .missingStore:
            return String(localized: "TypeWhisper user data is unavailable.")
        case .notEntitled:
            return String(localized: "Cloud sync is unavailable in this build.")
        case .incompleteMigrationHistory:
            return String(localized: "Previously synced correction files are missing or unreadable.")
        }
    }
}

enum CloudFolderSyncEngine {
    static let speakerCapabilityDeviceLifetime: TimeInterval = 30 * 24 * 60 * 60

    static func packageURL(for folderURL: URL) -> URL {
        folderURL.appendingPathComponent("typewhisper-sync", isDirectory: true)
    }

    static func sync(
        folderURL: URL,
        store: (any UserDataSyncStore)?,
        state: inout CloudFolderSyncState,
        entitlements: PaidEntitlements,
        historyOriginDeviceID: String? = nil,
        now: Date = Date(),
        cache: CloudFolderSyncCache? = nil,
        afterFileIO: (@Sendable () async -> Void)? = nil
    ) async throws -> CloudFolderSyncResult {
        throw CloudFolderSyncError.notEntitled
    }

    static func speakerComponentsCanBeWritten(
        by device: CloudFolderSyncDeviceRecord,
        now: Date = Date()
    ) -> Bool { false }

    static func records(from snapshot: UserDataSyncSnapshot) -> [String: CloudFolderSyncRecord] { [:] }

    static func winningOperations(
        _ operations: [CloudFolderSyncOperation],
        state: CloudFolderSyncState
    ) -> [CloudFolderSyncOperation] { [] }

    static func devices(folderURL: URL) -> [CloudFolderSyncDeviceRecord]? { [] }

    static func readDevices(
        from devicesURL: URL
    ) throws -> (devices: [CloudFolderSyncDeviceRecord], diagnostics: [CloudFolderSyncDiagnostic]) {
        ([], [])
    }

    static func readOperations(
        from directory: URL,
        cache: CloudFolderSyncCache? = nil
    ) throws -> (operations: [CloudFolderSyncOperation], diagnostics: [CloudFolderSyncDiagnostic]) {
        ([], [])
    }

    static func packageFingerprint(folderURL: URL) -> CloudFolderSyncPackageFingerprint? { nil }
}

struct CloudFolderSyncFileStamp: Equatable, Sendable {
    static let resourceKeys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
    let byteCount: Int
    let modificationDate: Date

    init?(_ values: URLResourceValues) {
        guard let modificationDate = values.contentModificationDate else { return nil }
        self.byteCount = values.fileSize ?? 0
        self.modificationDate = modificationDate
    }
}

struct CloudFolderSyncPackageFingerprint: Equatable, Sendable {
    let files: [String: CloudFolderSyncFileStamp?]
    let deviceFileNames: Set<String>
}

final class CloudFolderSyncCache: @unchecked Sendable {
    func operation(atPath path: String, stamp: CloudFolderSyncFileStamp?) -> CloudFolderSyncOperation? { nil }
    func storeOperation(_ operation: CloudFolderSyncOperation, atPath path: String, stamp: CloudFolderSyncFileStamp?) {}
    func retainOperations(atPaths paths: Set<String>) {}
    func digest(atPath path: String) -> String? { nil }
    func digest(
        of url: URL,
        compute: (URL) throws -> (sha256: String, byteCount: Int64)
    ) throws -> (sha256: String, byteCount: Int64) {
        try compute(url)
    }
    func retainDigests(atPaths paths: Set<String>) {}
}

struct CloudFolderSyncRecord: Equatable, Sendable {
    let collection: UserDataSyncCollection
    let itemID: String
    let updatedAt: Date
    let version: String
    var stateKey: String { itemID }
}
