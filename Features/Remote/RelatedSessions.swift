import SwiftUI

struct RelatedSessions: View {
    let chat: RemoteChat
    let space: RemoteWorkspace
    @State private var entries: [RemoteEntry] = []
    @State private var page = ""
    @State private var loading = false
    @State private var failure: String?

    var body: some View {
        let key = HistoryKey(tool: chat.entry.tool, conversation: chat.conversation)
        let connections = HistoryConnections(current: key, source: chat.entry.sourceKey,
                                             entries: entries + space.history)
        Section {
            if let parent = connections.parent { row(parent, role: NSLocalizedString("上级会话", comment: "")) }
            ForEach(connections.branches) { row($0, role: NSLocalizedString("分支", comment: "")) }
            ForEach(connections.subtasks) { row($0, role: NSLocalizedString("子任务 · 只读", comment: "")) }
            if let failure {
                Text(verbatim: failure).foregroundStyle(.secondary)
            } else if connections.isEmpty && !loading {
                Text("已加载的历史中没有关联会话。").foregroundStyle(.secondary)
            }
            if loading { ProgressView() }
            else if failure != nil || !page.isEmpty {
                Button(failure == nil ? NSLocalizedString("继续查找", comment: "") : NSLocalizedString("重新查找", comment: "")) { Task { await load() } }
            }
        }
        .task { await load() }
    }

    private func row(_ entry: RemoteEntry, role: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: role).font(.caption).foregroundStyle(.secondary).padding(.leading, 10)
            SessionEntryRow(entry: entry, title: space.displayTitle(entry), open: {
                chat.panel = nil
                space.select(entry)
            })
        }
        .listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 2, trailing: 4))
    }

    private func load() async {
        guard !loading else { return }
        let conversation = chat.conversation
        loading = true
        failure = nil
        defer { loading = false }
        do {
            let result = try await chat.link.call("list_history", [
                "tool": chat.entry.tool, "limit": 100, "page_token": page
            ], "history")
            guard !Task.isCancelled, space.chat === chat, chat.conversation == conversation else { return }
            var seen = Set(entries.map(\.historyKey))
            for row in result.rows("entries") {
                let entry = RemoteEntry(row, history: true)
                guard entry.tool == chat.entry.tool, !entry.conversation.isEmpty,
                      seen.insert(entry.historyKey).inserted else { continue }
                entries.append(entry)
            }
            let next = result.string("next_page_token")
            page = next == page ? "" : next
        } catch {
            if !Task.isCancelled && chat.conversation == conversation { failure = error.localizedDescription }
        }
    }
}
