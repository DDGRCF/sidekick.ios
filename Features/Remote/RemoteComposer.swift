import SwiftUI
import QuickLook
import PhotosUI

struct TranscriptHeader: View {
    let chat: RemoteChat

    var body: some View {
        if chat.entry.terminal {
            ScrollView(.horizontal) {
                Text(verbatim: chat.screen).font(.caption.monospaced()).textSelection(.enabled)
                    .padding(14).foregroundStyle(.white)
            }.background(SidekickStyle.editor, in: .rect(cornerRadius: 12))
        } else if chat.loading {
            ProgressView().frame(maxWidth: .infinity)
        } else if chat.timeline.hasMore {
            Button("加载更早的消息") { Task { await chat.history(earlier: true) } }
                .font(.subheadline).frame(maxWidth: .infinity, minHeight: 44)
        } else if chat.connected && chat.timeline.messages.isEmpty && !chat.running {
            Text(chat.entry.cwd).font(.footnote.monospaced()).foregroundStyle(.secondary)
        }
    }
}

struct StreamingReply: View {
    let chat: RemoteChat

    var body: some View {
        let value = chat.timeline.streaming
        if chat.running && !chat.closed {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    ProgressView().controlSize(.small)
                    Text(value.string("status").isEmpty ? "处理中" : value.string("status"))
                }.font(.footnote).foregroundStyle(.secondary)
                if value.flag("active") {
                    if !value.string("thinking").isEmpty {
                        DisclosureGroup("思考") { Text(verbatim: value.string("thinking")) }
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    Text(verbatim: value.string("text")).lineSpacing(5).textSelection(.enabled)
                }
            }
        }
    }
}

struct ChatMenu: View {
    let chat: RemoteChat
    let space: RemoteWorkspace
    @State private var confirmation: String?
    @State private var stopping = false
    @State private var switching = false

    var body: some View {
        Menu("会话操作", systemImage: "ellipsis") {
            if chat.canWrite {
                if !chat.entry.terminal {
                    Button("模型与权限", systemImage: "slider.horizontal.3") { chat.panel = .config }
                    Button("交接会话", systemImage: "arrow.right.arrow.left") { chat.panel = .handover }
                    Button("压缩上下文", systemImage: "arrow.down.right.and.arrow.up.left") { chat.panel = .compact }
                }
                if (!chat.entry.terminal && space.capabilities.contains("native_pty_v1")) ||
                    (chat.entry.terminal && chat.entry.tool == "pi" && space.capabilities.contains("pi_terminal_return_v1")) {
                    Button(chat.entry.terminal ? "切回对话" : "切到终端", systemImage: "terminal") { switching = true }
                        .disabled(chat.busy || chat.running || !chat.requests.isEmpty)
                }
                Button("工作区改动", systemImage: "point.3.connected.trianglepath.dotted") { chat.panel = .context }
            }
            if !chat.transfers.isEmpty {
                Button("本次传输", systemImage: "arrow.up.arrow.down") { chat.panel = .transfers }
                    .disabled(!chat.connected)
            }
            if let library = space.account.library, !chat.timeline.messages.isEmpty {
                Button("保存离线副本", systemImage: "tray.and.arrow.down") {
                    do {
                        try library.save(chat.timeline.messages, id: space.storageKey(chat.entry),
                                         title: chat.entry.label, station: space.station.name)
                        confirmation = "已在本机保存 \(chat.timeline.messages.count) 条消息，不含附件文件。可在工作站页查看。"
                    } catch { confirmation = error.localizedDescription }
                }
            }
            if !chat.conversation.isEmpty {
                Button("复制对话 ID", systemImage: "doc.on.doc") { UIPasteboard.general.string = chat.conversation }
                Button("关联会话", systemImage: "list.bullet.indent") { chat.panel = .related }
                    .disabled(!chat.connected)
                if chat.entry.relation != 1 && chat.entry.tool.lowercased() == "codex" {
                    Button("新建分支", systemImage: "arrow.triangle.branch") {
                        chat.perform { try await space.start(tool: chat.entry.tool, cwd: chat.entry.cwd,
                                                             resume: chat.conversation, fork: true) }
                    }.disabled(space.link == nil || chat.busy)
                }
            }
            if chat.canWrite {
                if chat.running && !chat.entry.terminal {
                    Button("停止生成", systemImage: "stop.fill") {
                        chat.perform { _ = try await chat.link.call("interrupt_turn", chat.base) }
                    }
                }
                Button("结束会话", systemImage: "stop.circle", role: .destructive) { stopping = true }
            }
        }
        .alert("离线副本", isPresented: Binding(get: { confirmation != nil },
               set: { if !$0 { confirmation = nil } })) {
            Button("好") { confirmation = nil }
        } message: { Text(confirmation ?? "") }
        .confirmationDialog("切换会重启工作站上的工具进程，继续吗？", isPresented: $switching, titleVisibility: .visible) {
            Button("确认切换") { chat.perform { try await space.switchMode(chat) } }
        }
        .confirmationDialog("结束工作站上的会话？", isPresented: $stopping, titleVisibility: .visible) {
            Button("结束会话", role: .destructive) {
                chat.perform {
                    _ = try await chat.link.call("stop_session", chat.base)
                    chat.finish()
                }
            }
        }
    }
}

