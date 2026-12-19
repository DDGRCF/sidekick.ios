import SwiftUI

struct RemoteWorkspaceView: View {
    @Bindable var space: RemoteWorkspace
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var query = ""
    @State private var creating = false
    @State private var column: NavigationSplitViewColumn = .sidebar
    @AppStorage("remote.stars") private var stars = DemoSessionIDs()
    @AppStorage("remote.archive") private var archive = DemoSessionIDs()

    private var entries: [RemoteEntry] {
        let rows = space.scope == 0 ? space.live : space.history
        return rows.filter {
            (space.scope == 0 || archive.contains(space.storageKey($0)) == (space.scope == 2)) &&
            (query.isEmpty || [$0.title, $0.preview, $0.cwd, $0.tool].contains { $0.localizedCaseInsensitiveContains(query) })
        }
    }

    var body: some View {
        NavigationSplitView(preferredCompactColumn: $column) {
            List {
                Picker("范围", selection: $space.scope) {
                    Text("进行中").tag(0)
                    Text("历史").tag(1)
                    Text("归档").tag(2)
                }
                .pickerStyle(.segmented).listRowSeparator(.hidden)
                if let error = space.error {
                    Text(error).font(.callout).foregroundStyle(.secondary)
                    if space.link == nil {
                        Button("重新连接") { Task { await space.reconnect() } }.disabled(space.busy)
                    }
                }
                let matches = entries
                let pinned = matches.filter { stars.contains(space.storageKey($0)) }
                if !pinned.isEmpty {
                    Section("置顶") { ForEach(pinned) { row($0) } }
                }
                ForEach(matches.filter { !stars.contains(space.storageKey($0)) }) { row($0) }
                if matches.isEmpty && space.error == nil {
                    Text(query.isEmpty ? "暂无会话" : "没有匹配的会话").foregroundStyle(.secondary)
                }
                if space.scope != 0 && !space.page.isEmpty {
                    Button("加载更早的历史") { Task { await space.refresh(more: true) } }
                }
            }
            .listStyle(.plain)
            .navigationTitle(space.station.name)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "搜索已加载的会话")
            .refreshable { await space.refresh() }
            .task(id: space.scope) { await space.refresh() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("断开工作站", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("新建会话", systemImage: "square.and.pencil") { creating = true }
                        .disabled(space.link == nil)
                }
            }
            .sheet(isPresented: $creating) { NewSession(space: space) }
            .navigationSplitViewColumnWidth(min: 280, ideal: 320, max: 410)
        } detail: {
            if let chat = space.chat {
                ConversationView(remote: chat, space: space)
                    .id(ObjectIdentifier(chat))
                    .task { await chat.load(chat.link) }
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
        }
        .overlay { if phase != .active { SidekickStyle.paper.ignoresSafeArea() } }
    }

    private func row(_ item: RemoteEntry) -> some View {
        let key = space.storageKey(item)
        let pinned = stars.contains(key)
        let archived = archive.contains(key)
        return Button {
            space.select(item)
            column = .detail
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(item.label).font(.body.weight(.semibold)).lineLimit(2)
                if !item.preview.isEmpty {
                    Text(item.preview).font(.subheadline).lineLimit(2).foregroundStyle(.secondary)
                }
                HStack(spacing: 6) {
                    if item.activity == 2 { ProgressView().controlSize(.mini) }
                    if [3, 4].contains(item.activity) { Text("等待确认").foregroundStyle(.orange) }
                    if item.relation != 0 { Text(item.relation == 1 ? "子任务" : "分支") }
                    Text(item.tool)
                    Text((item.cwd as NSString).lastPathComponent).lineLimit(1)
                }.font(.caption.monospaced()).foregroundStyle(.secondary)
            }
            .padding(.vertical, 9).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(space.link == nil)
        .accessibilityIdentifier("open-" + item.id)
        .listRowBackground(space.chat?.entry.id == item.id ? SidekickStyle.accent.opacity(0.10) : Color.clear)
        .contextMenu {
            Button(pinned ? "取消置顶" : "置顶", systemImage: "pin") { stars.toggle(key) }
            if space.scope != 0 {
                Button(archived ? "恢复" : "归档", systemImage: "archivebox") { archive.toggle(key) }
            }
            if !item.conversation.isEmpty {
                Button("复制对话 ID", systemImage: "doc.on.doc") { UIPasteboard.general.string = item.conversation }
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
                    ForEach(space.tools, id: \.self) { Text($0).tag($0) }
                }
                if space.tools.isEmpty { Text("工作站上未检测到已安装的工具。") }
                Picker("工作区", selection: $cwd) {
                    ForEach(space.folders, id: \.self) { Text($0).tag($0) }
                }
                NavigationLink("浏览并添加工作区") { FolderBrowser(space: space, selected: $cwd) }
                if space.capabilities.contains("native_pty_v1") { Toggle("终端会话", isOn: $terminal) }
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
                                try await space.start(tool: tool, cwd: cwd, terminal: terminal)
                                dismiss()
                            } catch { self.error = error.localizedDescription }
                        }
                    }.disabled(busy || tool.isEmpty || cwd.isEmpty)
                }
            }
            .task {
                tool = space.tools.first ?? ""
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
