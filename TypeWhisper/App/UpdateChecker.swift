@MainActor
struct UpdateChecker {
    let canCheckForUpdates: () -> Bool
    let checkForUpdates: () -> Void
    let resetUpdateCycleAfterSettingsChange: () -> Void

    static let disabled = UpdateChecker(
        canCheckForUpdates: { false },
        checkForUpdates: {},
        resetUpdateCycleAfterSettingsChange: {}
    )

    static var shared: UpdateChecker?
}
