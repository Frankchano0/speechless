import Combine
import Foundation

struct SyncablePluginKey: Equatable, Sendable {
    let pluginId: String
    let account: String
    let displayName: String

    init?(pluginId: String, pluginName: String?) {
        self.pluginId = pluginId
        let normalized = pluginId.lowercased()
        guard normalized.hasPrefix("com.typewhisper.") else { return nil }
        account = normalized
        displayName = pluginName ?? pluginId
    }
}

@MainActor
final class APIKeySyncService: ObservableObject {
    enum Restriction: Equatable, Sendable {
        case storefront
        case managedConfiguration
        case unavailable
    }

    static let storageLocationKey = "apiKeySync.storageLocation.v1"
    static let iCloudKeychainLocation = "iCloudKeychain"
    static let thisDeviceLocation = "thisDevice"
    static let pendingLocalCleanupKey = "apiKeySync.pendingLocalCleanup.v1"
    static let defaultLaunchWait: Duration = .seconds(2)
    static let activationRefreshInterval: TimeInterval = 5
    static let copyAttempts = 3

    @Published private(set) var isEnabled = false
    @Published private(set) var isUpdating = false
    @Published var errorMessage: String?
    @Published private(set) var managedConfigurationForbids = false
    @Published private(set) var storefrontForbids = false

    var pluginKeys: @MainActor () -> [SyncablePluginKey] = { [] }
    var reloadPlugins: @MainActor (Set<String>) -> Void = { _ in }
    var beforeSwitchForTesting: (@MainActor () -> Void)?

    var restriction: Restriction? { .unavailable }

    init(defaults: UserDefaults = .standard) {
        _ = defaults
    }

    func prepareForPluginActivation(policy: ManagedPolicySnapshot) async {}
    func pluginsDidLoad() {}
    func applyManagedPolicy(_ snapshot: ManagedPolicySnapshot, enforcing: Bool = true) {}
    func applicationDidBecomeActive() {}
    func setEnabled(_ enabled: Bool) {}
    func waitForPendingOperation() async {}
}
