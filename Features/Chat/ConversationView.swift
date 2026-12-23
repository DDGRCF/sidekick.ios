import SwiftUI

struct ConversationView: View {
    let session: DemoSession?
    private var offline: SavedThread?
    private var savedStore: SummaryStore?
    @State private var temporaryStore = SummaryStore()
    private var savedMessages: [ChatMessage] = []
    let remote: RemoteChat?
    let space: RemoteWorkspace?
    @State private var follow = true
    @State private var inspecting = false
    private var messages: [ChatMessage] { remote?.timeline.messages ?? session?.messages ?? savedMessages }
    @Environment(\.horizontalSizeClass) private var width
    @AppStorage private var quoteID: String
    @State private var searching = false
    @State private var query = ""
    @State private var position = 0
    @State private var hits: [String] = []
    @FocusState private var editing: Bool

    init(session: DemoSession) {
        remote = nil
        space = nil
        self.session = session
        _quoteID = AppStorage(wrappedValue: "", session.draftKey + ".quote")
    }

    init(remote: RemoteChat, space: RemoteWorkspace) {
        self.remote = remote
        self.space = space
        session = nil
        _quoteID = AppStorage(wrappedValue: "", "demo.unused")
    }

    init(copy: SavedThread, messages: [ChatMessage], store: SummaryStore) {
        savedStore = store
        session = nil
        remote = nil
        space = nil
        offline = copy
        savedMessages = messages
        _quoteID = AppStorage(wrappedValue: "", "demo.unused")
    }

    private var currentHit: String? {
        hits.indices.contains(position) ? hits[position] : nil
    }