struct RemoteComposer: View {
    @Bindable var chat: RemoteChat
    @Environment(\.colorScheme) private var scheme
    let space: RemoteWorkspace
    let editing: FocusState<Bool>.Binding
    let jump: (String) -> Void
    @State private var importing = false
    @State private var photos = false
    @State private var pickedPhotos: [PhotosPickerItem] = []
    @State private var selection: AttachmentSelection?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            transferProgress
            if let issue = chat.storageError {
                Text("草稿存储异常 · " + issue).font(.footnote).foregroundStyle(.red)
            }
            if let error = chat.error, chat.panel == nil {
                HStack {
                    Text(error).font(.footnote).foregroundStyle(.red)
                    Spacer()
                    Button("关闭", systemImage: "xmark") { chat.error = nil }.labelStyle(.iconOnly)
                        .buttonStyle(MessageButtonStyle(size: 13))
                }
            }
            if space.link == nil {
                Button("已断开 · 重新连接") { Task { await space.reconnect() } }.disabled(space.busy)
                if let error = space.error, error != LinkError.offline.localizedDescription {
                    Text(error).font(.footnote)
                }
            } else if chat.closed {
                Text("会话已结束").foregroundStyle(.secondary)
            } else if !chat.connected {
                if chat.error == nil { ProgressView() }
                else { Button("重试订阅") { Task { await chat.load(chat.link) } } }
            } else if chat.entry.sessionID.isEmpty {
                if chat.entry.relation == 1 || (!chat.entry.resumable && chat.entry.liveID.isEmpty) {
                    Text(chat.entry.relation == 1 ? "子任务 · 只读" : "历史记录 · 只读").foregroundStyle(.secondary)
                } else {
                    Button("继续这段对话", systemImage: "arrow.turn.up.right") {
                        chat.perform { try await space.resume(chat.entry) }
                    }.disabled(chat.busy)
                }
            } else {
                if let request = chat.requests.first, request.number("kind") != 1 {
                    Button { chat.panel = .request } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "questionmark.bubble.fill")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(Color.orange)
                                .frame(width: 32, height: 32)
                                .background(Color.orange.opacity(0.12), in: .rect(cornerRadius: 10))
                            Text(request.string("title").isEmpty ? "等待你的回复" : request.string("title"))
                                .font(.callout.weight(.medium)).lineLimit(2).multilineTextAlignment(.leading)
                            Spacer(minLength: 4)
                            Text("查看").font(.subheadline.weight(.semibold)).foregroundStyle(SidekickStyle.accent)
                        }
                        .padding(.horizontal, 12).frame(minHeight: 52).contentShape(Rectangle())
                        .background(Color.orange.opacity(0.075), in: .rect(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("pendingRequest")
                }
                if let quote = chat.quote {
                    HStack {
                        Button { jump(quote.id) } label: {
                            Label(quote.preview, systemImage: "quote.opening").font(.subheadline).lineLimit(2)
                                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Button("取消引用", systemImage: "xmark") { chat.quote = nil }.labelStyle(.iconOnly)
                            .buttonStyle(MessageButtonStyle(size: 13))
                    }.padding(.leading, 10)
                }
                if chat.entry.terminal || chat.dialog.flag("open") { keys }
                if !chat.entry.terminal, editing.wrappedValue, let token = ComposerToken(chat.draft) {
                    ComposerSuggestions(chat: chat, token: token)
                }
                if let request = chat.requests.first, request.number("kind") == 1 {
                    InlineApproval(chat: chat, item: request)
                        .id(request.string("request_id"))
                }
                input
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .frame(maxWidth: SidekickStyle.readingWidth).frame(maxWidth: .infinity)
        .background(SidekickStyle.paper)
        .sheet(item: $chat.panel) { panel in
            ChatTools(panel: panel, chat: chat, space: space)
                .presentationDragIndicator(panel == .request ? .visible : .automatic)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.data], allowsMultipleSelection: true) { result in
            do {
                let urls = try result.get()
                guard !urls.isEmpty else { return }
                guard urls.count <= 6 else { throw LinkError.rejected("一次最多选择 6 个附件，请分批添加。") }
                selection = AttachmentSelection(files: urls)
            } catch { chat.error = error.localizedDescription }
        }
        .photosPicker(isPresented: $photos, selection: $pickedPhotos, maxSelectionCount: 6,
                      selectionBehavior: .ordered, matching: .images, preferredItemEncoding: .current)
        .onChange(of: pickedPhotos) { _, items in
            guard !items.isEmpty else { return }
            selection = AttachmentSelection(photos: items)
            pickedPhotos = []
        }
        .sheet(item: $selection) { items in
            AttachmentReview(chat: chat, selection: items)
        }
        .onChange(of: chat.canWrite) { _, active in
            if !active { selection = nil }
        }
        .quickLookPreview(Binding(get: { chat.preview }, set: { if $0 == nil { chat.clearPreview() } }))
    }

