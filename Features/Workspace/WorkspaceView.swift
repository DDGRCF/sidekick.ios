import SwiftUI

struct WorkspaceView: View {
    @State private var columns: NavigationSplitViewVisibility = .all
    @State private var query = ""
    @SceneStorage("session") private var selection: String?
    @AppStorage("demo.pinned") private var pinned = ""

    private var matches: [DemoSession] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return DemoSession.examples.filter { session in
            text.isEmpty || [session.title, session.prompt, session.answer, session.filename, session.code, session.note]
                .contains { $0.localizedCaseInsensitiveContains(text) }
        }
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            List(selection: $selection) {
                if let favorite = matches.first(where: { $0.id == pinned }) {
                    Section("置顶") { row(favorite) }
                }
                let others = matches.filter { $0.id != pinned }
                if !others.isEmpty {
                    Section(query.isEmpty ? "本地演示" : "搜索结果") {
                        ForEach(others) { session in row(session) }
                    }
                }
            }
            .listStyle(.sidebar)
            .tint(SidekickStyle.ink)
            .overlay {
                if matches.isEmpty { ContentUnavailableView.search(text: query) }
            }
            .navigationTitle("Sidekick")
            .searchable(text: $query, prompt: "搜索会话或代码")
            .navigationSplitViewColumnWidth(min: 280, ideal: 320, max: 400)
        } detail: {
            if let session = DemoSession.examples.first(where: { $0.id == selection }) {
                ConversationView(session: session)
                    .id(session.id)
                    .toolbar {
                        ToolbarItem(placement: .primaryAction) {
                            pinButton(session)
                        }
                    }
            } else {
                ContentUnavailableView {
                    Label("打开会话", systemImage: "text.bubble")
                } description: {
                    Text("从侧栏选择一段示例，或继续上次的草稿。")
                } actions: {
                    if let first = matches.first {
                        Button(first.title) { selection = first.id }
                            .buttonStyle(.bordered)
                    }
                }
            }
        }
    }

    private func row(_ session: DemoSession) -> some View {
        NavigationLink(value: session.id) {
            SessionRow(session: session, selected: selection == session.id)
        }
        .accessibilityIdentifier(session.id)
        .swipeActions(edge: .leading) { pinButton(session).tint(SidekickStyle.ink) }
        .contextMenu { pinButton(session) }
    }

    private func pinButton(_ session: DemoSession) -> some View {
        let active = pinned == session.id
        return Button(active ? "取消置顶" : "置顶此会话", systemImage: active ? "pin.fill" : "pin") {
            pinned = active ? "" : session.id
        }
        .accessibilityIdentifier("pin-" + session.id)
    }
}
