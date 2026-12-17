import Combine
import SwiftUI

enum AskHistoryPremiumAccess {
    static func isGranted(hasCommercialLicense: Bool, hasPremiumEntitlement: Bool) -> Bool {
        hasCommercialLicense || hasPremiumEntitlement
    }
}

/// Ask History was a commercial feature and was removed from Speechless.
struct AskHistoryPanelEnvironment {
    init(
        hasPremiumAccess: @escaping () -> Bool,
        cloudProviders: @escaping () -> [(id: String, name: String)],
        prewarm: @escaping () -> Void,
        openRecord: @escaping (UUID, Double?) -> Void,
        openLanguageModelSettings: @escaping () -> Void,
        openPremium: @escaping () -> Void,
        isAllowedByPolicy: @escaping () -> Bool,
        accessChanges: AnyPublisher<Void, Never>,
        defaults: UserDefaults = .standard
    ) {}
}

@MainActor
final class AskHistoryPanelController {
    var isVisible: Bool { false }
    init(session: AskHistorySession, environment: AskHistoryPanelEnvironment) {}
    func toggle() {}
    func show() {}
    func show(scope: AskHistoryConversationScope) {}
    func hide() {}
}
