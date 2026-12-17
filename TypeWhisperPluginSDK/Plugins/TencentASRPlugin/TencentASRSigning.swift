import CommonCrypto
import Foundation
import TypeWhisperPluginSDK

enum TencentASRError: LocalizedError {
    case credentials, invalidResponse, service(Int), transport(Int), durationLimit, missingCustomization

    var errorDescription: String? {
        switch self {
        case .credentials: "请在腾讯云插件设置中保存有效的 AppID、SecretID 和 SecretKey"
        case .invalidResponse: "腾讯云实时识别的响应或音频状态不符合预期"
        case .service(let code): "腾讯云语音识别错误码 \(code)"
        case .transport(let code): "腾讯云实时语音连接失败，网络错误码 \(code)"
        case .durationLimit: "混元 ASR 单次最长 5 分钟，可改用本机会议转录"
        case .missingCustomization: "请先填入已上线的腾讯云个人自学习模型 ID"
        }
    }

    static func redacting(_ error: Error) -> Error {
        if error is CancellationError || error is Self { return error }
        if error is DecodingError { return Self.invalidResponse }
        return Self.transport((error as NSError).code)
    }
}

struct TencentCredentials: Codable, Sendable {
    let appID: String
    let secretID: String
    let secretKey: String

    var valid: Bool {
        !appID.isEmpty && appID.utf8.allSatisfy { (48...57).contains($0) } &&
            !secretID.isEmpty && secretID.utf8.allSatisfy(Self.isAlphaNumeric) &&
            !secretKey.isEmpty && secretKey.utf8.allSatisfy { (33...126).contains($0) }
    }

    static func isAlphaNumeric(_ byte: UInt8) -> Bool {
        (48...57).contains(byte) || (65...90).contains(byte) || (97...122).contains(byte)
    }
}

struct TencentRequestConfiguration: Sendable {
    let credentials: TencentCredentials
    let hotwordID: String
    let customizationID: String
    let allowPersonalReplay: Bool
    let accelerated: Bool

    static func validIdentifier(_ value: String) -> Bool {
        value.utf8.allSatisfy { TencentCredentials.isAlphaNumeric($0) || $0 == 45 || $0 == 95 }
    }
}

enum TencentASRSigning {
    static let engineModelType = "16k_zh_en_2.0"
    static let hyEngineModelType = "Hy-ASR"
    private static let hostname = "asr.cloud.tencent.com"

    private static func hotwords(from prompt: String?) -> String? {
        let text = prompt?.components(separatedBy: .newlines).joined(separator: ",")
        let terms = PluginDictionaryTerms.terms(fromPrompt: text).filter { term in
            term.count <= 30 && !term.contains(where: \.isWhitespace) &&
                term.unicodeScalars.filter { (0x3400...0x9fff).contains(Int($0.value)) }.count <= 10 &&
                !term.contains("|")
        }
        let output = terms.prefix(128).map { $0 + "|5" }.joined(separator: ",")
        return output.isEmpty ? nil : output
    }

    static func url(
        configuration: TencentRequestConfiguration,
        prompt: String?,
        customizationId: String?,
        hy: Bool
    ) throws -> URL {
        let credentials = configuration.credentials
        let now = Int(Date().timeIntervalSince1970)
        var parameters: [String: String] = [
            "engine_model_type": hy ? hyEngineModelType : engineModelType,
            "expired": String(now + 300),
            "nonce": String(Int.random(in: 1...2_147_483_647)),
            "secretid": credentials.secretID,
            "timestamp": String(now),
            "voice_format": "1",
            "voice_id": UUID().uuidString,
            "needvad": "1"
        ]
        if hy {
            if !configuration.hotwordID.isEmpty { parameters["hotword_id"] = configuration.hotwordID }
        } else {
            parameters["result_mod"] = "1"
            parameters["customization_id"] = customizationId
            parameters["hotword_list"] = hotwords(from: prompt)
        }
        return try signedURL(parameters: parameters, credentials: credentials)
    }

    private static func signedURL(parameters: [String: String], credentials: TencentCredentials) throws -> URL {
        let sorted = parameters.sorted { $0.key < $1.key }
        let query = sorted.map { "\($0.key)=\($0.value)" }.joined(separator: "&")
        let path = "/asr/v2/\(credentials.appID)"
        let message = "\(hostname)\(path)?\(query)"
        var digest = [UInt8](repeating: 0, count: Int(CC_SHA1_DIGEST_LENGTH))
        credentials.secretKey.withCString { key in
            message.withCString { text in
                CCHmac(CCHmacAlgorithm(kCCHmacAlgSHA1), key, credentials.secretKey.utf8.count,
                       text, message.utf8.count, &digest)
            }
        }
        var parts = URLComponents()
        parts.scheme = "wss"
        parts.host = hostname
        parts.path = path
        parts.queryItems = sorted.map { URLQueryItem(name: $0.key, value: $0.value) }
            + [URLQueryItem(name: "signature", value: Data(digest).base64EncodedString())]
        parts.percentEncodedQuery = parts.percentEncodedQuery?
            .replacingOccurrences(of: "+", with: "%2B")
            .replacingOccurrences(of: "/", with: "%2F")
        guard let url = parts.url else { throw TencentASRError.invalidResponse }
        return url
    }
}
