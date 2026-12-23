import SwiftUI

struct WorkspaceView: View {
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.dismiss) private var dismiss
    @State private var columns: NavigationSplitViewVisibility = .all
    @State private var query = ""
    @SceneStorage("session") private var selection: String?
    @SceneStorage("demo.showArchived") private var showArchived = false
    @AppStorage("demo.pinned") private var pinned = DemoSessionIDs()
    @AppStorage("demo.archived") private var archived = DemoSessionIDs()

    private var matches: [DemoSession] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return DemoSession.examples.filter { session in
            guard archived.contains(session.id) == showArchived else { return false }
            return text.isEmpty || [session.title, session.prompt, session.answer, session.filename, session.code, session.note]
                .contains { $0.localizedCaseInsensitiveContains(text) }
        }
    }

    private var detail: DemoSession? {
        if let selection {
            return DemoSession.examples.first { $0.id == selection && archived.contains($0.id) == showArchived }
        }
        return width == .regular ? matches.first : nil
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            List(selection: $selection) {
                let favorites = matches.filter { pinned.contains($0.id) }
                if !favorites.isEmpty {
                    Section("置顶") {
                        ForEach(favorites) { session in row(session) }
                    }
                }
                let others = matches.filter { !pinned.contains($0.id) }
                if !others.isEmpty {
                    Section(query.isEmpty ? (showArchived ? NSLocalizedString("本地归档", comment: "") : NSLocalizedString("本地演示", comment: "")) : NSLocalizedString("搜索结果", comment: "")) {
                        ForEach(others) { session in row(session) }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(SidekickStyle.sidebar)
            .navigationBarTitleDisplayMode(.inline)
            .tint(SidekickStyle.accent)
            .overlay {
                if matches.isEmpty {
                    if query.isEmpty {
                        ContentUnavailableView {
                            Label(showArchived ? NSLocalizedString("暂无归档", comment: "") : NSLocalizedString("会话已全部归档", comment: ""), systemImage: "archivebox")
                        } description: {
                            Text("长按会话即可归档或恢复，草稿会保留。")
                        } actions: {
                            Button(showArchived ? NSLocalizedString("返回会话", comment: "") : NSLocalizedString("查看归档", comment: ""), action: switchScope)
                        }
                    } else {
                        ContentUnavailableView.search(text: query)
                    }
                }
            }
            .navigationTitle(showArchived ? NSLocalizedString("已归档", comment: "") : "Docklet")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("退出演示", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 8) {
                        DockletMark(size: 21)
                        Text(showArchived ? NSLocalizedString("已归档", comment: "") : "Docklet")
                            .font(.headline)
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(showArchived ? NSLocalizedString("返回会话", comment: "") : NSLocalizedString("查看归档", comment: ""),
                           systemImage: showArchived ? "bubble.left.and.bubble.right" : "archivebox",
                           action: switchScope)
                        .accessibilityIdentifier("archiveScope")
                }
            }
            .onChange(of: archived) { _, current in
                if let selection, current.contains(selection) != showArchived {
                    self.selection = nil
                }
            }
            .searchable(text: $query, prompt: NSLocalizedString("搜索会话或代码", comment: ""))
            .navigationSplitViewColumnWidth(min: 280, ideal: 320, max: 400)
        } detail: {
            if let session = detail {
                ConversationView(session: session)
                    .id(session.id)
                    .toolbar {
                        ToolbarItemGroup(placement: .primaryAction) {
                            Menu {
                                pinButton(session)
                                archiveButton(session)
                                copyIDButton(session)
                            } label: {
                                Label("会话操作", systemImage: "ellipsis")
                            }
                            .accessibilityIdentifier("sessionActions")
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
            SessionRow(session: session, selected: detail?.id == session.id)
        }
        .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 16))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityIdentifier(session.id)
        .swipeActions(edge: .leading) { pinButton(session).tint(SidekickStyle.ink) }
        .swipeActions(edge: .trailing) { archiveButton(session).tint(SidekickStyle.ink) }
        .contextMenu {
            pinButton(session)
            archiveButton(session)
            copyIDButton(session)
        }
    }

    private func switchScope() {
        query = ""
        selection = nil
        showArchived.toggle()
    }

    private func archiveButton(_ session: DemoSession) -> some View {
        let active = archived.contains(session.id)
        return Button(active ? NSLocalizedString("移出归档", comment: "") : NSLocalizedString("归档会话", comment: ""), systemImage: active ? "tray.and.arrow.up" : "archivebox") {
            archived.toggle(session.id)
            if selection == session.id { selection = nil }
        }
        .accessibilityIdentifier("archive-" + session.id)
    }

    private func copyIDButton(_ session: DemoSession) -> some View {
        Button("复制对话 ID", systemImage: "doc.on.doc") {
            UIPasteboard.general.string = session.id
        }
    }

    private func pinButton(_ session: DemoSession) -> some View {
        let active = pinned.contains(session.id)
        return Button(active ? NSLocalizedString("取消置顶", comment: "") : NSLocalizedString("置顶此会话", comment: ""), systemImage: active ? "pin.fill" : "pin") {
            pinned.toggle(session.id)
        }
        .accessibilityIdentifier("pin-" + session.id)
    }
}
