import Foundation
import Security
import SwiftUI
import TypeWhisperPluginSDK

@objc(TencentASRPlugin)
final class TencentASRPlugin: NSObject, LiveTranscriptionCapablePlugin,
    LiveTranscriptionProgressModeProviding, DictionaryTermsCapabilityProviding,
    DictionaryTermsBudgetProviding, @unchecked Sendable {
    static let pluginId = "local.tencentcloud.asr"
    static let pluginName = "腾讯云实时语音识别"
    static let generalModelId = TencentASRSigning.engineModelType
    static let personalModelId = "16k_zh_en_2.0:personal"
    static let hyModelId = TencentASRSigning.hyEngineModelType
    private static let selectedModelKey = "selectedModel"
    private static let credentialKey = "account-v1"

    private let lock = NSLock()
    private var host: HostServices?
    private var modelId = TencentASRPlugin.hyModelId

    required override init() { super.init() }

    func activate(host: HostServices) {
        let saved = host.userDefault(forKey: Self.selectedModelKey) as? String
        lock.withLock {
            self.host = host
            modelId = saved.flatMap(currentModelId(forModelId:)) ?? Self.hyModelId
        }
        host.notifyCapabilitiesChanged()
    }

    func deactivate() {
        lock.withLock { host = nil }
    }

    private var activeHost: HostServices? { lock.withLock { host } }
    var selectedModelId: String? { lock.withLock { modelId } }
    var providerId: String { "tencent-cloud-asr" }
    var providerDisplayName: String { Self.pluginName }
    var isConfigured: Bool { (try? configuration()) != nil }
    var supportsTranslation: Bool { false }
    var supportsStreaming: Bool { true }
    var supportedLanguages: [String] { ["zh", "en", "yue"] }
    var dictionaryTermsSupport: DictionaryTermsSupport { .supported }
    var dictionaryTermsBudget: DictionaryTermsBudget { .init(maxCharsPerTerm: 30, maxWordsPerTerm: 1) }
    var liveTranscriptionProgressMode: LiveTranscriptionProgressMode { .completeSnapshot }

    var transcriptionModels: [PluginModelInfo] {
        [
            PluginModelInfo(id: Self.hyModelId, displayName: "腾讯云混元 ASR 3.0（正式版）"),
            PluginModelInfo(id: Self.generalModelId, displayName: "腾讯云中英粤大模型 2.0（通用）"),
            PluginModelInfo(id: Self.personalModelId, displayName: "腾讯云中英粤大模型 2.0（个人自学习）")
        ]
    }

    @objc(currentModelIdForModelId:)
    func currentModelId(forModelId modelId: String) -> String? {
        switch modelId {
        case "Hy-ASR-3.0-preview", Self.hyModelId: Self.hyModelId
        case Self.generalModelId, Self.personalModelId: modelId
        default: nil
        }
    }

    func selectModel(_ modelId: String) {
        guard let model = currentModelId(forModelId: modelId) else { return }
        let active = lock.withLock {
            self.modelId = model
            return host
        }
        active?.setUserDefault(model, forKey: Self.selectedModelKey)
        active?.notifyCapabilitiesChanged()
    }

    @MainActor var settingsView: AnyView? { AnyView(TencentASRSettings(plugin: self)) }

    func option<T>(_ key: String, fallback: T) -> T {
        activeHost?.userDefault(forKey: key) as? T ?? fallback
    }

    func saveAccount(_ credentials: TencentCredentials) throws {
        guard credentials.valid else { throw TencentASRError.credentials }
        let json = try JSONEncoder().encode(credentials)
        let jsonString = String(decoding: json, as: UTF8.self)
        if let activeHost {
            try activeHost.storeSecret(key: Self.credentialKey, value: jsonString)
            activeHost.notifyCapabilitiesChanged()
        } else {
            try Self.saveHostKeychainSecret(jsonString, serviceSuffix: "\(Self.pluginId).\(Self.credentialKey)")
        }
    }

    func saveOptions(hotwordID: String, customizationID: String, replay: Bool, speed: Bool) throws {
        guard let activeHost else { throw TencentASRError.credentials }
        guard TencentRequestConfiguration.validIdentifier(hotwordID),
              TencentRequestConfiguration.validIdentifier(customizationID) else {
            throw TencentASRError.invalidResponse
        }
        guard !replay || !customizationID.isEmpty else { throw TencentASRError.missingCustomization }
        activeHost.setUserDefault(hotwordID, forKey: "hotwordId")
        activeHost.setUserDefault(customizationID, forKey: "customizationId")
        activeHost.setUserDefault(replay, forKey: "allowPersonalReplay")
        activeHost.setUserDefault(speed, forKey: "accelerateTencentASR")
    }


    private static func hostKeychainFullService(suffix: String) -> String {
        #if DEBUG
        return "com.typewhisper.mac.dev.apikey.\(suffix)"
        #else
        return "com.typewhisper.mac.apikey.\(suffix)"
        #endif
    }

    private static func loadHostKeychainSecret(serviceSuffix: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: hostKeychainFullService(suffix: serviceSuffix),
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func saveHostKeychainSecret(_ value: String, serviceSuffix: String) throws {
        let fullService = hostKeychainFullService(suffix: serviceSuffix)
        let deleteQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: fullService
        ]
        SecItemDelete(deleteQuery as CFDictionary)
        guard let data = value.data(using: .utf8) else { return }
        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: fullService,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlocked
        ]
        let status = SecItemAdd(addQuery as CFDictionary, nil)
        if status != errSecSuccess { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }

    private func configuration() throws -> TencentRequestConfiguration {
        let host = activeHost
        let json: String?
        if let host {
            json = host.loadSecret(key: Self.credentialKey)
        } else {
            json = Self.loadHostKeychainSecret(serviceSuffix: "\(Self.pluginId).\(Self.credentialKey)")
        }
        guard let json,
              let value = try? JSONDecoder().decode(TencentCredentials.self, from: Data(json.utf8)),
              value.valid else { throw TencentASRError.credentials }
        let hotwordID: String
        let customizationID: String
        let allowPersonalReplay: Bool
        let accelerated: Bool
        if let host {
            hotwordID = host.userDefault(forKey: "hotwordId") as? String ?? ""
            customizationID = host.userDefault(forKey: "customizationId") as? String ?? ""
            allowPersonalReplay = host.userDefault(forKey: "allowPersonalReplay") as? Bool ?? false
            accelerated = host.userDefault(forKey: "accelerateTencentASR") as? Bool ?? false
        } else {
            let defaults = UserDefaults.standard
            hotwordID = defaults.string(forKey: "plugin.\(Self.pluginId).hotwordId") ?? ""
            customizationID = defaults.string(forKey: "plugin.\(Self.pluginId).customizationId") ?? ""
            allowPersonalReplay = defaults.bool(forKey: "plugin.\(Self.pluginId).allowPersonalReplay")
            accelerated = defaults.bool(forKey: "plugin.\(Self.pluginId).accelerateTencentASR")
        }
        return TencentRequestConfiguration(
            credentials: value,
            hotwordID: hotwordID,
            customizationID: customizationID,
            allowPersonalReplay: allowPersonalReplay,
            accelerated: accelerated
        )
    }

    private func selectedRequest(_ config: TencentRequestConfiguration) throws -> (hy: Bool, personal: String?) {
        let model = selectedModelId
        if model == Self.personalModelId {
            guard !config.customizationID.isEmpty else { throw TencentASRError.missingCustomization }
            return (false, config.customizationID)
        }
        return (model == Self.hyModelId, nil)
    }

    func createLiveTranscriptionSession(
        language: String?, translate: Bool, prompt: String?,
        onProgress: @Sendable @escaping (String) -> Bool
    ) async throws -> any LiveTranscriptionSession {
        let config = try configuration()
        let request = try selectedRequest(config)
        if request.hy && config.allowPersonalReplay && !config.customizationID.isEmpty {
            return try await TencentASRSegmentedSession.connect(
                configuration: config, prompt: prompt, customizationId: config.customizationID, progress: onProgress
            )
        }
        return try await TencentASRSession.connect(
            configuration: config, prompt: prompt, customizationId: request.personal, hy: request.hy, progress: onProgress
        )
    }

    func transcribe(audio: AudioData, language: String?, translate: Bool, prompt: String?) async throws -> PluginTranscriptionResult {
        try await transcribe(audio: audio, language: language, translate: translate, prompt: prompt, onProgress: { _ in true })
    }

    func transcribe(
        audio: AudioData, language: String?, translate: Bool, prompt: String?,
        onProgress: @Sendable @escaping (String) -> Bool
    ) async throws -> PluginTranscriptionResult {
        let config = try configuration()
        var request = try selectedRequest(config)
        if request.hy && audio.samples.count > 16_000 * 300 {
            guard config.allowPersonalReplay && !config.customizationID.isEmpty else { throw TencentASRError.durationLimit }
            request = (false, config.customizationID)
        }
        let session = try await TencentASRSession.connect(
            configuration: config, prompt: prompt, customizationId: request.personal, hy: request.hy, progress: onProgress
        )
        do {
            for offset in stride(from: 0, to: audio.samples.count, by: 3_200) {
                try Task.checkCancellation()
                let end = min(offset + 3_200, audio.samples.count)
                try await session.appendAudio(samples: Array(audio.samples[offset..<end]))
            }
            return try await session.finish()
        } catch {
            await session.cancel()
            throw error
        }
    }
}

