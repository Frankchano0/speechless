import Combine
import Foundation
import Security

enum UsageIntent: String, CaseIterable, Sendable {
    case personalOSS
    case workSolo
    case team
    case enterprise
}

enum LicenseUserType: String, Sendable {
    case privateUser = "private"
    case business = "business"
}

enum LicenseStatus: String, Sendable {
    case unlicensed
    case active = "polar_active"
    case expired = "polar_expired"
}

enum LicenseTier: String, Sendable {
    case individual
    case team
    case enterprise
}

enum SupporterTier: String, CaseIterable, Sendable {
    case bronze
    case silver
    case gold
}

enum ActivatedEntitlement: Equatable, Sendable {
    case commercial(tier: LicenseTier, isLifetime: Bool)
    case supporter(tier: SupporterTier)
}

typealias LicenseDataTransport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

@MainActor
final class LicenseService: ObservableObject {
    nonisolated(unsafe) static var shared: LicenseService!

    nonisolated static let activationRetirementRetryBaseInterval: TimeInterval = 60 * 60
    nonisolated static let activationRetirementRetryMaxInterval: TimeInterval = 24 * 60 * 60
    nonisolated static let maxActivationRetirementsPerPass = 3
    nonisolated static let maxRejectedActivationRetirementAttempts = 3

    @Published var usageIntent: UsageIntent = .personalOSS
    @Published var licenseStatus: LicenseStatus = .unlicensed
    @Published var licenseTier: LicenseTier?
    @Published var licenseIsLifetime = false
    @Published var isActivating = false
    @Published private(set) var isLicenseManaged = false
    @Published private(set) var managedLicenseError: String?
    @Published var activationError: String?
    @Published var deactivationError: String?
    @Published private(set) var isDeactivating = false
    private(set) var isSuspendedForErase = false

    @Published var supporterTier: SupporterTier?
    @Published var supporterStatus: LicenseStatus = .unlicensed
    @Published var isSupporterActivating = false
    @Published var supporterActivationError: String?
    @Published var supporterDeactivationError: String?

    var isSupporter: Bool { false }
    var hasCommercialLicense: Bool { false }
    var commercialLicenseProofForAccountLink: CommercialLicenseLinkProof? { nil }
    var canUseProTranscriptionFallback: Bool { false }
    var needsWelcomeSheet: Bool { false }
    var shouldShowReminder: Bool { false }
    var requiresCommercialLicense: Bool { false }
    var shouldShowWorkUsagePrompt: Bool { false }
    var activationKeychainService: String { keychainServiceName }

    private let keychainServiceName: String

    init(
        defaults: UserDefaults = .standard,
        keychainServiceName: String = AppConstants.keychainServicePrefix + "license",
        keychainUpdate: @escaping (CFDictionary, CFDictionary) -> OSStatus = { SecItemUpdate($0, $1) },
        keychainAdd: @escaping (CFDictionary) -> OSStatus = { SecItemAdd($0, nil) },
        keychainCopyMatching: @escaping (CFDictionary, UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus = {
            SecItemCopyMatching($0, $1)
        },
        keychainDelete: @escaping (CFDictionary) -> OSStatus = { SecItemDelete($0) },
        now: @escaping () -> Date = { Date() },
        dataTransport: @escaping LicenseDataTransport = { _ in
            throw URLError(.notConnectedToInternet)
        }
    ) {
        self.keychainServiceName = keychainServiceName
        _ = (defaults, keychainUpdate, keychainAdd, keychainCopyMatching, keychainDelete, now, dataTransport)
    }

    func readSupporterClaimProof() throws -> SupporterClaimProof? { nil }
    func markWelcomeSheetShown() {}
    func setUsageIntent(_ intent: UsageIntent) {}
    func setUserType(_ type: LicenseUserType) {}
    func activateAnyKey(_ key: String) async -> ActivatedEntitlement? { nil }
    func activateLicenseKey(_ key: String) async {}
    func storedKeyHints() -> (license: String?, supporter: String?) { (nil, nil) }

    nonisolated static func maskedLicenseKey(_ key: String) -> String {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        let mask = "••••"
        guard trimmed.count > 8 else { return mask }
        let suffix = String(trimmed.suffix(4))
        if let dash = trimmed.firstIndex(of: "-") {
            let prefix = trimmed[..<dash]
            if !prefix.isEmpty, prefix.count <= 16, trimmed.distance(from: dash, to: trimmed.endIndex) > 5 {
                return "\(prefix)-\(mask)-\(suffix)"
            }
        }
        return "\(mask)\(suffix)"
    }

    func validateLicense() async {
        licenseStatus = .unlicensed
        licenseTier = nil
        licenseIsLifetime = false
        supporterStatus = .unlicensed
        supporterTier = nil
    }

    func validateIfNeeded() async {}
    func suspendForErase() {
        isSuspendedForErase = true
    }

    func deactivateLicense() async {}
    func activateSupporterKey(_ key: String) async {}
    func validateSupporterIfNeeded() async {}
    func deactivateSupporterLicense() async {
        supporterStatus = .unlicensed
        supporterTier = nil
    }

    func hasUnreleasedActivationRecords() -> Bool { false }

    nonisolated static func inferLicenseTier(benefitID: String?, benefitDescription: String?) -> LicenseTier? {
        _ = (benefitID, benefitDescription)
        return nil
    }

    nonisolated static func inferSupporterTier(benefitID: String?, benefitDescription: String?) -> SupporterTier? {
        _ = (benefitID, benefitDescription)
        return nil
    }

    nonisolated static func activationRetirementRetryDelay(afterFailures failures: Int) -> TimeInterval {
        let exponent = Double(min(max(failures - 1, 0), 16))
        return min(activationRetirementRetryBaseInterval * pow(2, exponent), activationRetirementRetryMaxInterval)
    }

    func applyAppStorePremiumAccess(isActive: Bool, isLifetime: Bool) {}
}

enum LicenseError: LocalizedError {
    case keychainUnavailable
    case networkError
    case activationFailed(String)
    case validationFailed(statusCode: Int, detail: String, errorCode: String?)
    case deactivationFailed(statusCode: Int, detail: String, errorCode: String?)

