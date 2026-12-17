import Foundation
import os

enum StartupSheetRoute: String, Identifiable {
    case welcome

    var id: String { rawValue }
}

enum InitialWindowPresentation: Equatable {
    case setup
    case whatsNew
    case settings
    case none
}

enum InitialWindowPresentationPolicy {
    static func presentation(
        setupWizardRequired: Bool,
        postUpdatePromptPending: Bool,
        iOSCompanionPromptPending: Bool = false,
        whatsNewPending: Bool = false
    ) -> InitialWindowPresentation {
        if !setupWizardRequired, whatsNewPending {
            return .whatsNew
        }
        switch (setupWizardRequired, iOSCompanionPromptPending, postUpdatePromptPending) {
        case (true, _, _):
            return .setup
        case (false, true, _):
            return .settings
        case (false, false, true):
            // Keep background launches windowless; the prompt remains available in Settings.
            return .none
        case (false, false, false):
            return .none
        }
    }
}

@MainActor
final class IOSCompanionPromoCoordinator {
    nonisolated(unsafe) static var shared: IOSCompanionPromoCoordinator!

    private let defaults: UserDefaults
    private let campaignIdentifier: String
    private var manualPresentationRequested = false

    init(
        defaults: UserDefaults = .standard,
        campaignIdentifier: String = "ios-app-store-launch-2026-09"
    ) {
        self.defaults = defaults
        self.campaignIdentifier = campaignIdentifier
    }

    var shouldPresentPrompt: Bool { false }

    func acknowledgeCurrentCampaign() {
        defaults.set(campaignIdentifier, forKey: UserDefaultsKeys.iOSCompanionPromoCampaign)
    }

    func requestManualPresentation() {
        // Promotions are disabled in Speechless.
    }

    func consumeManualPresentationRequest() -> Bool {
        manualPresentationRequested = false
        return false
    }
}

@MainActor
final class PostUpdatePromptCoordinator {
    nonisolated(unsafe) static var shared: PostUpdatePromptCoordinator!

    private let defaults: UserDefaults
    private let currentReleaseFingerprint: String
    private let logger = Logger(subsystem: AppConstants.loggerSubsystem, category: "PostUpdatePromptCoordinator")

    private var currentSessionDismissed = false

    init(
        defaults: UserDefaults = .standard,
        licenseService: LicenseService = LicenseService.shared,
        currentReleaseFingerprint: String = AppConstants.currentReleaseFingerprint
    ) {
        self.defaults = defaults
        _ = licenseService
        self.currentReleaseFingerprint = currentReleaseFingerprint

        bootstrapCurrentReleaseIfNeeded()
    }

    var shouldPresentPrompt: Bool { false }

    var activeSheetRoute: StartupSheetRoute? { nil }

    func handlePersonalOSSSelection() {
        // Commercial onboarding is disabled in Speechless.
    }

    func handleWorkUsageSelection() {
        // Commercial onboarding is disabled in Speechless.
    }

    func handleExistingKeySelection() {
        // Commercial onboarding is disabled in Speechless.
    }

    func handleSupporterSelection() {
        // Commercial onboarding is disabled in Speechless.
    }

    func handleNotNowSelection() {
        // Commercial onboarding is disabled in Speechless.
    }

    func handleSheetDismissedWithoutExplicitAction() {
        // Commercial onboarding is disabled in Speechless.
    }

    private func dismissForCurrentSession() {
        currentSessionDismissed = true
    }

    private func acknowledgeCurrentRelease() {
        defaults.set(currentReleaseFingerprint, forKey: UserDefaultsKeys.lastAcknowledgedPostUpdatePromptRelease)
        logger.debug("Acknowledged post-update prompt for \(self.currentReleaseFingerprint, privacy: .public)")
    }

    private func bootstrapCurrentReleaseIfNeeded() {
        let previousRelease = defaults.string(forKey: UserDefaultsKeys.lastSeenReleaseFingerprint)
        defaults.set(currentReleaseFingerprint, forKey: UserDefaultsKeys.lastSeenReleaseFingerprint)

        guard previousRelease == nil else {
            return
        }

        acknowledgeCurrentRelease()
        dismissForCurrentSession()
    }
}
