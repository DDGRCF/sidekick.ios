import SwiftUI

struct RemoteWorkspaceView: View {
    @Bindable var space: RemoteWorkspace
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.horizontalSizeClass) private var width
    @State private var query = ""
    @State private var selectedGroup: HistoryGroup?
    @State private var creating = false
    @State private var showingRig = false
    @State private var column: NavigationSplitViewColumn = .sidebar
    @AppStorage("remote.stars") private var stars = DemoSessionIDs()
    @AppStorage("remote.archive") private var archive = DemoSessionIDs()

    private struct Rows {
        var pinned: [HistoryGroup] = []
        var others: [HistoryGroup] = []
        var sources: [HistoryKey: RemoteEntry] = [:]
        var activities: [HistoryKey: Int] = [:]
    }

    private var rows: Rows {
        var result = Rows()
        let history = space.scope != 0
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        var pinned = Set<String>()
        var matches: [RemoteEntry] = []
        for item in (history ? space.history : space.live) {
            let key = space.storageKey(item)
            if history {
                guard archive.contains(key) == (space.scope == 2) else { continue }
                result.sources[item.historyKey] = item
            }
            if !term.isEmpty {
                let fields = [space.displayTitle(item), item.title, item.preview, item.cwd, item.tool, item.conversation]
                guard fields.contains(where: { $0.localizedCaseInsensitiveContains(term) }) else { continue }
            }
            if stars.contains(key) { pinned.insert(item.id) }
            matches.append(item)
        }
        let groups: [HistoryGroup]
        if history {
            for live in space.live where !live.conversation.isEmpty { result.activities[live.historyKey] = live.activity }
            let keys = Set(matches.filter { pinned.contains($0.id) }.map(\.historyKey))
            groups = HistoryGroup.group(matches, pinned: keys, searching: !term.isEmpty)
        } else {
            groups = matches.map { HistoryGroup(main: $0) }
        }
        for group in groups {
            if pinned.contains(group.id) { result.pinned.append(group) }
            else { result.others.append(group) }
        }
        return result
    }

    var body: some View {
        NavigationSplitView(preferredCompactColumn: $column) {
            List {
                HStack(spacing: 20) {
                    ForEach(0..<3, id: \.self) { index in
                        Button {
                            space.scope = index
                        } label: {
                            VStack(spacing: 8) {
                                Text([NSLocalizedString("进行中", comment: ""), NSLocalizedString("历史", comment: ""), NSLocalizedString("归档", comment: "")][index])
                                    .font(.subheadline.weight(space.scope == index ? .semibold : .regular))
                                    .foregroundStyle(space.scope == index ? Color.primary : Color.secondary)
                                Capsule().fill(space.scope == index ? SidekickStyle.accent : .clear)
                                    .frame(width: 20, height: 3)
                            }.frame(minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("sessionScope-\(index)")
                        .accessibilityAddTraits(space.scope == index ? .isSelected : [])
                    }
                    Spacer(minLength: 0)
                }
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
                if let error = space.error {
                    Text(error).font(.callout).foregroundStyle(.secondary)
                    if space.link == nil {
                        Button("重新连接") { Task { await space.reconnect() } }.disabled(space.busy)
                    }
                }
                let results = rows
                if !results.pinned.isEmpty {
                    Section("置顶") { ForEach(results.pinned) { row($0, in: results) } }
                }
                ForEach(results.others) { row($0, in: results) }
                if results.pinned.isEmpty && results.others.isEmpty && space.error == nil {
                    Text(query.isEmpty ? NSLocalizedString("暂无会话", comment: "") : NSLocalizedString("没有匹配的会话", comment: "")).foregroundStyle(.secondary)
                }
                if space.scope != 0 && !space.page.isEmpty {
                    Button("加载更早的历史") { Task { await space.refresh(more: true) } }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(SidekickStyle.sidebar)
            .navigationTitle(space.station.name)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: NSLocalizedString("搜索已加载的会话", comment: ""))
            .refreshable { await space.refresh() }
            .task(id: space.scope) { await space.refresh() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("断开工作站", systemImage: "xmark") { dismiss() }
                }
                if space.capabilities.contains("rig_v1") && !space.folders.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showingRig = true } label: {
                            RigPortrait(person: space.rigPeople["Rig"], size: 29)
                        }.accessibilityLabel(Text(verbatim: space.rigPeople["Rig"].label))
                            .disabled(space.link == nil)
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("新建会话", systemImage: "square.and.pencil") { creating = true }
                        .disabled(space.link == nil)
                }
            }
            .sheet(item: $selectedGroup) { group in relatedSheet(group) }
            .sheet(isPresented: $showingRig, onDismiss: {
                Task { await space.refresh() }
            }) {
                RigWorkspaceView(space: space) { entry in
                    showingRig = false
                    open(entry)
                }
            }
            .sheet(isPresented: $creating) { NewSession(space: space) }
            .navigationSplitViewColumnWidth(min: 280, ideal: 320, max: 410)
        } detail: {
            if let chat = space.chat {
                HStack(spacing: 0) {
                    if chat.pty == nil {
                        ConversationView(remote: chat, space: space)
                            .id(ObjectIdentifier(chat))
                            .task { await chat.load(chat.link) }
                    }
                    let collapsed = width == .compact && space.sideTerminal != nil
                    if space.sideTerminal != nil && !collapsed { Divider() }
                    let terminal = space.sideTerminal ?? chat
                    if let pipe = terminal.pty {
                        TerminalPane(chat: terminal, space: space, pipe: pipe, side: terminal !== chat, collapsed: collapsed)
                            .frame(width: collapsed ? 0 : nil)
                            .opacity(collapsed ? 0 : 1)
                            .allowsHitTesting(!collapsed)
                            .accessibilityHidden(collapsed)
                    }
                }
            } else {
                ContentUnavailableView("选择会话", systemImage: "text.bubble")
            }
        }
        .onChange(of: space.chat?.entry.id) { _, id in
            if id != nil { column = .detail }
        }
        .onChange(of: column) { _, current in
            if current == .sidebar { space.select(nil) }
        }
        .onChange(of: phase) { _, value in
            if value != .active { space.chat?.flushDraft() }
            else if let chat = space.chat { chat.stateChanged?(chat) }
        }
        .overlay { if phase != .active { SidekickStyle.paper.ignoresSafeArea() } }
    }

    private func relatedSheet(_ group: HistoryGroup) -> some View {
        let results = rows
        return NavigationStack {
            List {
                ForEach([2, 1], id: \.self) { kind in
                    let children = group.related.filter { $0.relation == kind }
                    if !children.isEmpty {
                        Section(kind == 2 ? NSLocalizedString("分支", comment: "") : NSLocalizedString("子任务 · 只读", comment: "")) {
                            ForEach(children) { entry in
                                row(HistoryGroup(main: entry), in: results, parent: group.main.historyKey)
                            }
                        }
                    }
                }
            }
            .listStyle(.plain).scrollContentBackground(.hidden).background(SidekickStyle.sidebar)
            .navigationTitle(space.displayTitle(group.main)).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("完成") { selectedGroup = nil } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func open(_ item: RemoteEntry) {
        selectedGroup = nil
        space.select(item)
        column = .detail
    }

    private func row(_ group: HistoryGroup, in results: Rows, parent: HistoryKey? = nil) -> some View {
        let item = group.main
        let source = item.sourceKey.flatMap { key -> String? in
            guard key != parent else { return nil }
            return results.sources[key].map { space.displayTitle($0) } ?? String(key.conversation.prefix(12))
        }
        let activity = item.sessionID.isEmpty ? results.activities[item.historyKey] ?? item.activity : item.activity
        return WorkspaceEntry(space: space, item: item, source: source, activity: activity,
                              relatedCount: group.related.count, stars: $stars, archive: $archive,
                              open: { open(item) }, openRelated: { selectedGroup = group },
                              moved: { selectedGroup = nil })
    }
}

private struct WorkspaceEntry: View {
    let space: RemoteWorkspace
    let item: RemoteEntry
    let source: String?
    let activity: Int
    let relatedCount: Int
    @Binding var stars: DemoSessionIDs
    @Binding var archive: DemoSessionIDs
    let open: () -> Void
    let openRelated: () -> Void
    let moved: () -> Void

    var body: some View {
        let key = space.storageKey(item)
        let pinned = stars.contains(key)
        let archived = archive.contains(key)
        let id = space.conversationID(item)
        return SessionEntryRow(entry: item, title: space.displayTitle(item), source: source,
                               activity: space.activity(item, fallback: activity),
                               selected: space.chat?.entry.id == item.id, relatedCount: relatedCount,
                               openRelated: openRelated,
                               open: open)
        .disabled(space.link == nil)
        .listRowInsets(EdgeInsets(top: 2, leading: 10, bottom: 2, trailing: 10))
        .listRowBackground(Color.clear)
        .listRowSeparatorTint(SidekickStyle.rule)
        .contextMenu {
            Button(pinned ? NSLocalizedString("取消置顶", comment: "") : NSLocalizedString("置顶", comment: ""), systemImage: "pin") { stars.toggle(key); moved() }
            if item.sessionID.isEmpty {
                Button(archived ? NSLocalizedString("恢复", comment: "") : NSLocalizedString("归档", comment: ""), systemImage: "archivebox") { archive.toggle(key); moved() }
            }
            if !id.isEmpty {
                Button("复制对话 ID", systemImage: "doc.on.doc") { UIPasteboard.general.string = id }
            }
        }
    }
}

private struct NewSession: View {
    let space: RemoteWorkspace
    @Environment(\.dismiss) private var dismiss
    @State private var tool = ""
    @State private var cwd = ""
    @State private var terminal = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Picker("工具", selection: $tool) {
                    if space.supportsPTY { Label("独立 Shell", systemImage: "terminal").tag("shell") }
                    ForEach(space.tools.filter { $0 != "shell" }, id: \.self) { name in
                        Label { Text(verbatim: name) } icon: { AgentIcon(tool: name) }.tag(name)
                    }
                }
                if space.tools.isEmpty && !space.supportsPTY { Text("工作站上未检测到已安装的工具。") }
                Picker("工作区", selection: $cwd) {
                    ForEach(space.folders, id: \.self) { Text($0).tag($0) }
                }
                NavigationLink(NSLocalizedString("浏览并添加工作区", comment: "")) { FolderBrowser(space: space, selected: $cwd) }
                if space.supportsPTY && tool != "shell" { Toggle("终端会话", isOn: $terminal) }
                if let error { Text(error).foregroundStyle(.red) }
                if busy { ProgressView() }
            }
            .navigationTitle("新建会话")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("开始") {
                        busy = true
                        Task {
                            defer { busy = false }
                            do {
                                try await space.start(tool: tool, cwd: cwd, terminal: terminal || tool == "shell")
                                dismiss()
                            } catch { self.error = error.localizedDescription }
                        }
                    }.disabled(busy || tool.isEmpty || cwd.isEmpty)
                }
            }
            .task {
                tool = space.tools.first ?? (space.supportsPTY ? "shell" : "")
                cwd = space.folders.first ?? ""
            }
        }.interactiveDismissDisabled(busy)
    }
}

