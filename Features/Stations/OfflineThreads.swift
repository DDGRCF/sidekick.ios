import SwiftUI

struct OfflineThreads: View {
    let library: DeviceLibrary
    @State private var copies: [SavedThread] = []
    @State private var error: String?
    @State private var search = ""

    private func title(_ copy: SavedThread) -> String {
        copy.title
    }

    var body: some View {
        List {
            if let error { Text(error).foregroundStyle(.red) }
            if copies.isEmpty && error == nil {
                ContentUnavailableView("没有离线副本", systemImage: "tray",
                    description: Text("在会话的更多菜单中选择「保存离线副本」。"))
            }
            ForEach(copies.filter {
                search.isEmpty || title($0).localizedCaseInsensitiveContains(search) || $0.title.localizedCaseInsensitiveContains(search) ||
                    $0.station.localizedCaseInsensitiveContains(search)
            }) { copy in
                NavigationLink {
                    OfflineReader(library: library, copy: copy)
                } label: {
                    HStack(spacing: 12) {
                        if let tool = copy.tool { AgentIcon(tool: tool) }
                        VStack(alignment: .leading, spacing: 6) {
                            Text(verbatim: title(copy)).font(.headline)
                            let savedAt = copy.savedAt.formatted(date: .abbreviated, time: .shortened)
                            Text(copy.count == 1
                                 ? String(format: NSLocalizedString("%1$@ · 1 条 · %2$@", comment: ""), "\(copy.station)", savedAt)
                                 : String(format: NSLocalizedString("%1$@ · %2$@ 条 · %3$@", comment: ""), "\(copy.station)", "\(copy.count)", savedAt))
                                .font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }.padding(.vertical, 6)
                }
                .swipeActions {
                    Button("删除副本", systemImage: "trash", role: .destructive) {
                        do { try library.delete(copy.id); refresh() }
                        catch { self.error = error.localizedDescription }
                    }
                }
            }
        }
        .navigationTitle("离线副本")
        .searchable(text: $search, prompt: NSLocalizedString("搜索标题或工作站", comment: ""))
        .onAppear { refresh() }
    }

    private func refresh() {
        do { copies = try library.list(); error = nil }
        catch { self.error = error.localizedDescription }
    }
}

private struct OfflineReader: View {
    let library: DeviceLibrary
    let copy: SavedThread
    @State private var messages: [ChatMessage]?
    @State private var error: String?

    var body: some View {
        Group {
            if let messages { ConversationView(copy: copy, messages: messages) }
            else if let error { Text(error).foregroundStyle(.red) }
            else { ProgressView() }
        }
        .task {
            do { messages = try library.messages(copy.id) }
            catch { self.error = error.localizedDescription }
        }
    }
}