    @ViewBuilder private var transferProgress: some View {
        if let item = chat.progress {
            HStack(spacing: 10) {
                Image(systemName: item.uploading ? "arrow.up" : "arrow.down").font(.footnote)
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.cancelled ? "正在取消…" : item.name).lineLimit(1).truncationMode(.middle)
                    if item.total > 0 {
                        ProgressView(value: Double(item.completed), total: Double(item.total))
                    }
                }
                if item.total > 0 {
                    Text("\(100 * item.completed / item.total)%").monospacedDigit()
                }
                if !item.committing {
                    Button("取消传输", systemImage: "xmark") { chat.cancelTransfer() }
                        .buttonStyle(MessageButtonStyle(size: 14)).labelStyle(.iconOnly).disabled(item.cancelled)
                }
            }.font(.footnote).padding(.horizontal, 12)
        }
    }

    private var modelButton: some View {
        let options = SessionOptions(config: chat.config)
        let window = QuotaWindow.current(space.quota(for: chat), model: chat.config.string("model"))
            .max { $0.used < $1.used }
        let level = chat.config.string("thinking_level")
        return Button { chat.panel = .config } label: {
            HStack(spacing: 6) {
                Text(verbatim: chat.config.string("model")).fontWeight(.medium).truncationMode(.middle)
                if !level.isEmpty {
                    Text(verbatim: ReasoningScale.label(level))
                        .foregroundStyle(ReasoningPalette(scheme: scheme, scale: ReasoningScale(levels: options.levels),
                                                          level: level).accent)
                }
                Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                Spacer(minLength: 4)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        if let percent = options.contextPercent { Text("上下文 \(percent)%") }
                        if let window { Text("\(window.label) 余 \(100 - window.used)%") }
                    }.fixedSize()
                    if let window { Text("\(window.label) 余 \(100 - window.used)%").fixedSize() }
                    EmptyView()
                }.foregroundStyle(.secondary).font(.caption).monospacedDigit()
            }.font(.subheadline).lineLimit(1)
                .frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(chat.config.string("model") + " " + level)
            .accessibilityIdentifier("modelSettings")
    }

    private var input: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField(chat.entry.terminal ? "输入终端指令" : "发消息，或用 @ 引用文件", text: $chat.draft, axis: .vertical)
                .textInputAutocapitalization(chat.entry.terminal ? .never : .sentences)
                .focused(editing).lineLimit(1...6).autocorrectionDisabled()
                .accessibilityIdentifier("remoteDraft")
                .padding(.horizontal, 12).padding(.top, 12)
            HStack(spacing: 4) {
                attachmentMenu
                if !chat.entry.terminal && !chat.config.string("model").isEmpty {
                    modelButton
                } else {
                    Text(chat.entry.terminal ? "终端" : chat.entry.tool).font(.footnote).foregroundStyle(.secondary)
                    Spacer()
                }
                sendButton
            }
        }
        .padding(8)
        .modifier(ComposerSurface(focused: editing.wrappedValue))
    }

    private var attachmentMenu: some View {
        Menu {
            Button("选择照片", systemImage: "photo") { photos = true }
            Button("选择文件", systemImage: "paperclip") { importing = true }
            Button("引用工作区文件", systemImage: "at") { chat.panel = .files }
            Button("命令", systemImage: "slash.circle") { chat.panel = .commands }
            Button("旁白追问", systemImage: "bubble.left") { chat.panel = .btw }
        } label: {
            Image(systemName: "plus").font(.system(size: 18, weight: .medium))
                .frame(width: 36, height: 36).background(.primary.opacity(0.06), in: Circle())
                .frame(width: 44, height: 44)
        }.accessibilityLabel("添加内容").disabled(chat.busy)
    }

    @ViewBuilder private var sendButton: some View {
        if chat.busy {
            ProgressView().frame(width: 44, height: 44)
        } else if chat.running && !chat.entry.terminal && chat.draft.isEmpty {
            Button("停止生成", systemImage: "stop.fill") {
                chat.perform { _ = try await chat.link.call("interrupt_turn", chat.base) }
            }.labelStyle(.iconOnly).buttonStyle(MessageButtonStyle())
        } else {
            let ready = !chat.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            Button { chat.send() } label: {
                Image(systemName: "arrow.up").font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(SidekickStyle.paper).frame(width: 36, height: 36)
                    .background(ready ? SidekickStyle.accent : Color.secondary.opacity(0.32), in: Circle())
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }.disabled(!ready).accessibilityLabel("发送").accessibilityIdentifier("remoteSend")
        }
    }

    private var keys: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach([2, 3, 4, 5, 6, 7, 8, 9, 1, 10, 11], id: \.self) { key in
                    Button(["", "↵", "Esc", "Tab", "⇤", "⌫", "↑", "↓", "←", "→", "⌃C", "⌃D"][key]) { chat.key(key) }
                        .buttonStyle(MessageButtonStyle()).disabled(chat.busy)
                }
            }
        }.scrollIndicators(.hidden)
    }
}
