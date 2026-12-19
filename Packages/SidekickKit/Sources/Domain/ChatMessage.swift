import Foundation

struct ChatMessage: Identifiable, Codable, Sendable {
    enum Role: Codable, Sendable { case user, assistant, system, tool }

    enum Block: Codable, Sendable {
        case text(String)
        case detail(title: String, content: String)
        case media(id: String, name: String, hash: Data)
        case code(filename: String, source: String)

        var markdown: String {
            switch self {
            case .text(let text): text
            case .detail(let title, let content): title + "\n" + content
            case .media(_, let name, _): name
            case let .code(filename, source):
                filename + "\n```\n" + source + "\n```"
            }
        }
    }

    let id: String
    let role: Role
    let blocks: [Block]

    var markdown: String { blocks.map(\.markdown).joined(separator: "\n\n") }

    var preview: String {
        for block in blocks {
            if case let .text(text) = block { return text }
        }
        return markdown
    }

    func quoting(in draft: String) -> String {
        let quote = markdown.components(separatedBy: "\n").map { "> " + $0 }.joined(separator: "\n")
        return draft.isEmpty ? quote : quote + "\n\n" + draft
    }

    static func results(in messages: [Self], query: String) -> [String] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return [] }
        return messages.reversed().compactMap { message in
            let hit = message.blocks.contains { block in
                switch block {
                case .text, .media, .detail: block.markdown.localizedCaseInsensitiveContains(term)
                case let .code(filename, source):
                    filename.localizedCaseInsensitiveContains(term) || source.localizedCaseInsensitiveContains(term)
                }
            }
            return hit ? message.id : nil
        }
    }
}
