import SwiftUI

// Compatibility models retained so legacy build targets and the bundled module
// SDK compile after the commercial feature UI is removed.

enum PremiumCorrectionExamples {
    static var current: [(before: String, after: String)] { [] }
    static func examples(for languageCode: String) -> [(before: String, after: String)] { [] }
    static var primaryLine: String { "" }
}

enum PremiumFeatureID: String, CaseIterable, Identifiable, Sendable {
    case calendarMeeting, correctionLearning, cloudSync, speakerWorkspace, pairedDevices
    var id: String { rawValue }
    static var editionFeatures: [PremiumFeatureID] { [] }
}

enum PremiumFeatureRequirement: Equatable, Sendable {
    case available, commercialOrPremiumAccount, commercialLicense, premiumAccount, linkCommercialLicense, signIn
}

enum PremiumAccessSummary: Equatable, Sendable {
    case locked, supporterOnly, commercialLicense, premiumAccount, commercialAndPremiumAccount
    var localizedTitle: String { String(localized: "premium.hub.access.locked") }
}

enum PremiumFeatureCardAction: Equatable, Sendable {
    case none
    case openSettings(PremiumSettingsDestination)
    case manageAccess
}

struct PremiumFeatureAccessSnapshot: Equatable, Sendable {
    let hasCommercialLicense: Bool
    let hasPremiumEntitlement: Bool
    let isSignedIn: Bool
    let isSupporter: Bool

    init(
        hasCommercialLicense: Bool = false,
        hasPremiumEntitlement: Bool = false,
        isSignedIn: Bool = false,
        isSupporter: Bool = false
    ) {
        self.hasCommercialLicense = hasCommercialLicense
        self.hasPremiumEntitlement = hasPremiumEntitlement
        self.isSignedIn = isSignedIn
        self.isSupporter = isSupporter
    }

    var hasAnyPremiumAccess: Bool {
        CalendarMeetingPremiumAccess.isGranted(
            hasCommercialLicense: hasCommercialLicense,
            hasPremiumEntitlement: hasPremiumEntitlement
        )
    }

    var summary: PremiumAccessSummary {
        switch (hasCommercialLicense, hasPremiumEntitlement) {
        case (true, true): .commercialAndPremiumAccount
        case (true, false): .commercialLicense
        case (false, true): .premiumAccount
        case (false, false): isSupporter ? .supporterOnly : .locked
        }
    }

    func requirement(for feature: PremiumFeatureID) -> PremiumFeatureRequirement {
        switch feature {
        case .calendarMeeting:
            return hasAnyPremiumAccess ? .available : .commercialOrPremiumAccount
        case .correctionLearning:
            return hasCommercialLicense ? .available : .commercialLicense
        case .cloudSync:
            guard hasPremiumEntitlement else {
                return hasCommercialLicense && isSignedIn ? .linkCommercialLicense : .premiumAccount
            }
            return isSignedIn ? .available : .signIn
        case .speakerWorkspace:
            return SpeakerWorkspacePremiumAccess.isGranted(
                hasCommercialLicense: hasCommercialLicense,
                hasPremiumEntitlement: hasPremiumEntitlement
            ) ? .available : .commercialOrPremiumAccount
        case .pairedDevices:
            return hasAnyPremiumAccess ? .available : .commercialOrPremiumAccount
        }
    }

    func action(for feature: PremiumFeatureID) -> PremiumFeatureCardAction {
        guard hasAnyPremiumAccess else { return .none }
        guard requirement(for: feature) == .available else { return .manageAccess }
        switch feature {
        case .calendarMeeting: return .openSettings(.calendarMeeting)
        case .correctionLearning: return .openSettings(.correctionLearning)
        case .cloudSync: return .openSettings(.cloudSync)
        case .speakerWorkspace: return .openSettings(.speakerWorkspace)
        case .pairedDevices: return .openSettings(.pairedDevices)
        }
    }
}

@MainActor
struct PremiumLockedFeatureOverview: View {
    let isSupporter: Bool
    var showsUnlock = true
    var moduleCards: [Any] = []
    let onUnlock: () -> Void

    init(isSupporter: Bool, showsUnlock: Bool = true, moduleCards: [Any] = [], onUnlock: @escaping () -> Void) {
        self.isSupporter = isSupporter
        self.showsUnlock = showsUnlock
        self.moduleCards = moduleCards
        self.onUnlock = onUnlock
    }

    var body: some View {
        EmptyView()
    }
}

enum PairedDevicesPremiumCopy {
    static var title: String { "" }
    static var description: String { "" }
    static var preview: String { "" }
    static func pairedCount(_ count: Int) -> String { "" }
}

enum PremiumCorrectionLearningCopy {
    static func outcomeIcon(_ outcome: Any) -> String { "" }
    static func outcomeColor(_ outcome: Any) -> Never { fatalError() }
    static func outcomeText(_ outcome: Any) -> String { "" }
    static func commitSignalText(_ signal: Any) -> String { "" }
}