private struct FolderBrowser: View {
    let space: RemoteWorkspace
    @Binding var selected: String
    @Environment(\.dismiss) private var dismiss
    @State private var path = ""
    @State private var data: Fields = [:]
    @State private var error: String?

    var body: some View {
        List {
            if let error { Text(error).foregroundStyle(.red) }
            if !data.isEmpty {
                Text(data.string("current_path")).font(.footnote.monospaced())
                Button("选用此目录") {
                    Task {
                        do {
                            guard let link = space.link else { throw LinkError.offline }
                            let reply = try await link.call("add_workspace",
                                ["path": data.string("current_path"), "register_workspace": true], "add_workspace_resp")
                            space.folders = reply.rows("workspaces").map { $0.string("cwd") }
                            selected = reply.string("path")
                            dismiss()
                        } catch { self.error = error.localizedDescription }
                    }
                }
                if !data.string("parent_path").isEmpty {
                    Button("上一级", systemImage: "arrow.up") { path = data.string("parent_path") }
                }
                ForEach(data.rows("dirs"), id: \.selfPath) { dir in
                    Button(dir.string("name"), systemImage: "folder") { path = dir.string("path") }
                }
            }
        }
        .navigationTitle("工作站目录")
        .task(id: path) {
            data = [:]
            error = nil
            do {
                guard let link = space.link else { throw LinkError.offline }
                let reply = try await link.call("browse_host_dirs", ["path": path], "browse_host_dirs_resp")
                if !Task.isCancelled { data = reply }
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
    }
}

private extension Dictionary where Key == String, Value == Any {
    var selfPath: String { string("path") }
}
