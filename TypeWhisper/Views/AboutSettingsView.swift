import SwiftUI

struct AboutSettingsView: View {
    @State private var isLogoHovering = false
    @StateObject private var updater = SpeechlessUpdater.shared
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
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("应用更新")
                            .font(.headline)
                        Text("从 GitHub 仓库 Frankchano0/speechless 获取最新 Release，校验后自动安装并重启。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        updater.checkForUpdates()
                    } label: {
                        Label("检查更新", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .disabled(updater.isBusy)
                }

                updateStatusView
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
        .frame(minWidth: 520, minHeight: 420)
    }

    @ViewBuilder
    private var updateStatusView: some View {
        switch updater.state {
        case .idle:
            EmptyView()
        case .checking:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("正在检查 GitHub 上的最新版本…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .upToDate(let current, _):
            Label("已是最新版本 \(current)", systemImage: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(.green)
        case .available(let info):
            VStack(alignment: .leading, spacing: 8) {
                Label("发现新版本 \(info.version)", systemImage: "arrow.down.circle.fill")
                    .font(.headline)
                if !info.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(info.notes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(8)
                }
                HStack {
                    Button("下载并安装更新") {
                        updater.downloadAndInstall()
                    }
                    .buttonStyle(.borderedProminent)
                    Button("查看 Release 页面") {
                        NSWorkspace.shared.open(info.releasePageURL)
                    }
                }
            }
        case .downloading:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("正在从 GitHub 下载新版 DMG…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .verifying:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("正在校验 SHA-256 与安装包…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .installing:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("正在替换 Speechless.app…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .restarting:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("更新完成，正在重启 Speechless…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .failed(let message):
            VStack(alignment: .leading, spacing: 6) {
                Label("更新失败", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.orange)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("重试检查") {
                    updater.checkForUpdates()
                }
            }
        }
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