private struct TencentASRSettings: View {
    let plugin: TencentASRPlugin
    @State private var appID = ""
    @State private var secretID = ""
    @State private var secretKey = ""
    @State private var hotwordID = ""
    @State private var customizationID = ""
    @State private var replay = false
    @State private var speed = false
    @State private var model = TencentASRPlugin.hyModelId
    @State private var notice = ""

    var body: some View {
        Form {
            Section("腾讯云语音识别鉴权") {
                Text(plugin.isConfigured ? "钥匙串中已有账户配置" : "尚未保存账户配置")
                SecureField("AppID", text: $appID)
                SecureField("SecretID", text: $secretID)
                SecureField("SecretKey", text: $secretKey)
                Button("保存到钥匙串", action: saveAccount)
            }
            Section("引擎和热词") {
                Picker("识别模型", selection: $model) {
                    ForEach(plugin.transcriptionModels, id: \.id) { item in
                        Text(item.displayName).tag(item.id)
                    }
                }
                TextField("混元热词表 ID（可选）", text: $hotwordID)
                TextField("2.0 个人自学习模型 ID（可选）", text: $customizationID)
                Toggle("允许超过 5 分钟的混元音频用 2.0 个人模型重识别", isOn: $replay)
                Toggle("使用实验性 5 倍速上传（需要实测）", isOn: $speed)
                Button("保存模型与识别设置", action: saveOptions)
            }
            Text(notice)
        }
        .padding()
        .onAppear(perform: loadOptions)
    }

    private func loadOptions() {
        model = plugin.selectedModelId ?? TencentASRPlugin.hyModelId
        hotwordID = plugin.option("hotwordId", fallback: "")
        customizationID = plugin.option("customizationId", fallback: "")
        replay = plugin.option("allowPersonalReplay", fallback: false)
        speed = plugin.option("accelerateTencentASR", fallback: false)
    }

    private func saveAccount() {
        defer {
            appID = ""
            secretID = ""
            secretKey = ""
        }
        do {
            let credentials = TencentCredentials(appID: trimmed(appID), secretID: trimmed(secretID), secretKey: trimmed(secretKey))
            try plugin.saveAccount(credentials)
            notice = "账户配置已保存。请用一条演示口述验收。"
        } catch {
            notice = "账户配置未保存。请核对输入格式和钥匙串权限。"
        }
    }

    private func saveOptions() {
        do {
            try plugin.saveOptions(hotwordID: trimmed(hotwordID), customizationID: trimmed(customizationID),
                                   replay: replay, speed: speed)
            plugin.selectModel(model)
            notice = "已保存模型与识别设置。"
        } catch {
            notice = error.localizedDescription
        }
    }

    private func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
