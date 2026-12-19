import SwiftUI

struct RelatedSessions: View {
    let chat: RemoteChat
    let space: RemoteWorkspace
    @State private var entries: [RemoteEntry] = []
    @State private var page = ""
    @State private var loading = false

    var body: some View {
        Section {
            if entries.isEmpty && !loading {
                Text("已加载的历史中没有关联会话。").foregroundStyle(.secondary)
            }
            ForEach(entries) { entry in
                Button {
                    chat.panel = nil
                    space.select(entry)
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(entry.conversation == chat.entry.parent ? "上级会话" : entry.relation == 1 ? "子任务" : "分支")
                            .font(.caption).foregroundStyle(.secondary)
                        Text(entry.label).font(.body.weight(.medium))
                        Text(entry.preview).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
            }
            if loading { ProgressView() }
            else if !page.isEmpty { Button("继续查找") { Task { await load() } } }
        }
        .task { await load() }
    }

    private func load() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let result = try await chat.link.call("list_history", [
                "tool": chat.entry.tool, "cwd": chat.entry.cwd, "limit": 100, "page_token": page
            ], "history")
            guard !Task.isCancelled else { return }
            var seen = Set(entries.map(\.id))
            for row in result.rows("entries") {
                let entry = RemoteEntry(row, history: true)
                guard !entry.conversation.isEmpty, entry.conversation != chat.conversation else { continue }
                if (entry.parent == chat.conversation || entry.conversation == chat.entry.parent),
                   seen.insert(entry.id).inserted { entries.append(entry) }
            }
            page = result.string("next_page_token")
        } catch { if !Task.isCancelled { chat.error = error.localizedDescription } }
    }
}