    private var navigationTitle: String {
        if let remote, let space { return space.displayTitle(remote.entry) }
        if let offline, let savedStore { return savedStore.title("copy/" + offline.id, fallback: offline.title) }
        return NSLocalizedString("本地演示", comment: "")
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    if let remote {
                        TranscriptHeader(chat: remote)
                    } else if let offline {
                        Text(String(format: NSLocalizedString("离线副本 · %1$@", comment: ""), "\(offline.savedAt.formatted())")).font(.footnote).foregroundStyle(.secondary)
                    } else if let session {
                        Text(session.title)
                        .font(.title.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    }
                    ForEach(messages) { message in
                        messageView(message)
                            .id(message.id)
                    }
                    if let remote {
                        StreamingReply(chat: remote)
                        Color.clear.frame(height: 1).id("tail")
                            .onScrollVisibilityChange { follow = $0 }
                    }
                }
                .padding(.horizontal, width == .regular ? 32 : 20)
                .padding(.vertical, width == .regular ? 32 : 16)
                .frame(maxWidth: SidekickStyle.readingWidth)
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(remote != nil && follow && !searching ? .bottom : nil, for: .sizeChanges)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    if let remote, let space, !remote.entry.terminal {
                        let key = space.summaryKey(remote.entry, conversation: remote.conversation)
                        ConversationHeading(store: space.summaries, key: key, original: remote.entry.label,
                                            remote: remote, messages: messages)
                            .id(key)
                    } else if let offline, let savedStore {
                        ConversationHeading(store: savedStore, key: "copy/" + offline.id,
                            original: offline.title, remote: nil, messages: messages)
                    } else if let session {
                        ConversationHeading(store: temporaryStore, key: "demo/" + session.id,
                            original: NSLocalizedString("本地演示", comment: ""), remote: nil, messages: messages)
                    } else if let remote {
                        Text(verbatim: remote.entry.label).font(.headline)
                    }
                }
            }
            .background(SidekickStyle.paper)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("搜索消息", systemImage: "magnifyingglass") {
                        editing = false
                        searching.toggle()
                        if !searching { query = "" }
                    }
                    .accessibilityIdentifier("searchMessages")
                }
            }
            .toolbar {
                if let remote, let space {
                    if width == .regular && remote.canWrite {
                        ToolbarItem(placement: .primaryAction) {
                            Button("工作区检查器", systemImage: "sidebar.right") { inspecting.toggle() }
                                .accessibilityIdentifier("workspaceInspector")
                        }
                    }
                    ToolbarItem(placement: .primaryAction) { ChatMenu(chat: remote, space: space) }
                }
            }
            .inspector(isPresented: $inspecting) {
                if let remote, let space {
                    ChatTools(panel: .context, chat: remote, space: space)
                        .inspectorColumnWidth(min: 290, ideal: 340, max: 440)
                }
            }
            .onChange(of: remote?.canWrite) { _, writable in
                if writable != true { inspecting = false }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if searching {
                    ConversationSearch(query: $query, position: $position, count: hits.count) {
                        searching = false
                        query = ""
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let remote, let space, !searching {
                    VStack(spacing: 0) {
                        if !follow {
                            Button("回到最新", systemImage: "arrow.down") {
                                proxy.scrollTo("tail", anchor: .bottom)
                            }
                            .font(.footnote.weight(.medium))
                            .padding(.horizontal, 16)
                            .frame(minHeight: 44)
                            .glassEffect()
                            .accessibilityIdentifier("jumpToLatest")
                        }
                        RemoteComposer(chat: remote, space: space, editing: $editing) { id in
                            editing = false
                            proxy.scrollTo(id, anchor: .top)
                        }
                    }
                } else if let session, !searching {
                    DraftComposer(session: session, editing: $editing,
                                  quote: session.messages.first { $0.id == quoteID },
                                  removeQuote: { quoteID = "" },
                                  jump: { editing = false; proxy.scrollTo(quoteID, anchor: .top) })
                }
            }
            .onChange(of: query) { _, text in
                position = 0
                hits = ChatMessage.results(in: messages, query: text)
            }
            .onChange(of: remote?.timeline.revision) { previous, value in
                if searching {
                    position = 0
                    hits = ChatMessage.results(in: messages, query: query)
                } else if follow || previous == 0 {
                    proxy.scrollTo("tail", anchor: .bottom)
                }
            }
            .onChange(of: remote?.timeline.streaming.number("revision")) { _, _ in
                if follow && !searching { proxy.scrollTo("tail", anchor: .bottom) }
            }
            .onChange(of: currentHit) { _, id in
                if let id { proxy.scrollTo(id, anchor: .top) }
            }
        }
    }

    private func messageView(_ message: ChatMessage) -> some View {
        let term = message.id == currentHit ? query.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        let user = message.role == .user
        let blocks = remote?.timeline.displayBlocks(for: message) ?? message.blocks
        let quotable = remote?.canWrite ?? (session != nil)
        return VStack(alignment: .leading, spacing: 8) {
            if !user {
                HStack(spacing: 8) {
                    if message.role == .assistant {
                        if let tool = remote?.entry.tool ?? offline?.tool { AgentIcon(tool: tool, size: 24) }
                        else { DockletMark(size: 24) }
                    }
                    Text(author(message.role)).font(.subheadline.weight(.semibold))
                    Spacer()
                    if quotable { MessageActions(message: message) { reply(message) } }
                }
            }
            HStack(alignment: .center, spacing: 4) {
                if user {
                    Spacer(minLength: 12)
                    if quotable { MessageActions(message: message) { reply(message) } }
                }
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                        content(block, term: term)
                    }
                }
                .padding(.horizontal, user ? 16 : 0)
                .padding(.vertical, user ? 12 : 0)
                .background(user ? SidekickStyle.prompt : Color.clear,
                            in: .rect(topLeadingRadius: 20, bottomLeadingRadius: 20,
                                      bottomTrailingRadius: 6, topTrailingRadius: 20))
                if !user { Spacer(minLength: 0) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .contextMenu {
            if quotable { Button("引用", systemImage: "arrowshape.turn.up.left") { reply(message) } }
            Button("复制全文", systemImage: "doc.on.doc") { UIPasteboard.general.string = message.markdown }
            ShareLink(item: message.markdown) { Label("分享消息", systemImage: "square.and.arrow.up") }
        }
    }

    private func author(_ role: ChatMessage.Role) -> String {
        switch role {
        case .user: NSLocalizedString("我", comment: "")
        case .assistant: remote?.entry.tool ?? offline?.tool ?? (offline == nil ? "Docklet" : NSLocalizedString("回复", comment: ""))
        case .system: NSLocalizedString("系统", comment: "")
        case .tool: NSLocalizedString("工具", comment: "")
        }
    }

    private func reply(_ message: ChatMessage) {
        searching = false
        query = ""
        if let remote { remote.quote = message } else { quoteID = message.id }
        editing = true
    }

    @ViewBuilder private func content(_ block: ChatMessage.Block, term: String) -> some View {
        switch block {
        case .text(let text):
            MessageProse(source: text, term: term)
        case let .code(filename, source):
            CodeSnippet(filename: filename, code: source, query: term)
        case let .detail(title, content):
            DisclosureGroup {
                Text(AttributedString(content).marking(term)).font(.footnote.monospaced())
                    .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            } label: {
                Label(title, systemImage: title == NSLocalizedString("思考", comment: "") ? "brain" : "terminal")
                    .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            }
            .padding(.leading, 12)
            .overlay(alignment: .leading) {
                Capsule().fill(SidekickStyle.accent.opacity(0.26)).frame(width: 2)
            }
        case let .media(id, name, hash):
            ChatAttachment(chat: remote, id: id, name: name, hash: hash)
                .id(id)
        }
    }
}

extension AttributedString {
    func marking(_ term: String) -> AttributedString {
        guard !term.isEmpty else { return self }
        var output = self
        let text = String(characters)
        var start = text.startIndex
        while start < text.endIndex,
              let match = text.range(of: term, options: .caseInsensitive, range: start..<text.endIndex, locale: .current),
              match.upperBound > start {
            if let range = Range(match, in: output) {
                output[range].backgroundColor = .yellow
                output[range].foregroundColor = .black
            }
            start = match.upperBound
        }
        return output
    }
}
