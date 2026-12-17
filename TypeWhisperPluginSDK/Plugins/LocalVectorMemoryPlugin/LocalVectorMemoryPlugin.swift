import Foundation
import SwiftUI
import TypeWhisperPluginSDK

@objc(LocalVectorMemoryPlugin)
final class LocalVectorMemoryPlugin: NSObject, MemoryStoragePlugin, @unchecked Sendable {
    // 保留作者工作机上现有安装的插件标识，避免升级后出现两套互不兼容的记忆。
    static let pluginId = "com.frank.typewhisper.memory.local-vector"
    static let pluginName = "Local Vector Memory"
    let storageName = "Local Vector Memory"

    private struct Record: Codable {
        let entry: MemoryEntry
        let vector: [Double]
    }

    private struct FileData: Codable {
        let version: Int
        let model: String
        let records: [Record]
    }

    private struct LegacyRecord: Codable {
        let embedding: [Double]
        let entry: MemoryEntry
        let embeddingModel: String
    }

    private let lock = NSLock()
    private var records: [UUID: Record] = [:]
    private var file: URL?
    private var generation = UUID()
    private var activationError: (any Error)?

    var isReady: Bool { lock.withLock { file != nil && activationError == nil } }
    var memoryCount: Int { lock.withLock { records.count } }

    required override init() { super.init() }

    func activate(host: HostServices) {
        activate(directory: host.pluginDataDirectory)
    }

    func activate(directory: URL) {
        lock.withLock {
            generation = UUID()
            file = nil
            records = [:]
            activationError = nil
            do {
                try FileManager.default.createDirectory(
                    at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
                )
                let destination = directory.appendingPathComponent("vectors.json")
                if FileManager.default.fileExists(atPath: destination.path) {
                    let raw = try Data(contentsOf: destination)
                    if let data = try? JSONDecoder.memoryDecoder.decode(FileData.self, from: raw) {
                        let dimensions = data.records.first?.vector.count
                        guard data.version == 1, data.model == LocalEmbeddings.model,
                              Set(data.records.map(\.entry.id)).count == data.records.count,
                              data.records.allSatisfy({ !$0.vector.isEmpty && $0.vector.count == dimensions }) else {
                            throw LocalMemoryError.incompatibleStore
                        }
                        records = Dictionary(uniqueKeysWithValues: data.records.map { ($0.entry.id, $0) })
                    } else {
                        let legacy = try JSONDecoder.memoryDecoder.decode([LegacyRecord].self, from: raw)
                        let dimensions = legacy.first?.embedding.count
                        guard !legacy.isEmpty, legacy.allSatisfy({ $0.embeddingModel == LocalEmbeddings.model &&
                            !$0.embedding.isEmpty && $0.embedding.count == dimensions }),
                            Set(legacy.map(\.entry.id)).count == legacy.count else {
                            throw LocalMemoryError.incompatibleStore
                        }
                        // 迁移前先把旧格式原样写到独立备份；绝不覆盖已有备份或原文件后才发现没留回退。
                        let migrated = Dictionary(uniqueKeysWithValues: legacy.map {
                            ($0.entry.id, Record(entry: $0.entry, vector: $0.embedding))
                        })
                        let backup = directory.appendingPathComponent("vectors-legacy.json")
                        if FileManager.default.fileExists(atPath: backup.path) {
                            guard try Data(contentsOf: backup) == raw else { throw LocalMemoryError.incompatibleStore }
                        } else {
                            try raw.write(to: backup, options: .atomic)
                            guard try Data(contentsOf: backup) == raw else { throw LocalMemoryError.incompatibleStore }
                        }
                        let encoded = try JSONEncoder.memoryEncoder.encode(FileData(
                            version: 1, model: LocalEmbeddings.model, records: Array(migrated.values)
                        ))
                        try encoded.write(to: destination, options: .atomic)
                        records = migrated
                    }
                }
                file = destination
            } catch {
                activationError = error
            }
        }
    }

    func deactivate() {
        lock.withLock {
            generation = UUID()
            file = nil
            records = [:]
            activationError = nil
        }
    }

