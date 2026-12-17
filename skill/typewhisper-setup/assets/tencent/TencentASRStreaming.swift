import Foundation
import TypeWhisperPluginSDK

private struct TencentSentence: Decodable, Sendable {
    let sentence: String
    let sentence_id: Int
    let sentence_type: Int
}

private struct TencentReply: Decodable, Sendable {
    let code: Int
    let final: Int?
    let sentences: TencentSentences?
    let result: TencentStandardResult?
}

private struct TencentStandardResult: Decodable, Sendable {
    let index: Int?
    let slice_type: Int?
    let voice_text_str: String?
    let start_time: Int?
    let end_time: Int?

    var timedSegment: PluginTranscriptionSegment? {
        guard slice_type == 2, let text = voice_text_str,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let start = start_time, let end = end_time, start >= 0, end > start else { return nil }
        return PluginTranscriptionSegment(text: text, start: Double(start) / 1000, end: Double(end) / 1000)
    }
}

private struct TencentSentences: Decodable, Sendable {
    let sentence_list: [TencentSentence]
}

actor TencentASRSession: LiveTranscriptionSession {
    private let socket: URLSessionWebSocketTask
    private let progress: @Sendable (String) -> Bool
    private let accelerated: Bool
    private let hy: Bool
    private let clock = ContinuousClock()
    private var nextAudioSend: ContinuousClock.Instant?
    private var reader: Task<PluginTranscriptionResult, Error>?
    private var sendTail: Task<Void, Error>?
    private var pending = Data()
    private var finished = false
    private var appending = false
    private var sampleCount = 0

    private init(socket: URLSessionWebSocketTask, accelerated: Bool, hy: Bool, progress: @escaping @Sendable (String) -> Bool) {
        self.socket = socket
        self.accelerated = accelerated
        self.hy = hy
        self.progress = progress
    }

    static func connect(
        configuration: TencentRequestConfiguration,
        prompt: String?,
        customizationId: String? = nil,
        hy: Bool = false,
        progress: @escaping @Sendable (String) -> Bool
    ) async throws -> TencentASRSession {
        let url = try TencentASRSigning.url(configuration: configuration, prompt: prompt, customizationId: customizationId, hy: hy)
        let socket = URLSession.shared.webSocketTask(with: url)
        socket.resume()
        let watchdog = Task {
            try await Task.sleep(for: .seconds(15))
            socket.cancel(with: .goingAway, reason: nil)
        }
        defer { watchdog.cancel() }
        do {
            let response = try decode(try await socket.receive())
            guard response.code == 0 else { throw TencentASRError.service(response.code) }
            let session = TencentASRSession(socket: socket, accelerated: configuration.accelerated, hy: hy, progress: progress)
            await session.startReader()
            return session
        } catch {
            socket.cancel(with: .goingAway, reason: nil)
            throw TencentASRError.redacting(error)
        }
    }

    private static func decode(_ message: URLSessionWebSocketTask.Message) throws -> TencentReply {
        guard case let .string(text) = message, let data = text.data(using: .utf8) else {
            throw TencentASRError.invalidResponse
        }
        return try JSONDecoder().decode(TencentReply.self, from: data)
    }

    private func startReader() {
        let socket = self.socket
        let progress = self.progress
        let hy = self.hy
        reader = Task {
            var sentences: [Int: String] = [:]
            var stableSegments: [Int: PluginTranscriptionSegment] = [:]
            do {
                while true {
                    let reply = try Self.decode(try await socket.receive())
                    guard reply.code == 0 else { throw TencentASRError.service(reply.code) }
                    for sentence in reply.sentences?.sentence_list ?? [] {
                        sentences[sentence.sentence_id] = sentence.sentence
                    }
                    if hy, let result = reply.result, [0, 1, 2].contains(result.slice_type ?? -1) {
                        guard let index = result.index, let text = result.voice_text_str else { throw TencentASRError.invalidResponse }
                        sentences[index] = text
                        if result.slice_type == 2 { stableSegments[index] = result.timedSegment }
                    }
                    let indices = sentences.keys.sorted()
                    let text = indices.compactMap { sentences[$0] }.joined()
                    if !text.isEmpty && !progress(text) { throw CancellationError() }
                    if reply.final == 1 {
                        let segments = indices.compactMap { index -> PluginTranscriptionSegment? in
                            guard let segment = stableSegments[index], segment.text == sentences[index] else { return nil }
                            return segment
                        }
                        // Incomplete timing must not make part of the transcript disappear in speaker view.
                        return PluginTranscriptionResult(text: text, segments: segments.map(\.text).joined() == text ? segments : [])
                    }
                }
            } catch {
                socket.cancel(with: .goingAway, reason: nil)
                throw TencentASRError.redacting(error)
            }
        }
    }

    private func enqueue(_ message: URLSessionWebSocketTask.Message) -> Task<Void, Error> {
        let previous = sendTail
        let socket = self.socket
        let nanosecondsPerByte: Int64 = accelerated ? 6_250 : 31_250
        let clock = self.clock
        let next = Task {
            try await previous?.value
            if case let .data(audio) = message {
                let pace = Duration.nanoseconds(Int64(audio.count) * nanosecondsPerByte)
                let deadline = (self.nextAudioSend ?? clock.now).advanced(by: pace)
                let lag = clock.now.duration(to: deadline)
                if lag > .zero { try await clock.sleep(for: lag) }
                self.nextAudioSend = max(deadline, clock.now)
            }
            let watchdog = Task {
                try await Task.sleep(for: .seconds(15))
                socket.cancel(with: .goingAway, reason: nil)
            }
            defer { watchdog.cancel() }
            do {
                try await socket.send(message)
            } catch {
                throw TencentASRError.redacting(error)
            }
        }
        sendTail = next
        return next
    }

    func appendAudio(samples: [Float]) async throws {
        guard !finished, !appending else { throw TencentASRError.invalidResponse }
        sampleCount += samples.count
        if hy && sampleCount > 16_000 * 300 { throw TencentASRError.durationLimit }
        appending = true
        defer { appending = false }
        for sample in samples {
            var value = Int16(max(-1, min(1, sample)) * 32767).littleEndian
            withUnsafeBytes(of: &value) { pending.append(contentsOf: $0) }
        }
        while pending.count >= 6400 {
            let length = 6_400
            let send = enqueue(.data(pending.prefix(length)))
            pending.removeFirst(length)
            try await send.value
        }
    }

    func finish() async throws -> PluginTranscriptionResult {
        guard !finished, !appending, let reader else { throw TencentASRError.invalidResponse }
        finished = true
        if !pending.isEmpty { _ = enqueue(.data(pending)); pending.removeAll() }
        let finalSend = enqueue(.string("{\"type\":\"end\"}"))
        let socket = self.socket
        return try await withTaskCancellationHandler {
            try await finalSend.value
            let watchdog = Task {
                try await Task.sleep(for: .seconds(15))
                socket.cancel(with: .goingAway, reason: nil)
            }
            defer { watchdog.cancel() }
            let result = try await reader.value
            socket.cancel(with: .normalClosure, reason: nil)
            return result
        } onCancel: {
            finalSend.cancel()
            reader.cancel()
            socket.cancel(with: .goingAway, reason: nil)
        }
    }

    func cancel() async {
        finished = true
        sendTail?.cancel()
        reader?.cancel()
        socket.cancel(with: .goingAway, reason: nil)
    }
}

