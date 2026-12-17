import SwiftUI
import TypeWhisperPluginSDK

struct LocalVectorMemorySettings: View {
    let plugin: LocalVectorMemoryPlugin
    @State private var entries: [MemoryEntry] = []
    @State private var newContent = ""
    @State private var query = ""
    @State private var status = ""
    @State private var pendingDelete: MemoryEntry?
    @State private var showDeleteConfirmation = false
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("本地向量记忆")
                .font(.headline)
            Text("Ollama · \(LocalEmbeddings.model) · \(LocalEmbeddings.endpoint.port ?? 11434)")
                .font(.caption)
            HStack {
                TextField("可复用的偏好或背景", text: $newContent)
                Button("添加记忆") { add() }
                    .disabled(newContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            HStack {
                TextField("输入相关内容，测试本地检索", text: $query)
                Button("查找") {
                    perform { entries = try await plugin.search(MemoryQuery(text: query)).map(\.entry) }
                }
                .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("最近 50 条") { perform { try await reload() } }
            }
            Text(status)
                .font(.callout)
            ScrollView {
                LazyVStack(alignment: .leading) {
                    ForEach(entries) { entry in
                        MemoryRowView(memory: entry, onDelete: {
                            pendingDelete = entry
                            showDeleteConfirmation = true
                        }, onSave: { text in
                            perform {
                                var updated = entry
                                updated.content = text
                                try await plugin.update(updated)
                                try await reload()
                            }
                        })
                        Divider()
                    }
                }
            }
            .frame(minHeight: 130, maxHeight: 300)
        }
        .disabled(busy)
        .padding()
        .onAppear { perform { try await reload() } }
        .confirmationDialog("永久删除所选记忆？", isPresented: $showDeleteConfirmation) {
            Button("删除记忆", role: .destructive) {
                guard let pendingDelete else { return }
                perform {
                    try await plugin.delete([pendingDelete.id])
                    try await reload()
                }
            }
        }
    }

    private func add() {
        let content = newContent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else { return }
        perform {
            try await plugin.store([MemoryEntry(content: content, type: .fact)])
            newContent = ""
            try await reload()
        }
    }

    private func reload() async throws {
        entries = try await plugin.listAll(offset: 0, limit: 50)
    }

    private func perform(_ operation: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        status = "处理中…"
        Task { @MainActor in
            defer { busy = false }
            do {
                try await operation()
                status = "显示 \(entries.count) 条，本机共 \(plugin.memoryCount) 条"
            } catch {
                status = error.localizedDescription
            }
        }
    }
}
