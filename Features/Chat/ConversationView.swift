import SwiftUI

struct ConversationView: View {
    let session: DemoSession
    @Environment(\.horizontalSizeClass) private var width
    @AppStorage private var quoteID: String
    @State private var searching = false
    @State private var query = ""
    @State private var position = 0
    @State private var hits: [String] = []
    @FocusState private var editing: Bool

    init(session: DemoSession) {
        self.session = session
        _quoteID = AppStorage(wrappedValue: "", session.draftKey + ".quote")
    }

    private var currentHit: String? {
        hits.indices.contains(position) ? hits[position] : nil
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    Text(session.title)
                        .font(.title.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    ForEach(session.messages) { message in
                        messageView(message)
                            .id(message.id)
                    }
                }
                .padding(.horizontal, width == .regular ? 32 : 20)
                .padding(.vertical, width == .regular ? 32 : 16)
                .frame(maxWidth: SidekickStyle.readingWidth)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("本地演示")
            .navigationBarTitleDisplayMode(.inline)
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
            .safeAreaInset(edge: .top, spacing: 0) {
                if searching {
                    ConversationSearch(query: $query, position: $position, count: hits.count) {
                        searching = false
                        query = ""
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !searching {
                    DraftComposer(session: session, editing: $editing,
                                  quote: session.messages.first { $0.id == quoteID },
                                  removeQuote: { quoteID = "" },
                                  jump: { editing = false; proxy.scrollTo(quoteID, anchor: .top) })
                }
            }
            .onChange(of: query) { _, text in
                position = 0
                hits = ChatMessage.results(in: session.messages, query: text)
            }
            .onChange(of: currentHit) { _, id in
                if let id { proxy.scrollTo(id, anchor: .top) }
            }
        }
    }

    private func messageView(_ message: ChatMessage) -> some View {
        let term = message.id == currentHit ? query.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        return VStack(alignment: .leading, spacing: 12) {
            if message.role == .assistant {
                HStack(spacing: 8) {
                    TerminalMark()
                    Text("Sidekick").font(.headline)
                    Rectangle().fill(.quaternary).frame(height: 1).padding(.leading, 4)
                }
            }
            ForEach(Array(message.blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .text(let text):
                    Text(AttributedString(text).marking(term))
                        .foregroundStyle(message.role == .user ? Color.secondary : Color.primary)
                        .lineSpacing(5)
                        .textSelection(.enabled)
                case let .code(filename, source):
                    CodeSnippet(filename: filename, code: source, query: term)
                }
            }
            MessageActions(message: message) {
                searching = false
                query = ""
                quoteID = message.id
                editing = true
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
