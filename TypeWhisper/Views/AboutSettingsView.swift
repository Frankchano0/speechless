import SwiftUI

struct AboutSettingsView: View {
    @State private var isLogoHovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            SettingsPageHeader(String(localized: "About"))
            Divider()

            Form {
                Section {
                VStack(spacing: 12) {
                    WaveformLogoView(isActive: isLogoHovering && !reduceMotion)
                        .frame(width: 96, height: 96)
                        .scaleEffect(isLogoHovering && !reduceMotion ? 1.05 : 1.0)
                        .animation(.spring(response: 0.35, dampingFraction: 0.6), value: isLogoHovering)
                        .onHover { isLogoHovering = $0 }
                        // Decorative: the app name follows right below.
                        .accessibilityHidden(true)

                    Text("Speechless")
                        .font(.title)
                        .fontWeight(.semibold)
                        .accessibilityAddTraits(.isHeader)

                    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
                    let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
                    Text("Version \(version) (\(build))")
                        .foregroundStyle(.secondary)

                    Text("Speechless 是基于开源项目 TypeWhisper (GPLv3) 修改的本地定制版，因上游商标政策要求改名，非 TypeWhisper 官方产品。")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: 400)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }

                Section {
                HStack {
                    Spacer()
                    Button {
                        openSetupWizard()
                    } label: {
                        Label(
                            localizedAppText("Open Setup Wizard", de: "Einrichtungsassistent öffnen", zh: "打开配置向导"),
                            systemImage: "sparkles"
                        )
                    }
                    Spacer()
                }

                Text(localizedAppText(
                    "Run the first-time setup flow again without changing your saved settings.",
                    de: "Starte den Einrichtungsassistenten erneut, ohne deine gespeicherten Einstellungen zu ändern.",
                    zh: "重新打开语音识别引擎配置向导，不会更改已保存的设置。"
                ))
                .font(.caption)
                .foregroundStyle(.secondary)
            }

                Section {
                VStack(spacing: 4) {
                    Text("\u{00A9} 2024-2026 TypeWhisper Contributors and Speechless fork contributors")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Text(String(localized: "Licensed under the GNU General Public License v3.0"))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity)
                }
            }
            .formStyle(.grouped)
            .padding(.horizontal, SettingsLayoutMetrics.pagePadding)
            .padding(.bottom, SettingsLayoutMetrics.pagePadding)
        }
        .frame(minWidth: 500, minHeight: 300)
    }

    private func openSetupWizard() {
        UserDefaults.standard.set(0, forKey: UserDefaultsKeys.setupWizardCurrentStep)
        NotificationCenter.default.post(name: .resetSetupWizardWindow, object: nil)
        ManagedAppWindowOpener.shared.open(id: "setup")
    }
}
/// Temporary Speechless placeholder mark. A dedicated final app icon can
/// replace this without changing the About layout.
struct WaveformLogoView: View {
    var isActive: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.10, green: 0.32, blue: 0.72), Color(red: 0.10, green: 0.26, blue: 0.48)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Image(systemName: "mic.fill")
                .font(.system(size: 42, weight: .semibold))
                .foregroundStyle(.white)
                .scaleEffect(isActive ? 1.06 : 1.0)
                .animation(.easeInOut(duration: 0.22), value: isActive)
        }
        .accessibilityHidden(true)
    }
}