    @MainActor var settingsView: AnyView? { AnyView(LocalVectorMemorySettings(plugin: self)) }

    func store(_ entries: [MemoryEntry]) async throws {
        guard !entries.isEmpty else { return }
        let operation = try lock.withLock { _ = try activeFile(); return generation }
        let vectors = try await LocalEmbeddings.embed(entries.map(\.content))
        try lock.withLock {
            guard operation == generation else { throw LocalMemoryError.inactive }
            var updated = records
            for (entry, vector) in zip(entries, vectors) where updated[entry.id] == nil {
                updated[entry.id] = Record(entry: entry, vector: vector)
            }
            try persist(updated)
        }
    }

    func search(_ query: MemoryQuery) async throws -> [MemorySearchResult] {
        guard query.maxResults > 0, !query.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        let (operation, isEmpty) = try lock.withLock { _ = try activeFile(); return (generation, records.isEmpty) }
        guard !isEmpty else { return [] }
        guard let vector = try await LocalEmbeddings.embed([query.text]).first else { throw LocalMemoryError.malformedVectors }
        return try lock.withLock {
            guard operation == generation else { throw LocalMemoryError.inactive }
            let matched = try records.values.compactMap { record -> MemorySearchResult? in
                guard record.entry.confidence >= query.minConfidence,
                      query.types?.contains(record.entry.type) ?? true else { return nil }
                guard record.vector.count == vector.count else { throw LocalMemoryError.incompatibleStore }
                let score = zip(record.vector, vector).reduce(0.0) { $0 + $1.0 * $1.1 }
                guard score >= 0.45 else { return nil }
                return MemorySearchResult(entry: record.entry, relevanceScore: score * record.entry.confidence)
            }
            return Array(matched.sorted { $0.relevanceScore > $1.relevanceScore }.prefix(query.maxResults))
        }
    }

    func delete(_ ids: [UUID]) async throws {
        try lock.withLock {
            var updated = records
            for id in ids { updated.removeValue(forKey: id) }
            try persist(updated)
        }
    }

    func update(_ entry: MemoryEntry) async throws {
        let (operation, original) = try lock.withLock { _ = try activeFile(); return (generation, records[entry.id]) }
        guard let original else { return }
        let vector: [Double]
        let changedContent = entry.content != original.entry.content
        if changedContent {
            guard let embedded = try await LocalEmbeddings.embed([entry.content]).first else { throw LocalMemoryError.malformedVectors }
            vector = embedded
        } else {
            vector = original.vector
        }
        try lock.withLock {
            guard operation == generation else { throw LocalMemoryError.inactive }
            guard let current = records[entry.id] else { return }
            guard current.entry.content == original.entry.content else { throw LocalMemoryError.changedEntry }
            var revised = entry
            revised.lastAccessedAt = max(entry.lastAccessedAt, current.entry.lastAccessedAt)
            revised.accessCount = max(entry.accessCount, current.entry.accessCount)
            var updated = records
            updated[entry.id] = Record(entry: revised, vector: vector)
            try persist(updated)
        }
    }

    func listAll(offset: Int, limit: Int) async throws -> [MemoryEntry] {
        try lock.withLock {
            _ = try activeFile()
            let entries = records.values.map(\.entry).sorted { $0.createdAt > $1.createdAt }
            return Array(entries.dropFirst(max(0, offset)).prefix(max(0, limit)))
        }
    }

    func deleteAll() async throws {
        try lock.withLock {
            try persist([:])
            generation = UUID()
        }
    }

    private func activeFile() throws -> URL {
        if let activationError { throw activationError }
        guard let file else { throw LocalMemoryError.inactive }
        return file
    }

    private func persist(_ updated: [UUID: Record]) throws {
        let destination = try activeFile()
        if let dimensions = updated.values.first?.vector.count,
           !updated.values.allSatisfy({ $0.vector.count == dimensions }) {
            throw LocalMemoryError.incompatibleStore
        }
        let data = try JSONEncoder.memoryEncoder.encode(FileData(version: 1, model: LocalEmbeddings.model, records: Array(updated.values)))
        try data.write(to: destination, options: .atomic)
        records = updated
    }
}
