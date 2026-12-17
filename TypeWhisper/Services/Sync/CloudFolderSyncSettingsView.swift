import Combine
import Foundation
import SwiftUI

enum PremiumSyncMode: String, CaseIterable, Identifiable, Sendable {
    case off
    case automaticICloud
    case cloudFolder

    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .off: return String(localized: "premium.window.sync.mode.off")
        case .automaticICloud: return String(localized: "premium.window.sync.mode.automaticICloud")
        case .cloudFolder: return String(localized: "premium.window.sync.mode.cloudFolder")
        }
    }
}

struct CrossDevicePremiumEntitlement: Codable, Equatable, Sendable {
    struct SignedClaims: Codable, Equatable, Sendable {
        let status: String
        let tier: String
        let source: String
        let isLifetime: Bool
        let expiresAt: Date?
        let deviceLimit: Int?
        let verifiedAt: Date
    }

    let status: String
    let tier: String
    let source: String
    let isLifetime: Bool
    let expiresAt: Date?
    let deviceLimit: Int?
    let verifiedAt: Date
    let signature: String?

    var isActive: Bool { false }

    var signedClaims: SignedClaims {
        SignedClaims(
            status: status,
            tier: tier,
            source: source,
            isLifetime: isLifetime,
            expiresAt: expiresAt,
            deviceLimit: deviceLimit,
            verifiedAt: verifiedAt
        )
    }
}

@MainActor
protocol AppleWebAuthenticating: AnyObject {
    func authenticate(at authorizationURL: URL, callbackScheme: String) async throws -> URL
}

@MainActor
final class AppleWebAuthenticationSession: NSObject, AppleWebAuthenticating {
    func authenticate(at authorizationURL: URL, callbackScheme: String) async throws -> URL {
        _ = (authorizationURL, callbackScheme)
        throw URLError(.notConnectedToInternet)
    }
}

@MainActor
final class PremiumAccountService: ObservableObject {
    struct Resolution: Equatable, Sendable {
        let shouldRefresh: Bool
        let clearedStoredSession: Bool
    }

    @Published private(set) var entitlement: CrossDevicePremiumEntitlement?
    @Published private(set) var isSignedIn = false
    @Published private(set) var isWorking = false
    @Published var errorMessage: String?

    static let refreshInterval: TimeInterval = 24 * 60 * 60
    static let refreshRetryInterval: TimeInterval = 15 * 60
    static var debugGrantsPremium: Bool { false }

    var hasPremiumEntitlement: Bool { false }
    var signedEntitlement: String? { nil }
    nonisolated(unsafe) static var shared: PremiumAccountService!

    required init(
        defaults: UserDefaults = .standard,
        baseURL: URL? = nil,
        requestExecutor: (@Sendable (URLRequest) async throws -> (Data, URLResponse))? = nil,
        appleWebAuthenticator: (any AppleWebAuthenticating)? = nil,
        keychainService: String = AppConstants.premiumAccountKeychainService,
        entitlementPublicKeyBase64: String = "",
        isSignedInOverride: Bool? = nil,
        automaticallyRefresh: Bool = true,
        startupTokenReader: @escaping @Sendable (String) -> String? = { _ in nil },
        now: @escaping @Sendable () -> Date = { Date() },
        dailyRefreshTriggers: @escaping @Sendable () -> AsyncStream<Void> = {
            AsyncStream { $0.finish() }
        }
    ) {
        _ = (
            defaults,
            baseURL,
            requestExecutor,
            appleWebAuthenticator,
            keychainService,
            entitlementPublicKeyBase64,
            isSignedInOverride,
            automaticallyRefresh,
            startupTokenReader,
            now,
            dailyRefreshTriggers
        )
    }

    #if DEBUG
    static func dailyRefreshTriggers() -> AsyncStream<Void> {
        AsyncStream { $0.finish() }
    }
    #endif

