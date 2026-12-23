import SwiftUI

struct ChatTools: View {
    let panel: ChatPanel
    let chat: RemoteChat
    let space: RemoteWorkspace
    @Environment(\.dismiss) private var dismiss
    @State private var transferTask: Task<Void, Never>?
    @State private var contextError: String?
    @State private var contextRevision = 0
    @State private var result: Fields = [:]
    @State private var text = ""
    @State private var target = ""
    @State private var context = true
    @State private var loading = false
    @State private var mode = 0
    @State private var proposedLevel: (model: String, value: String)?
    @State private var choosingModel = false
    @State private var modelSearch = ""

    var body: some View {
        NavigationStack {
            Form {
                if let message = panel == .context ? (contextError ?? chat.error) : chat.error { Text(message).foregroundStyle(.red) }
                if panel != .config && (loading || chat.busy) { ProgressView() }
                switch panel {
                case .transfers: TransferList(chat: chat, space: space, worker: $transferTask)
                case .related: RelatedSessions(chat: chat, space: space).id(chat.conversation)
                case .commands: commands
                case .files: files
                case .context: changes
                case .config: settings
                case .handover: handover
                case .btw: aside
                case .compact: compact
                case .request:
                    if let item = chat.requests.first, item.number("kind") != 1 {
                        RuntimeForm(chat: chat, item: item).id(item.string("request_id"))
                    }
                }
            }
            .onDisappear { transferTask?.cancel() }
            .scrollContentBackground(.hidden)
            .background(panel == .request ? SidekickStyle.paper : SidekickStyle.sidebar)
            .navigationTitle(panel.rawValue).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if panel == .context {
                    ToolbarItem(placement: .primaryAction) {
                        Button("刷新改动", systemImage: "arrow.clockwise") { contextRevision += 1 }
                            .disabled(loading || !chat.connected)
                    }
                }
                if panel == .config && (loading || chat.busy) {
                    ToolbarItem(placement: .primaryAction) { ProgressView().controlSize(.small) }
                }
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() }.accessibilityIdentifier("closeTools") }
            }
            .task(id: panel == .files ? text : String(contextRevision)) { await fetch() }
            .confirmationDialog("更改会话权限为「\(modeName(mode))」？", isPresented: Binding(
                get: { mode != 0 }, set: { if !$0 { mode = 0 } }), titleVisibility: .visible) {
                Button("确认更改", role: .destructive) { update("runtime_mode", mode) }
            }
        }
    }

    private func fetch() async {
        if panel == .context { contextError = nil } else { chat.error = nil }
        loading = true
        defer { if !Task.isCancelled { loading = false } }
        do {
            let value: Fields
            switch panel {
            case .files:
                try await Task.sleep(for: .milliseconds(250))
                value = try await chat.link.call("list_files", ["session_id": chat.entry.sessionID,
                    "cwd": chat.entry.cwd, "query": text, "limit": 100], "files")
            case .commands:
                value = try await chat.link.call("list_commands", chat.fields, "commands")
            case .context:
                value = try await chat.link.call("get_workspace_context", ["session_id": chat.entry.sessionID,
                    "cwd": chat.entry.cwd, "include_diff": true], "workspace_context")
            case .config:
                try await chat.refreshConfiguration()
                return
            default: return
            }
            if !Task.isCancelled { result = value }
        } catch {
            guard !Task.isCancelled else { return }
            if panel == .context { contextError = error.localizedDescription }
            else { chat.error = error.localizedDescription }
        }
    }

    @ViewBuilder private var commands: some View {
        TextField("筛选命令", text: $text)
        let rows = result.rows("commands").filter { text.isEmpty || $0.string("name").localizedCaseInsensitiveContains(text) }
        ForEach(rows.indices, id: \.self) { i in
            let name = rows[i].string("name")
            Button {
                chat.draft = (name.hasPrefix("/") ? name : "/" + name) + " " + chat.draft
                dismiss()
            } label: {
                VStack(alignment: .leading) {
                    Text(name).font(.body.monospaced())
                    Text(rows[i].string("description")).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        if rows.isEmpty && !loading { Text("没有匹配的命令").foregroundStyle(.secondary) }
    }

    @ViewBuilder private var files: some View {
        TextField("搜索路径", text: $text).autocorrectionDisabled().textInputAutocapitalization(.never)
        NavigationLink("浏览目录") {
            FileBrowser(chat: chat, path: "", directory: true) { attach($0) }
        }
        let rows = result.rows("files")
        ForEach(rows.indices, id: \.self) { i in
            let path = rows[i].string("rel_path")
            let folder = rows[i].flag("is_dir")
            HStack {
                Button("引用", systemImage: "at") { attach(path) }
                    .labelStyle(.iconOnly).buttonStyle(.borderless)
                    .frame(width: 44, height: 44).accessibilityLabel("引用 " + path)
                NavigationLink {
                    FileBrowser(chat: chat, path: path, directory: folder) { attach($0) }
                } label: {
                    Label(path, systemImage: folder ? "folder" : "doc").lineLimit(2).truncationMode(.middle)
                }
            }
        }
        if result.flag("truncated") { Text("仅显示部分结果，请缩小搜索范围。") }
    }

    private func attach(_ path: String) {
        chat.draft += (chat.draft.isEmpty ? "" : " ") + "@" + path + " "
        dismiss()
    }

    @ViewBuilder private var changes: some View {
        let files = result.rows("changed_files")
        Section {
            HStack(spacing: 12) {
                AgentIcon(tool: chat.entry.tool, size: 26)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: chat.options.modelID.isEmpty ? chat.entry.tool : chat.options.modelTitle)
                        .font(.subheadline.weight(.semibold))
                    Text(verbatim: chat.entry.cwd).font(.caption.monospaced()).lineLimit(2)
                        .truncationMode(.middle).foregroundStyle(.secondary)
                }
            }
            if let used = chat.options.contextPercent {
                LabeledContent("上下文", value: "\(used)%").font(.footnote.monospacedDigit())
                ProgressView(value: Double(used), total: 100).tint(SidekickStyle.accent)
            }
            LabeledContent("待处理", value: String(chat.requests.count))
            if chat.panel != .context {
                Button("附件与传输", systemImage: "paperclip") { chat.panel = .transfers }
            }
        }
        Section(result.string("git_branch")) {
            ForEach(files.indices, id: \.self) { i in
                let file = files[i]
                Button { attach(file.string("path")) } label: {
                    HStack {
                        Text(file.string("status")).foregroundStyle(.secondary)
                        Text(verbatim: file.string("path")).lineLimit(2).truncationMode(.middle)
                        Spacer(minLength: 0)
                        Text("+\(file.number("added"))").foregroundStyle(.green).fixedSize()
                        Text("−\(file.number("removed"))").foregroundStyle(.red).fixedSize()
                    }.font(.footnote.monospaced())
                }
                .accessibilityIdentifier("changedFile-" + file.string("path"))
                .accessibilityHint("将路径引用到草稿")
            }
            if files.isEmpty && !loading && contextError == nil { Text("暂无改动") }
            if !result.string("git_diff").isEmpty {
                CodeSnippet(filename: "git diff", code: result.string("git_diff"), query: "")
            }
        }
        if result.flag("nvim_connected") {
            Section("Neovim") {
                Text(result.string("nvim_file")).font(.footnote.monospaced())
                let issues = result.rows("diagnostics")
                ForEach(issues.indices, id: \.self) { i in
                    let issue = issues[i]
                    Text("\(issue.string("file")) · \(issue.number("line"))\n\(issue.string("message"))")
                        .font(.footnote).textSelection(.enabled)
                }
                Button("在 Neovim 打开此会话") {
                    chat.perform {
                        var fields = chat.fields
                        fields["conversation_id"] = chat.conversation
                        fields["stop_remote_rpc"] = false
                        let reply = try await chat.link.call("open_in_nvim", fields, "open_in_nvim_resp")
                        guard reply.flag("opened") else { throw LinkError.rejected(reply.string("message")) }
                        dismiss()
                    }
                }
            }
        }
    }

    private func update(_ field: String, _ value: Any) {
        guard chat.canWrite, !chat.busy, !loading, !configurationLocked else { return }
        if field == "thinking_level", let level = value as? String { proposedLevel = (chat.options.modelID, level) }
        chat.perform {
            defer { proposedLevel = nil }
            try await chat.changeConfiguration(field, to: value)
        }
    }

    private func modeName(_ id: Int) -> String {
        switch id {
        case 1: "逐次审批"
        case 2: "自动接受编辑"
        case 3: "自动"
        case 4: "完全访问"
        default: "未知模式"
        }
    }

    private var configurationLocked: Bool {
        (chat.running || chat.config.flag("is_running")) && !chat.config.flag("supports_mid_turn_config")
    }

    @ViewBuilder private var settings: some View {
        let config = chat.config
        let options = chat.options
        let models = options.models
        let disabled = chat.busy || loading || configurationLocked || !chat.canWrite
        if configurationLocked {
            Text("当前工具需要等回复结束后才能调整设置。").font(.footnote).foregroundStyle(.secondary)
        }
        let current = options.currentModel
        Section {
            Button {
                modelSearch = ""
                choosingModel.toggle()
            } label: {
                HStack(spacing: 14) {
                    AgentIcon(tool: chat.entry.tool, size: 28)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: current.string("provider").isEmpty ? chat.entry.tool : current.string("provider"))
                            .font(.caption).foregroundStyle(.secondary)
                        Text(verbatim: options.modelTitle)
                            .font(.headline).fixedSize(horizontal: false, vertical: true)
                        if !options.modelID.isEmpty && options.modelID != options.modelTitle {
                            Text(verbatim: options.modelID).font(.caption.monospaced()).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 4)
                    if !models.isEmpty {
                        Image(systemName: choosingModel ? "chevron.up" : "chevron.up.chevron.down")
                            .font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                    }
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("modelPicker").disabled(models.isEmpty)
            if choosingModel { modelChoices(options, disabled: disabled) }
        }
        if !options.levels.isEmpty || !config.string("thinking_level").isEmpty {
            Section {
                let proposed = proposedLevel.flatMap { $0.model == options.modelID ? $0.value : nil }
                ReasoningControl(scale: ReasoningScale(levels: options.levels),
                                 selected: proposed ?? config.string("thinking_level"), locked: disabled) {
                    update("thinking_level", $0)
                }
                .id(options.modelID)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
        }
        UsageSections(options: options, quota: space.quota(for: chat))
        if let modes = config["supported_runtime_modes"] as? [Int], !modes.isEmpty {
            Section("执行权限") {
                ForEach(modes.filter { (1...4).contains($0) }, id: \.self) { value in
                    Button { mode = value } label: { choice(modeName(value), active: config.number("runtime_mode") == value) }
                }
            }.disabled(disabled)
        }
        if !options.modelID.isEmpty {
            AgentPreferences(chat: chat).disabled(loading || !chat.canWrite)
        }
    }

    @ViewBuilder private func modelChoices(_ options: SessionOptions, disabled: Bool) -> some View {
        let matches = options.matchingModels(modelSearch)
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("搜索模型或提供商", text: $modelSearch)
                .autocorrectionDisabled().textInputAutocapitalization(.never)
                .accessibilityIdentifier("modelSearch")
            if !modelSearch.isEmpty {
                Button("清空搜索", systemImage: "xmark.circle.fill") { modelSearch = "" }
                    .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
                    .frame(minWidth: 44, minHeight: 44)
            }
            Text(matches.count.formatted()).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }.frame(minHeight: 44)
        if matches.isEmpty { Text("没有匹配的模型").foregroundStyle(.secondary) }
        ForEach(matches.indices, id: \.self) { i in
            let model = matches[i]
            let id = model.string("id")
            let name = model.string("name")
            Button {
                choosingModel = false
                modelSearch = ""
                if !options.selected(model) { update("model", id) }
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    choice(name.isEmpty ? id : name, active: options.selected(model))
                    let details = [model.string("provider"), name.isEmpty || name == id ? "" : id]
                        .filter { !$0.isEmpty }.joined(separator: " · ")
                    if !details.isEmpty {
                        Text(verbatim: details).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }.frame(minHeight: 44).contentShape(Rectangle())
            }.accessibilityIdentifier("model-" + id).disabled(disabled)
        }
    }

    private func choice(_ name: String, active: Bool) -> some View {
        HStack { Text(name); Spacer(); if active { Image(systemName: "checkmark") } }
    }

    @ViewBuilder private var handover: some View {
        Picker("接收工具", selection: $target) {
            Text("请选择").tag("")
            ForEach(space.tools.filter { $0 != chat.entry.tool }, id: \.self) { name in
                Label { Text(verbatim: name) } icon: { AgentIcon(tool: name) }.tag(name)
            }
        }
        TextField("交接说明", text: $text, axis: .vertical)
        Toggle("包含会话上下文", isOn: $context)
        Button("交接并打开新会话") {
            chat.perform {
                let reply = try await chat.link.call("handover_session", [
                    "source_session_id": chat.entry.sessionID, "target_tool": target,
                    "cwd": chat.entry.cwd, "handover_note": text, "include_context": context], "handover_session_resp")
                try space.activate(reply.object("target_session"))
            }
        }.disabled(chat.busy || target.isEmpty)
    }

    @ViewBuilder private var compact: some View {
        TextField("需要保留的内容（可选）", text: $text, axis: .vertical)
        Button("开始压缩") {
            chat.perform {
                let reply = try await chat.link.call("compact_session", ["session_id": chat.entry.sessionID,
                    "instructions": text], "compact_session_resp")
                guard reply.flag("started") else { throw LinkError.rejected(reply.string("status")) }
                dismiss()
            }
        }.disabled(chat.busy)
    }

    @ViewBuilder private var aside: some View {
        ForEach(chat.aside.indices, id: \.self) { i in
            Text(chat.aside[i]["text"] ?? "").textSelection(.enabled)
                .foregroundStyle(chat.aside[i]["role"] == "user" ? Color.secondary : Color.primary)
        }
        TextField("单独追问", text: $text, axis: .vertical)
        Button("提问") {
            let question = text
            chat.perform {
                var body = chat.fields
                body["conversation_id"] = chat.conversation
                body["question"] = question
                body["history"] = chat.aside
                if let quote = chat.quote {
                    body["quote_excerpt"] = quote.preview
                    body["quote_author"] = quote.role == .user ? "user" : "assistant"
                }
                let reply = try await chat.link.call("btw_query", body, "btw_query_resp")
                chat.aside.append(["role": "user", "text": question])
                chat.aside.append(["role": "assistant", "text": reply.string("answer")])
                if text == question { text = "" }
            }
        }.disabled(chat.busy || text.isEmpty)
    }
}