actor TencentASRSegmentedSession: LiveTranscriptionSession {
    private let prompt: String?
    private let configuration: TencentRequestConfiguration
    private let progress: @Sendable (String) -> Bool
    private let segmentLimit: Int
    private let customizationId: String?
    private var session: TencentASRSession?
    private var bufferedSamples: [Float] = []
    private var busy = false
    private var finished = false
    private var cancelled = false

    private init(configuration: TencentRequestConfiguration, prompt: String?, customizationId: String?, segmentLimit: Int, progress: @escaping @Sendable (String) -> Bool) {
        self.prompt = prompt
        self.customizationId = customizationId
        self.configuration = configuration
        self.segmentLimit = segmentLimit
        self.progress = progress
    }

    static func connect(configuration: TencentRequestConfiguration, prompt: String?, customizationId: String, segmentLimit: Int = 16_000 * 300,
                        progress: @escaping @Sendable (String) -> Bool) async throws -> TencentASRSegmentedSession {
        guard segmentLimit > 0, segmentLimit <= 16_000 * 300 else { throw TencentASRError.invalidResponse }
        let wrapper = TencentASRSegmentedSession(configuration: configuration, prompt: prompt, customizationId: customizationId, segmentLimit: segmentLimit, progress: progress)
        try await wrapper.openInitialSession()
        return wrapper
    }

    private func openInitialSession() async throws {
        let progress = self.progress
        let newSession = try await TencentASRSession.connect(configuration: configuration, prompt: prompt, hy: true) { text in
            progress(text)
        }
        if cancelled || Task.isCancelled {
            await newSession.cancel()
            throw CancellationError()
        }
        session = newSession
    }

    func appendAudio(samples: [Float]) async throws {
        guard !finished, !busy else { throw TencentASRError.invalidResponse }
        busy = true
        defer { busy = false }
        bufferedSamples.append(contentsOf: samples)
        if bufferedSamples.count > segmentLimit, let current = session {
            session = nil
            await current.cancel()
        } else if let current = session {
            try await current.appendAudio(samples: samples)
        }
        guard !cancelled else { throw CancellationError() }
        try Task.checkCancellation()
    }

    func finish() async throws -> PluginTranscriptionResult {
        guard !finished, !busy else { throw TencentASRError.invalidResponse }
        finished = true
        if let session { return try await session.finish() }
        let hy = bufferedSamples.count <= 16_000 * 300
        guard hy || customizationId != nil else { throw TencentASRError.missingCustomization }
        let replay = try await TencentASRSession.connect(configuration: configuration, prompt: prompt, customizationId: hy ? nil : customizationId, hy: hy, progress: progress)
        if cancelled || Task.isCancelled {
            await replay.cancel()
            throw CancellationError()
        }
        session = replay
        for offset in stride(from: 0, to: bufferedSamples.count, by: 3200) {
            guard !cancelled else { throw CancellationError() }
            try Task.checkCancellation()
            let end = min(offset + 3200, bufferedSamples.count)
            try await replay.appendAudio(samples: Array(bufferedSamples[offset..<end]))
        }
        return try await replay.finish()
    }

    func cancel() async {
        finished = true
        cancelled = true
        await session?.cancel()
    }
}

