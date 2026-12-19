import SwiftUI

struct ComposerSuggestions: View {
    let chat: RemoteChat
    let token: ComposerToken
    @State private var results: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(results, id: \.self) { suggestion in
                Button {
                    guard ComposerToken(chat.draft) == token else { return }
                    chat.draft = token.inserting(suggestion)
                } label: {
                    Label(suggestion, systemImage: token.command ? "slash.circle" : "doc")
                        .font(.footnote.monospaced()).lineLimit(1).truncationMode(.middle)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
            }
        }
        .padding(.horizontal, 12)
        .task(id: chat.draft) {
            results = []
            do {
                try await Task.sleep(for: .milliseconds(220))
                let options: [String]
                if token.command {
                    let reply = try await chat.link.call("list_commands", chat.fields, "commands")
                    options = reply.rows("commands").map { $0.string("name") }.filter {
                        token.query.isEmpty || $0.localizedCaseInsensitiveContains(token.query)
                    }
                } else {
                    let reply = try await chat.link.call("list_files", ["session_id": chat.entry.sessionID,
                        "cwd": chat.entry.cwd, "query": token.query, "limit": 8], "files")
                    options = reply.rows("files").map { $0.string("rel_path") }
                }
                try Task.checkCancellation()
                var seen = Set<String>()
                results = Array(options.filter { !$0.isEmpty && seen.insert($0).inserted }.prefix(3))
            } catch {
                // The explicit command and file pickers report errors. Typing stays uninterrupted.
            }
        }
    }
}
