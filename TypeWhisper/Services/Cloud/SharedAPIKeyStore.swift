import Foundation

struct SharedAPIKeyStoredItem: Equatable, Sendable {
    let value: Data
    let modificationDate: Date?
}

enum SharedAPIKeyStoreError: LocalizedError, Equatable {
    case unavailable
    case invalidAccount
    case emptyValue
    case keychain(OSStatus)
    case timedOut
    case deletionCancelled
    case keysChangedDuringSwitch

    var errorDescription: String? {
        switch self {
        case .unavailable: return "Shared API key storage is unavailable."
        case .invalidAccount: return "The API key account is invalid."
        case .emptyValue: return "The API key is empty."
        case .keychain(let status): return "Keychain failed with status \(status)."
        case .timedOut: return "Shared API key storage timed out."
        case .deletionCancelled: return "Deletion was cancelled."
        case .keysChangedDuringSwitch: return "API keys changed during the switch."
        }
    }
}

protocol SharedAPIKeyStoring: Sendable {
    var isAvailable: Bool { get }
    func readAll() throws -> [String: SharedAPIKeyStoredItem]
    func write(_ value: String, account: String, displayName: String) throws
    func delete(account: String) throws
}

struct LocalPluginSecret: Equatable, Sendable {
    var value: String
    var modificationDate: Date?
}

protocol LocalPluginSecretStoring: Sendable {
    func read(pluginId: String) throws -> LocalPluginSecret?
    func write(_ value: String, pluginId: String) throws
    func delete(pluginId: String) throws
}

struct KeychainPluginSecretStore: LocalPluginSecretStoring {
    func read(pluginId: String) throws -> LocalPluginSecret? {
        guard let item = try KeychainService.loadItem(service: Self.service(pluginId)) else { return nil }
        return LocalPluginSecret(value: item.value, modificationDate: item.modificationDate)
    }

    func write(_ value: String, pluginId: String) throws {
        guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw SharedAPIKeyStoreError.emptyValue
        }
        try KeychainService.save(key: value, service: Self.service(pluginId))
    }

    func delete(pluginId: String) throws {
        try KeychainService.delete(service: Self.service(pluginId))
    }

    static func service(_ pluginId: String) -> String {
        "\(pluginId).api-key"
    }
}
