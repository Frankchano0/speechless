import Foundation

enum LocalMemoryError: LocalizedError {
    case inactive
    case unavailable
    case malformedVectors
    case incompatibleStore
    case changedEntry

    var errorDescription: String? {
        switch self {
        case .inactive: "本地记忆插件已停用。"
        case .unavailable: "本机 Ollama 嵌入接口不可用，请确认 Ollama 和嵌入模型已就绪。"
        case .malformedVectors: "Ollama 返回的嵌入向量格式无效。"
        case .incompatibleStore: "现有本地向量文件格式或模型不匹配，请保留原文件再排查。"
        case .changedEntry: "该记忆已被其他操作更新，请刷新后重试。"
        }
    }
}

final class NoEmbeddingRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

struct LocalEmbeddings: Sendable {
    static let model = "qwen3-embedding:0.6b"
    // 作者默认使用 11434。需要使用 Ollama 独立端口时，在受控的本地启动环境中设置完整嵌入地址。
    static let endpoint: URL = {
        let configured = ProcessInfo.processInfo.environment["TYPEWHISPER_OLLAMA_EMBED_URL"] ?? "http://127.0.0.1:11434/api/embed"
        guard let url = URL(string: configured), url.scheme == "http", url.host == "127.0.0.1",
              url.port != nil, url.path == "/api/embed", url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil else { return URL(string: "http://127.0.0.1:11434/api/embed")! }
        return url
    }()
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        config.connectionProxyDictionary = [:]
        return URLSession(configuration: config, delegate: NoEmbeddingRedirects(), delegateQueue: nil)
    }()

    private struct Request: Encodable {
        let model: String
        let input: [String]
    }

    private struct Response: Decodable {
        let embeddings: [[Double]]
    }

    static func embed(_ input: [String]) async throws -> [[Double]] {
        guard !input.isEmpty else { return [] }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(Request(model: model, input: input))
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw LocalMemoryError.unavailable }
        let vectors = try JSONDecoder().decode(Response.self, from: data).embeddings
        guard vectors.count == input.count,
              let dimensions = vectors.first?.count,
              dimensions > 0,
              vectors.allSatisfy({ $0.count == dimensions }) else { throw LocalMemoryError.malformedVectors }
        return try vectors.map { vector in
            let magnitude = sqrt(vector.reduce(0) { $0 + $1 * $1 })
            guard magnitude.isFinite, magnitude > 0 else { throw LocalMemoryError.malformedVectors }
            return vector.map { $0 / magnitude }
        }
    }
}