    func prepareScreenshotFixture(hasPremiumAccess: Bool) {}
    func signInWithApple(commercialLicenseProof: CommercialLicenseLinkProof?) async {}
    func refreshIfNeeded() async {}
    func refreshIfDue() async {}
    func signOut() {}
    func signOutFromAccount() async {}
    func linkCommercialLicense(_ proof: CommercialLicenseLinkProof) async {}
    func deleteAccount() async {}
    func authorizedDownloadRequest(for url: URL) -> URLRequest? { nil }
    func licenseDownloadRequest(for url: URL, proof: CommercialLicenseLinkProof) -> URLRequest? { nil }
    func clearAuthorizationForHTTPStatus(_ statusCode: Int) {}
    nonisolated func resolveStartupSession() -> Resolution {
        Resolution(shouldRefresh: false, clearedStoredSession: false)
    }
    nonisolated func recordRefreshFailure() {}
    func syncStoreKitTransaction(_ transactionID: UInt64) async throws {}
    func connectExistingLicense() async throws {}
}

@MainActor
final class CloudFolderSyncController: ObservableObject {
    let historySyncPreferences: HistorySyncPreferences?

    @Published private(set) var mode: PremiumSyncMode = .off
    @Published private(set) var selectedFolderURL: URL?
    @Published private(set) var provider: CloudFolderSyncProvider = .custom
    @Published private(set) var lastSyncDate: Date?
    @Published private(set) var pendingChanges = 0
    @Published private(set) var deviceCount = 0
    @Published private(set) var devices: [CloudFolderSyncDeviceRecord] = []
    @Published private(set) var isSyncing = false
    @Published var errorMessage: String?
    @Published var statusMessage: String?

    var canUseSync: Bool { false }
    var availableModes: [PremiumSyncMode] { [.off] }
    var selectedFolderDisplayName: String { "" }
    var isConfigured: Bool { false }

    init(
        premiumAccountService: PremiumAccountService,
        syncStore: any UserDataSyncStore,
        historyService: HistoryService? = nil,
        historySyncPreferences: HistorySyncPreferences? = nil,
        defaults: UserDefaults = .standard,
        automaticICloudAvailable: Bool = false
    ) {
        self.historySyncPreferences = historySyncPreferences
        _ = (
            premiumAccountService,
            syncStore,
            historyService,
            historySyncPreferences,
            defaults,
            automaticICloudAvailable
        )
    }

    func deactivate() {}
    func chooseFolder() {}
    func setMode(_ newMode: PremiumSyncMode) async {}
    func setHistorySyncEnabled(_ enabled: Bool) async {}
    func setHistoryAudioSyncEnabled(_ enabled: Bool) {}
    func clearFolder() {}
    func isCurrentDevice(_ device: CloudFolderSyncDeviceRecord) -> Bool { false }
    func removeDevice(_ device: CloudFolderSyncDeviceRecord) async {}
    func syncNow() async {}
    func automaticPollTick() async {}
    func handleApplicationDidBecomeActive() async {}
    func syncIfNeeded() async -> Bool { false }
    func canRetrieveHistoryAudio(_ record: TranscriptionRecord) -> Bool { false }

    func retrieveHistoryAudio(_ record: TranscriptionRecord) async throws -> URL {
        throw CloudFolderSyncError.notEntitled
    }

    func installPendingSynchronizedAudio(in folderURL: URL) async -> [CloudFolderSyncDiagnostic] { [] }
    func prepareScreenshotFixture(hasPremiumAccess: Bool) {}
    func deletePrivateSyncFolder() async {}
    func mergeRemotePackage(_ folderURL: URL, into destination: URL, reason: String) async -> [CloudFolderSyncDiagnostic] { [] }
    func activateRemotePackage(_ folderURL: URL, reason: String) async -> [CloudFolderSyncDiagnostic] { [] }
    func publishLocalChanges(_ folderURL: URL, reason: String) async -> [CloudFolderSyncDiagnostic] { [] }
}

struct CloudFolderSyncSettingsView: View {
    @ObservedObject var controller: CloudFolderSyncController

    var body: some View {
        EmptyView()
    }
}

enum SyncErrorAnnouncementFilter {
    static func message(_ message: String, previous: String?) -> String? { nil }
}

private extension CloudFolderSyncDeviceRecord {
    var displayPlatform: String { platform }
}
