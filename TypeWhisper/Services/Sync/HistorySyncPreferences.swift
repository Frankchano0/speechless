import Combine
import Foundation

@MainActor
final class HistorySyncPreferences: ObservableObject {
    private let defaults: UserDefaults
    let deviceID: String

    @Published var isEnabled = false
    @Published var isAudioEnabled = false
    @Published private(set) var audioReceiveSince: Date?
    @Published private(set) var explicitDeletions: [String: Date] = [:]
    @Published private(set) var suppressedRecordIDs: [String: Date] = [:]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let stored = defaults.string(forKey: "localHistory.deviceID") {
            deviceID = stored
        } else {
            let generated = UUID().uuidString.lowercased()
            deviceID = generated
            defaults.set(generated, forKey: "localHistory.deviceID")
        }
    }

    func shouldReceiveSynchronizedAudio(createdAt: Date) -> Bool { false }
    func recordExplicitDeletion(_ recordID: UUID, at date: Date = Date()) {}
    func recordExplicitDeletions(_ recordIDs: [UUID], at date: Date = Date()) {}
    func recordRetentionPrune(_ recordID: UUID, at date: Date = Date()) {}
    func recordRetentionPrunes(_ recordIDs: [UUID], at date: Date = Date()) {}
    func isSuppressed(_ recordID: UUID) -> Bool { false }
    func restoreSuppressedHistory() {}
    func removeDeletion(_ recordID: UUID) {}
}
