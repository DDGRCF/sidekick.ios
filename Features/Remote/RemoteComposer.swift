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
    var avatar: AgentIdentity? = nil

    var body: some View {
        let value = chat.timeline.streaming
        if chat.running && !chat.closed {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    AgentIconOrAvatar(tool: chat.entry.tool, identity: avatar, iconSize: 22, avatarSize: 24, phase: "working")
                    Text(verbatim: avatar?.name ?? (chat.options.modelID.isEmpty ? chat.entry.tool : chat.options.modelTitle))
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                    ProgressView().controlSize(.small)
                    Text(value.string("status").isEmpty ? NSLocalizedString("处理中", comment: "") : value.string("status"))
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
    @State private var desktop = false
    @Environment(\.horizontalSizeClass) private var width

    var body: some View {
        Menu("会话操作", systemImage: "ellipsis") {
            if space.capabilities.contains("desktop_preview_v5") {
                Button("远程桌面", systemImage: "display") { desktop = true }
                    .disabled(!chat.connected)
                    .accessibilityIdentifier("openDesktop")
            }
            if chat.canWrite {
                if !chat.entry.terminal {
                    if width == .regular && space.supportsPTY {
                        Menu("并排终端", systemImage: "rectangle.split.2x1") {
                            Button("新建独立 Shell", systemImage: "plus") {
                                chat.perform { try await space.start(tool: "shell", cwd: chat.entry.cwd, terminal: true, beside: chat) }
                            }.disabled(chat.busy || chat.entry.cwd.isEmpty)
                            ForEach(space.terminals) { item in
                                Button(item.label) { space.showTerminal(item) }
                            }
                        }
                    }
                    Button("模型与权限", systemImage: "slider.horizontal.3") { chat.panel = .config }
                    Button("交接会话", systemImage: "arrow.right.arrow.left") { chat.panel = .handover }
                    Button("压缩上下文", systemImage: "arrow.down.right.and.arrow.up.left") { chat.panel = .compact }
                }
                if (!chat.entry.terminal && space.capabilities.contains("native_pty_v1")) ||
                    (chat.entry.terminal && chat.entry.tool == "pi" && space.capabilities.contains("pi_terminal_return_v1")) {
                    Button(chat.entry.terminal ? NSLocalizedString("切回对话", comment: "") : NSLocalizedString("切到终端", comment: ""), systemImage: "terminal") { switching = true }
                        .disabled(chat.busy || chat.running || !chat.requests.isEmpty)
                }
                Button("工作区改动", systemImage: "point.3.connected.trianglepath.dotted") { chat.panel = .context }
            }
            if chat.pty == nil {
                Button("附件与传输", systemImage: "paperclip") { chat.panel = .transfers }
                    .accessibilityIdentifier("openTransfers")
            }
            if let library = space.account.library, !chat.timeline.messages.isEmpty {
                Button("保存离线副本", systemImage: "tray.and.arrow.down") {
                    do {
                        try library.save(chat.timeline.messages, id: space.storageKey(chat.entry, forCopy: true),
                                         title: space.displayTitle(chat.entry), station: space.station.name, tool: chat.entry.tool)
                        let count = chat.timeline.messages.count
                        confirmation = count == 1
                            ? NSLocalizedString("已在本机保存 1 条消息，不含附件文件。可在工作站页查看。", comment: "")
                            : String(format: NSLocalizedString("已在本机保存 %1$@ 条消息，不含附件文件。可在工作站页查看。", comment: ""), "\(count)")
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
        .accessibilityIdentifier("chatMenu")
        .fullScreenCover(isPresented: $desktop) { DesktopView(chat: chat) }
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let space: RemoteWorkspace
    let editing: FocusState<Bool>.Binding
    var avatarController: AgentAvatarController? = nil
    let jump: (String) -> Void
    @State private var importing = false
    @State private var photos = false
    @State private var pickedPhotos: [PhotosPickerItem] = []
    @State private var selection: AttachmentSelection?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let receipt = chat.receipt {
                Label(String(format: NSLocalizedString("已提交 · %@", comment: ""), receipt.label), systemImage: "checkmark.shield.fill")
                    .font(.footnote.weight(.medium)).foregroundStyle(SidekickStyle.accent)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12)
                    .accessibilityIdentifier("approvalReceipt")
                    .task(id: receipt.id) {
                        do { try await Task.sleep(for: .seconds(3)) } catch { return }
                        if chat.receipt?.id == receipt.id { chat.receipt = nil }
                    }
            }
            transferProgress
            if let issue = chat.storageError {
                Text(String(format: NSLocalizedString("草稿存储异常 · %@", comment: ""), issue)).font(.footnote).foregroundStyle(.red)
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
                    Text(chat.entry.relation == 1 ? NSLocalizedString("子任务 · 只读", comment: "") : NSLocalizedString("历史记录 · 只读", comment: "")).foregroundStyle(.secondary)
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
                            Text(request.string("title").isEmpty ? NSLocalizedString("等待你的回复", comment: "") : request.string("title"))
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
        .sensoryFeedback(.success, trigger: chat.receipt?.id) { _, new in new != nil }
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
                guard urls.count <= 6 else { throw LinkError.rejected(NSLocalizedString("一次最多选择 6 个附件，请分批添加。", comment: "")) }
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
                    Text(item.cancelled ? NSLocalizedString("正在取消…", comment: "") : item.name).lineLimit(1).truncationMode(.middle)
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
        let options = chat.options
        let window = QuotaWindow.current(space.quota(for: chat), model: options.modelID, name: options.modelTitle)
            .max { $0.used < $1.used }
        let level = chat.config.string("thinking_level")
        let usage = [options.contextPercent.map { String(format: NSLocalizedString("上下文已用 %1$@%%", comment: ""), "\($0)") },
                     window.map { String(format: NSLocalizedString("%1$@ 剩余 %2$@%%", comment: ""), "\($0.label)", "\(100 - $0.used)") }].compactMap { $0 }.joined(separator: "，")
        let elevated = (2...4).contains(chat.config.number("runtime_mode"))
        return Button {
            UISelectionFeedbackGenerator().selectionChanged()
            chat.panel = .config
        } label: {
            ZStack {
                if let percent = options.contextPercent {
                    let tint: Color = percent >= 85 ? .red : percent >= 60 ? .orange : SidekickStyle.accent
                    Circle().stroke(Color.secondary.opacity(0.18), lineWidth: 2).padding(2)
                    if percent > 0 {
                        Circle().trim(from: 0, to: CGFloat(percent) / 100)
                            .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                            .rotationEffect(.degrees(-90)).padding(2)
                    }
                }
                AgentIcon(tool: chat.entry.tool, size: 20)
            }
            .frame(width: 36, height: 36)
            .overlay(alignment: .bottomTrailing) {
                if elevated {
                    Circle().fill(.purple).frame(width: 7, height: 7)
                        .padding(2).background(SidekickStyle.surface, in: Circle())
                }
            }
        }
        .buttonStyle(ComposerModelButtonStyle())
        .accessibilityLabel(Text(verbatim: String(format: NSLocalizedString("模型与思考设置 · %@", comment: ""), options.modelTitle +
                                 (level.isEmpty ? "" : " · " + ReasoningScale.label(level)))))
        .accessibilityValue(Text(verbatim: ListFormatter.localizedString(byJoining: [chat.entry.tool, usage, elevated ? NSLocalizedString("非默认权限", comment: "") : ""].filter { !$0.isEmpty })))
        .accessibilityIdentifier("modelSettings")
    }

    private var input: some View {
        let expanded = editing.wrappedValue || !chat.draft.isEmpty || chat.quote != nil ||
            selection != nil || chat.progress?.uploading == true
        return VStack(alignment: .leading, spacing: 0) {
            // Keep the same field mounted while the controls move, preserving focus and IME composition.
            HStack(spacing: 4) {
                if !expanded { attachmentMenu }
                TextField(chat.entry.terminal ? NSLocalizedString("输入终端指令", comment: "") : NSLocalizedString("发消息，或用 @ 引用文件", comment: ""), text: $chat.draft, axis: .vertical)
                    .textInputAutocapitalization(chat.entry.terminal ? .never : .sentences)
                    .focused(editing).lineLimit(1...(expanded ? 6 : 1)).autocorrectionDisabled()
                    .accessibilityIdentifier("remoteDraft")
                    .padding(.horizontal, expanded ? 12 : 0)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture { editing.wrappedValue = true }
                    .onChange(of: chat.draft) { oldValue, newValue in
                        avatarController?.onType(delta: newValue.count - oldValue.count, text: newValue, cursor: newValue.count)
                    }
                if !expanded { sendButton }
            }
            if expanded {
                HStack(spacing: 0) {
                    attachmentMenu
                    if chat.entry.terminal {
                        Text("终端").font(.footnote).foregroundStyle(.secondary)
                    } else if !chat.config.isEmpty {
                        modelButton
                        Button { chat.panel = .config } label: {
                            HStack(spacing: 5) {
                                Text(verbatim: chat.options.modelTitle)
                                    .font(.footnote.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                                let level = chat.config.string("thinking_level")
                                if !level.isEmpty {
                                    Text(verbatim: ReasoningScale.label(level))
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Image(systemName: "chevron.down").font(.caption2.weight(.bold))
                            }.frame(minHeight: 44).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityHidden(true)
                    }
                    Spacer(minLength: 0)
                    sendButton
                }
                .transition(.opacity)
            }
        }
        .padding(8)
        .modifier(ComposerSurface(focused: editing.wrappedValue))
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: expanded)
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
            ComposerSendButton(ready: ready) {
                avatarController?.onSend()
                chat.send()
            }.accessibilityIdentifier("remoteSend")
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

private struct ComposerModelButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
            .frame(width: 48, height: 48)
            .background(.primary.opacity(configuration.isPressed ? 0.07 : 0), in: .rect(cornerRadius: 12))
            .contentShape(Rectangle())
    }
}

struct ComposerSendButton: View {
    let ready: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.up").font(.system(size: 17, weight: .semibold))
                .foregroundStyle(ready ? Color.white : .secondary).frame(width: 36, height: 36)
                .background {
                    if ready { Circle().fill(SidekickStyle.action) }
                    else { Circle().fill(.primary.opacity(0.07)) }
                }
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }.disabled(!ready).accessibilityLabel("发送")
    }
}