    static let polarResourceNotFound = "ResourceNotFound"

    var isResourceMissing: Bool { false }

    var errorDescription: String? {
        switch self {
        case .keychainUnavailable:
            return String(localized: "The license could not be read or saved in Keychain.")
        case .networkError:
            return String(localized: "Network error. Please check your internet connection.")
        case .activationFailed(let detail):
            return String(localized: "Activation failed: \(detail)")
        case .validationFailed(_, let detail, _):
            return String(localized: "Validation failed: \(detail)")
        case .deactivationFailed(_, let detail, _):
            return detail.isEmpty
                ? String(localized: "Deactivation failed. Please try again.")
                : String(localized: "Deactivation failed: \(detail)")
        }
    }
}

struct CommercialLicenseLinkProof: Equatable, Sendable {
    let key: String
    let activationId: String
}

struct SupporterClaimProof: Equatable, Sendable {
    let key: String
    let activationId: String
    let tier: SupporterTier
}

struct SupporterDiscordClaimStatus: Codable, Equatable, Sendable {
    enum State: String, Codable, Sendable {
        case unavailable
        case unlinked
        case pending
        case linked
        case failed
    }

    var state: State
    var discordUsername: String?
    var linkedRoles: [String]
    var errorMessage: String?
    var sessionId: String?
    var updatedAt: Date

    static let unavailable = SupporterDiscordClaimStatus(
        state: .unavailable,
        discordUsername: nil,
        linkedRoles: [],
        errorMessage: nil,
        sessionId: nil,
        updatedAt: Date()
    )
}

enum SupporterDiscordServiceError: LocalizedError {
    case notEligible
    case invalidBaseURL
    case invalidResponse
    case requestFailed(String)

    var errorDescription: String? {
        switch self {
        case .notEligible:
            return "An active supporter license is required before you can claim Discord status."
        case .invalidBaseURL:
            return "The Discord claim service URL is not configured correctly."
        case .invalidResponse:
            return "The Discord claim service returned an invalid response."
        case .requestFailed(let message):
            return message
        }
    }
}

typealias SupporterDiscordTransport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

@MainActor
final class SupporterDiscordService: ObservableObject {
    nonisolated(unsafe) static var shared: SupporterDiscordService?

    @Published private(set) var claimStatus: SupporterDiscordClaimStatus = .unavailable
    @Published private(set) var isWorking = false

    init(
        licenseService: LicenseService,
        defaults: UserDefaults = .standard,
        transport: @escaping SupporterDiscordTransport = { _ in
            throw URLError(.notConnectedToInternet)
        },
        claimProofProvider: (@MainActor () throws -> SupporterClaimProof?)? = nil,
        baseURLProvider: (@MainActor () -> URL)? = nil
    ) {
        _ = (licenseService, defaults, transport, claimProofProvider, baseURLProvider)
    }

    var githubSponsorsURL: URL {
        URL(string: "https://github.com/sponsors")!
    }

    static func canHandleCallbackURL(_ url: URL) -> Bool { false }
    func createClaimSession() async -> URL? { nil }
    func reconnect() async -> URL? { nil }
    func refreshStatusIfNeeded() async {}
    func refreshClaimStatus() async {}
    func handleCallbackURL(_ url: URL) async -> Bool { false }

    func handleSupporterEntitlementRemoved() {
        claimStatus = .unavailable
    }
}
