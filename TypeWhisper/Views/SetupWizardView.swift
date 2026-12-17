import Foundation
import Security
import SwiftUI
import TypeWhisperPluginSDK

struct SetupWizardView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var pluginManager = PluginManager.shared
    @ObservedObject private var modelManager = ServiceContainer.shared.modelManagerService
    @ObservedObject private var settings = SettingsViewModel.shared

    private enum EngineChoice: String, CaseIterable, Identifiable {
        case tencent
        case qwen3

        var id: String { rawValue }
        var title: String {
            switch self {
            case .tencent: return "腾讯云混元 ASR 3.0（云端）"
            case .qwen3: return "本机 Qwen3 ASR（离线优先）"
            }
        }
        var subtitle: String {
            switch self {
            case .tencent: return "使用你自己的腾讯云密钥，听写音频会发送到腾讯云语音识别服务。"
            case .qwen3: return "模型约 2.5 GB，本机下载后离线识别，需要可用磁盘空间与内存。"
            }
        }
        var symbol: String {
            switch self {
            case .tencent: return "cloud.fill"
            case .qwen3: return "laptopcomputer"
            }
        }
    }

    @State private var selectedEngine: EngineChoice = .tencent
    @State private var appID = ""
    @State private var secretID = ""
    @State private var secretKey = ""
    @State private var hotwordID = ""
    @State private var notice = ""
    @State private var noticeIsError = false
    @State private var isSaving = false
    @State private var isCheckingQwen3 = false
    @State private var qwen3Activity = "尚未检查"
    @State private var qwen3Progress: Double?
    @State private var availableDiskBytes: Int64?
    @State private var qwen3Task: Task<Void, Never>?

    private let tencentPluginID = "local.tencentcloud.asr"
    private let tencentProviderID = "tencent-cloud-asr"
    private let tencentModelID = "Hy-ASR"
    private let tencentCredentialKey = "account-v1"
    private let tencentHotwordDefaultsKey = "plugin.local.tencentcloud.asr.hotwordId"
    private let qwen3ManifestID = "com.typewhisper.qwen3"
    private let qwen3ProviderID = "qwen3"
    private let qwen3ModelID = "qwen3-asr-1.7b-8bit"
    private let onboardingCompletionKey = "fork.onboarding.v1.completed"
    private let qwen3DownloadReserveBytes: Int64 = 2_768_435_200 // 2.5 GiB + 256 MiB safety margin

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    enginePicker
                    if selectedEngine == .tencent {
                        tencentPane
                    } else {
                        qwen3Pane
                    }
                }
                .padding(24)
            }
            Divider()
            footer
        }
        .frame(minWidth: 720, idealWidth: 780, minHeight: 540, idealHeight: 600)
        .onAppear {
            selectedEngine = defaultEngineChoice()
            refreshDiskSpace()
        }
        .onReceive(pluginManager.$registryRevision) { _ in
            refreshEngineReadiness()
        }
        .onReceive(pluginManager.$readinessRevision) { _ in
            refreshEngineReadiness()
        }
        .onDisappear {
            qwen3Task?.cancel()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Speechless")
                .font(.largeTitle.weight(.bold))
                .accessibilityAddTraits(.isHeader)
            Text("基于 TypeWhisper 的个人定制版，非官方产品，采用 GPLv3。首次配置请选择语音识别引擎。")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.vertical, 18)
    }

    private var enginePicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("选择语音识别引擎")
                .font(.headline)
            HStack(spacing: 12) {
                ForEach(EngineChoice.allCases) { choice in
                    Button {
                        selectedEngine = choice
                        notice = ""
                        noticeIsError = false
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: choice.symbol)
                                .font(.title3)
                                .foregroundStyle(selectedEngine == choice ? Color.accentColor : .secondary)
                                .frame(width: 26)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(choice.title)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text(choice.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(selectedEngine == choice ? Color.accentColor.opacity(0.10) : Color(nsColor: .controlBackgroundColor))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(selectedEngine == choice ? Color.accentColor : Color.secondary.opacity(0.25), lineWidth: selectedEngine == choice ? 1.5 : 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var tencentPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            GroupBox("腾讯云混元 ASR 3.0") {
                VStack(alignment: .leading, spacing: 10) {
                    Text("音频会在听写时发送到腾讯云 ASR。以下凭据由你本人填写，只保存到本机钥匙串，不写入日志、文件或 UserDefaults，也不会提交到 Git。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    SecureField("AppID（纯数字）", text: $appID)
                    SecureField("SecretID", text: $secretID)
                    SecureField("SecretKey", text: $secretKey)
                    TextField("混元热词表 ID（可选）", text: $hotwordID)

                    HStack(spacing: 12) {
                        Link("腾讯云语音识别开通页", destination: URL(string: "https://console.cloud.tencent.com/asr")!)
                        Link("访问管理创建密钥", destination: URL(string: "https://console.cloud.tencent.com/cam/capi")!)
                    }
                    .font(.caption)

                    HStack(spacing: 10) {
                        Button(isSaving ? "正在保存…" : "保存并设为默认引擎") {
                            saveTencent()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isSaving || appID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || secretID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || secretKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        if tencentEngine?.isConfigured == true {
                            Label("钥匙串中已有腾讯云配置", systemImage: "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.green)
                        }
                    }
                    if !notice.isEmpty {
                        Text(notice)
                            .font(.caption)
                            .foregroundStyle(noticeIsError ? .red : .secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(8)
            }
        }
    }

    private var qwen3Pane: some View {
        GroupBox("本机 Qwen3 ASR") {
            VStack(alignment: .leading, spacing: 10) {
                Text("选择本机 Qwen3 识别模型时不会把听写音频发送到云端。模型大小约 2.5 GB，需要本机可用空间；下载与加载完成后才会切换为默认引擎。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    Image(systemName: "internaldrive")
                    Text(diskSpaceText)
                        .font(.callout)
                }
                .foregroundStyle(canDownloadQwen3 ? Color.primary : Color.orange)

                Text(qwen3ReadinessText)
                    .font(.callout)

                if let qwen3Progress {
                    ProgressView(value: max(0, min(1, qwen3Progress))) {
                        Text("模型下载进度")
                    }
                    .progressViewStyle(.linear)
                } else if isCheckingQwen3 {
                    ProgressView().controlSize(.small)
                }

                HStack(spacing: 10) {
                    Button(qwen3ActionTitle) {
                        startQwen3Download()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canDownloadQwen3 || isCheckingQwen3)

                    Button("刷新磁盘与状态") {
                        refreshDiskSpace()
                        refreshEngineReadiness()
                    }
                    .buttonStyle(.bordered)
                }

                if !notice.isEmpty {
                    Text(notice)
                        .font(.caption)
                        .foregroundStyle(noticeIsError ? .red : .secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(8)
        }
    }

    private var footer: some View {
        HStack {
            Text("任何设置都可以稍后在设置页修改。")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button("稍后完成") {
                completeOnboarding()
            }
            .buttonStyle(.bordered)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
    }

    private var tencentEngine: TranscriptionEnginePlugin? {
        pluginManager.transcriptionEngine(for: tencentProviderID)
    }

    private var qwen3Engine: TranscriptionEnginePlugin? {
        pluginManager.transcriptionEngine(for: qwen3ProviderID)
    }

    private var canDownloadQwen3: Bool {
        guard let bytes = availableDiskBytes else { return false }
        return bytes >= qwen3DownloadReserveBytes
    }

    private var diskSpaceText: String {
        guard let bytes = availableDiskBytes else { return "无法读取可用磁盘空间" }
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useGB]
        formatter.countStyle = .file
        let free = formatter.string(fromByteCount: bytes)
        return canDownloadQwen3 ? "本机可用空间：\(free)（建议至少 2.8 GB）" : "本机可用空间：\(free)，不足 2.8 GB，请先释放磁盘空间"
    }

    private var qwen3ReadinessText: String {
        if qwen3Engine?.isConfigured == true {
            return "本机 Qwen3 模型已就绪，可以完成配置。"
        }
        return "当前状态：\(qwen3Activity)"
    }

    private var qwen3ActionTitle: String {
        if qwen3Engine?.isConfigured == true { return "使用已就绪的 Qwen3" }
        if isCheckingQwen3 { return "正在准备…" }
        return "下载并启用 Qwen3"
    }

    private func defaultEngineChoice() -> EngineChoice {
        if pluginManager.transcriptionEngine(for: tencentProviderID)?.isConfigured == true {
            return .tencent
        }
        if pluginManager.transcriptionEngine(for: qwen3ProviderID)?.isConfigured == true {
            return .qwen3
        }
        return .tencent
    }

    private func refreshDiskSpace() {
        let url = URL(fileURLWithPath: NSHomeDirectory())
        if let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
           let count = values.volumeAvailableCapacityForImportantUsage {
            availableDiskBytes = count
            return
        }
        let attributes = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory())
        availableDiskBytes = (attributes?[.systemFreeSize] as? NSNumber)?.int64Value
    }

    private func refreshEngineReadiness() {
        if let engine = pluginManager.transcriptionEngine(for: qwen3ProviderID) {
            let activity = (engine as? any PluginSettingsActivityReporting)?.currentSettingsActivity
            qwen3Progress = activity?.progress
            if activity?.isError == true {
                qwen3Activity = activity?.message ?? "Qwen3 模型准备失败"
            } else if engine.isConfigured {
                qwen3Activity = "已就绪"
            } else if let activity {
                qwen3Activity = activity.message
            } else {
                qwen3Activity = "尚未下载"
            }
        } else {
            qwen3Activity = "Qwen3 插件未加载"
            qwen3Progress = nil
        }
    }

    private func ensurePluginEnabled(pluginID: String) {
        guard pluginManager.loadedPlugins.contains(where: { $0.manifest.id == pluginID }) else { return }
        if pluginManager.loadedPlugins.first(where: { $0.manifest.id == pluginID })?.isEnabled == false {
            pluginManager.setPluginEnabled(pluginID, enabled: true)
        }
    }

    private func saveTencent() {
        let cleanAppID = appID.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSecretID = secretID.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSecretKey = secretKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanHotword = hotwordID.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !cleanAppID.isEmpty, cleanAppID.utf8.allSatisfy({ (48...57).contains($0) }) else {
            notice = "AppID 必须是纯数字。"
            noticeIsError = true
            return
        }
        guard !cleanSecretID.isEmpty, cleanSecretID.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) }) else {
            notice = "SecretID 格式不正确。"
            noticeIsError = true
            return
        }
        guard !cleanSecretKey.isEmpty, cleanSecretKey.utf8.allSatisfy({ (33...126).contains($0) }) else {
            notice = "SecretKey 格式不正确。"
            noticeIsError = true
            return
        }
        guard cleanHotword.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95 }) else {
            notice = "热词表 ID 只能包含字母、数字、- 或 _。"
            noticeIsError = true
            return
        }

        isSaving = true
        defer { isSaving = false }
        struct Credentials: Codable {
            let appID: String
            let secretID: String
            let secretKey: String
        }
        do {
            let data = try JSONEncoder().encode(Credentials(appID: cleanAppID, secretID: cleanSecretID, secretKey: cleanSecretKey))
            guard let json = String(data: data, encoding: .utf8) else { throw KeychainError.saveFailed(-1) }
            try KeychainService.save(key: json, service: "\(tencentPluginID).\(tencentCredentialKey)")
            UserDefaults.standard.set(cleanHotword, forKey: tencentHotwordDefaultsKey)
            appID = ""
            secretID = ""
            secretKey = ""
            hotwordID = ""

            ensurePluginEnabled(pluginID: tencentPluginID)
            if let engine = tencentEngine {
                modelManager.selectModel(tencentProviderID, modelId: tencentModelID)
                settings.languageSelection = .auto
                if engine.selectedModelId != tencentModelID || !engine.isConfigured {
                    notice = "凭据已保存到本机钥匙串，但腾讯云插件尚未就绪；重新打开本页或到设置页确认插件已启用后生效。"
                    noticeIsError = false
                } else {
                    notice = "已保存到本机钥匙串并设为默认引擎。未进行联网验证，请用一条真实听写确认可用。"
                    noticeIsError = false
                }
            } else {
                notice = "凭据已保存到本机钥匙串。腾讯云插件尚未加载；插件启用后会自动读取本机凭据，再回到这里完成切换。"
                noticeIsError = false
            }
        } catch {
            appID = ""
            secretID = ""
            secretKey = ""
            hotwordID = ""
            notice = "凭据未保存：写入本机钥匙串失败，请检查钥匙串权限后重试。"
            noticeIsError = true
        }
    }

    private func startQwen3Download() {
        refreshDiskSpace()
        guard canDownloadQwen3 else {
            notice = "磁盘空间不足，未启动下载。"
            noticeIsError = true
            return
        }
        ensurePluginEnabled(pluginID: qwen3ManifestID)
        guard let engine = qwen3Engine else {
            qwen3Activity = "Qwen3 插件尚未加载，请确认内置插件已启用。"
            notice = qwen3Activity
            noticeIsError = true
            return
        }
        if engine.isConfigured {
            activateQwen3(engine)
            return
        }
        notice = ""
        noticeIsError = false
        isCheckingQwen3 = true
        if !modelManager.startModelLoad(qwen3ModelID, of: engine) {
            engine.selectModel(qwen3ModelID)
        }
        qwen3Task?.cancel()
        qwen3Task = Task {
            for _ in 0..<3600 {
                if Task.isCancelled { return }
                await MainActor.run {
                    refreshEngineReadiness()
                    if let readyEngine = qwen3Engine, readyEngine.isConfigured {
                        activateQwen3(readyEngine)
                        isCheckingQwen3 = false
                        qwen3Task?.cancel()
                    } else if (qwen3Engine as? any PluginSettingsActivityReporting)?.currentSettingsActivity?.isError == true {
                        notice = qwen3Activity
                        noticeIsError = true
                        isCheckingQwen3 = false
                        qwen3Task?.cancel()
                    }
                }
                if !isCheckingQwen3 { return }
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }

    private func activateQwen3(_ engine: TranscriptionEnginePlugin) {
        guard engine.isConfigured else {
            notice = "Qwen3 尚未真正就绪，未切换默认引擎。"
            noticeIsError = true
            return
        }
        modelManager.selectModel(qwen3ProviderID, modelId: qwen3ModelID)
        settings.languageSelection = .auto
        qwen3Activity = "已就绪"
        notice = "Qwen3 模型已就绪并设为默认引擎。"
        noticeIsError = false
    }

    private func completeOnboarding() {
        qwen3Task?.cancel()
        UserDefaults.standard.set(true, forKey: onboardingCompletionKey)
        HomeViewModel.shared.completeSetupWizard()
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            ManagedAppWindowOpener.shared.open(id: "settings")
        }
    }
}

enum SetupWizardParakeetRecommendation {
    static let providerId = "parakeet"
    static let manifestId = "com.typewhisper.parakeet"
    static func preferredModelId(from models: [PluginModelInfo]) -> String? { nil }
}

enum SetupWizardDefaultHotkey {
    struct Resolution: Equatable {
        let shouldApply: Bool
        let blockedReason: BlockingReason?
    }
    enum BlockingReason: Equatable { case existingTriggerHotkey, conflictingSlot(HotkeySlotType) }
    static let triggerSlots: [HotkeySlotType] = [.hybrid, .pushToTalk, .toggle]
    static let fnHotkey = UnifiedHotkey(keyCode: 0, modifierFlags: 0, isFn: true)
    static let optionSpaceHotkey = UnifiedHotkey(keyCode: 49, modifierFlags: NSEvent.ModifierFlags.option.rawValue, isFn: false)
    static func recommendedHybridHotkey(accessibilityGranted: Bool) -> UnifiedHotkey { optionSpaceHotkey }
    static func resolve(existingTriggerHotkeys: [HotkeySlotType: [UnifiedHotkey]], conflictingSlot: HotkeySlotType?) -> Resolution {
        if triggerSlots.contains(where: { !(existingTriggerHotkeys[$0] ?? []).isEmpty }) {
            return Resolution(shouldApply: false, blockedReason: .existingTriggerHotkey)
        }
        if let conflictingSlot { return Resolution(shouldApply: false, blockedReason: .conflictingSlot(conflictingSlot)) }
        return Resolution(shouldApply: true, blockedReason: nil)
    }
}

enum SetupWizardEngineSelection {
    static func preferredProviderId(selectedProviderId: String?, selectedEngineReady: Bool, readyLocalProviderId: String?, appleSpeechAvailable: Bool) -> String? {
        if readyLocalProviderId != nil, selectedProviderId == SetupWizardAppleSpeechFallback.providerId { return readyLocalProviderId }
        if selectedEngineReady { return selectedProviderId }
        if readyLocalProviderId != nil { return readyLocalProviderId }
        if appleSpeechAvailable { return SetupWizardAppleSpeechFallback.providerId }
        return nil
    }
}

enum SetupWizardAppleSpeechFallback {
    static let providerId = AppleSpeechModelSelection.providerId
    static let manifestId = AppleSpeechModelSelection.manifestId
    static func preferredModelId(from models: [PluginModelInfo], spokenLanguage: String? = nil, localeIdentifier: String = Locale.current.identifier, languageCode: String? = Locale.current.language.languageCode?.identifier) -> String? {
        if let spokenLanguage, spokenLanguage != languageCode, let id = AppleSpeechModelSelection.preferredModelId(from: models, localeIdentifier: spokenLanguage, languageCode: spokenLanguage, fallbackToFirst: false) { return id }
        return AppleSpeechModelSelection.preferredModelId(from: models, localeIdentifier: localeIdentifier, languageCode: languageCode)
    }
}

enum SetupWizardRecommendationUnavailableReason: Equatable {
    case appleSiliconOnly, marketplaceUnavailable, offline
    var title: String { "Unavailable" }
    var message: String { "Unavailable" }
}

struct SetupWizardTestedSelection: Codable, Equatable {
    let providerId: String
    let modelId: String?
    static func decode(_ data: Data) -> [Self] { (try? JSONDecoder().decode([Self].self, from: data)) ?? [] }
}

struct SetupWizardReadiness {
    let canPrepareEngine: Bool
    let microphoneGranted: Bool
    var canCompleteSetup: Bool { canPrepareEngine && microphoneGranted }
    func hasSuccessfulTest(for selection: SetupWizardTestedSelection?, testedSelections: [SetupWizardTestedSelection]) -> Bool {
        guard canCompleteSetup, let selection else { return false }
        return testedSelections.contains(selection)
    }
}

struct SetupWizardTrialSignal {
    private var recordingSelection: SetupWizardTestedSelection?
    private var insertionIDAtRecordingStart: UUID?
    private var enteredInsertingFromProcessing = false
    mutating func reset() { recordingSelection = nil; insertionIDAtRecordingStart = nil; enteredInsertingFromProcessing = false }
    mutating func observe(oldState: DictationViewModel.State, newState: DictationViewModel.State, selection: SetupWizardTestedSelection?, completedInsertion: DictationInsertionCompletion? = nil) -> SetupWizardTestedSelection? {
        if newState == .recording { reset(); recordingSelection = selection; insertionIDAtRecordingStart = completedInsertion?.id }
        else if selection != recordingSelection { reset() }
        let evaluation = Self.evaluate(oldState: oldState, newState: newState, enteredInsertingFromProcessing: enteredInsertingFromProcessing)
        enteredInsertingFromProcessing = evaluation.enteredInsertingFromProcessing
        let completedSelection: SetupWizardTestedSelection?
        if evaluation.granted, let recordingSelection, let completedInsertion, completedInsertion.id != insertionIDAtRecordingStart, completedInsertion.providerId == recordingSelection.providerId, completedInsertion.modelId == recordingSelection.modelId { completedSelection = recordingSelection } else { completedSelection = nil }
        if case .idle = newState { reset() }
        if case .error = newState { reset() }
        return completedSelection
    }
    static func evaluate(oldState: DictationViewModel.State, newState: DictationViewModel.State, enteredInsertingFromProcessing: Bool) -> (granted: Bool, enteredInsertingFromProcessing: Bool) {
        if oldState == .inserting, newState == .inserting { return (false, enteredInsertingFromProcessing) }
        if oldState == .processing, newState == .inserting { return (false, true) }
        guard oldState == .inserting else { return (false, enteredInsertingFromProcessing) }
        if case .idle = newState { return (enteredInsertingFromProcessing, false) }
        return (false, false)
    }
}

enum SetupWizardRecommendationAvailability: Equatable {
    case ready, setupRequired, installState(PluginRegistryService.InstallState), installAvailable, loading, unavailable(SetupWizardRecommendationUnavailableReason)
    var allowsActivation: Bool { switch self { case .ready, .setupRequired, .installAvailable: true; default: false } }
    static func resolve(manifestId: String, isInstalled: Bool, isReady: Bool, registryPlugin: RegistryPlugin?, installState: PluginRegistryService.InstallState?, fetchState: PluginRegistryService.FetchState, modelIsDownloaded: Bool = false, isOffline: Bool = false, architecture: String = RuntimeArchitecture.current) -> SetupWizardRecommendationAvailability {
        if manifestId == SetupWizardParakeetRecommendation.manifestId, architecture != "arm64" { return .unavailable(.appleSiliconOnly) }
        if isReady { return .ready }
        if isOffline, !(isInstalled && modelIsDownloaded) { return .unavailable(.offline) }
        if isInstalled { return .setupRequired }
        if let installState { return .installState(installState) }
        if registryPlugin != nil { return .installAvailable }
        switch fetchState { case .idle, .loading: return .loading; case .loaded, .error(_): return .unavailable(.marketplaceUnavailable) }
    }
}
