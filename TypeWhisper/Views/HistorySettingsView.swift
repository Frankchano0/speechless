import SwiftUI

struct HistorySettingsView: View {
    @AppStorage(UserDefaultsKeys.historyEnabled) private var historyEnabled = true
    @AppStorage(UserDefaultsKeys.historyRetentionDays) private var historyRetentionDays = 0
    @AppStorage(UserDefaultsKeys.saveAudioWithHistory) private var saveAudioWithHistory = false
    @State private var confirmingClearHistory = false
    @StateObject private var restoreDeleteConfirmation = ActionConfirmation(duration: .seconds(4))

    var body: some View {
        VStack(spacing: 0) {
            SettingsPageHeader(localizedAppText("History", de: "Verlauf", zh: "历史记录"))
            Divider()

            Form {
                Section(String(localized: "History Workspace")) {
                    LabeledContent {
                        Button {
                            ManagedAppWindowOpener.shared.open(id: "history")
                        } label: {
                            Label(String(localized: "Open History"), systemImage: "rectangle.split.3x1")
                        }
                        .buttonStyle(.borderedProminent)
                    } label: {
                        Text(String(localized: "Search, review, edit, export, and complete Inbox entries in a dedicated window."))
                    }
                }

                Section(String(localized: "Local History")) {
                    Toggle(String(localized: "Save history"), isOn: $historyEnabled)
                    if historyEnabled {
                        Toggle(String(localized: "Save audio with transcriptions"), isOn: $saveAudioWithHistory)
                        Picker(String(localized: "Auto-delete after"), selection: $historyRetentionDays) {
                            Text(String(localized: "Unlimited")).tag(0)
                            Text(String(localized: "30 days")).tag(30)
                            Text(String(localized: "60 days")).tag(60)
                            Text(String(localized: "90 days")).tag(90)
                            Text(String(localized: "180 days")).tag(180)
                        }
                    }
                }

                Section(String(localized: "Restore & Delete")) {
                    Button(String(localized: "Delete History"), role: .destructive) {
                        confirmingClearHistory = true
                    }
                    if let message = restoreDeleteConfirmation.message {
                        ActionConfirmationLabel(message: message)
                    }
                    Text("删除后只影响这台 Mac 上保存的本地历史记录，无法恢复。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
        }
        .confirmationDialog(
            String(localized: "Delete All History?"),
            isPresented: $confirmingClearHistory,
            titleVisibility: .visible
        ) {
            Button(String(localized: "Delete"), role: .destructive) {
                if ServiceContainer.shared.historyService.clearAll() {
                    restoreDeleteConfirmation.show(String(localized: "History deleted."))
                } else {
                    restoreDeleteConfirmation.show(
                        String(localized: "History could not be deleted."),
                        isError: true
                    )
                }
            }
            Button(String(localized: "Cancel"), role: .cancel) {}
        } message: {
            Text(String(localized: "This deletes all history stored on this Mac. This cannot be undone."))
        }
    }
}
