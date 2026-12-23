import Foundation

struct DownloadItem: Identifiable, Codable, Equatable {
    let id: String
    let name: String
    let hash: Data
    let size: Int
    var downloadedAt: Date?

    static func pending(_ items: [Self], query: String, history: [Self]) -> [Self] {
        let known = Dictionary(history.map { ($0.id, $0.hash) }, uniquingKeysWith: { first, _ in first })
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return items.filter { item in
            guard term.isEmpty || item.name.localizedCaseInsensitiveContains(term) else { return false }
            guard let hash = known[item.id] else { return true }
            return !item.hash.isEmpty && item.hash != hash
        }
    }

    static func attachments(in messages: [ChatMessage], size: (String) -> Int) -> [Self] {
        var seen = Set<String>()
        var items: [Self] = []
        for message in messages.reversed() {
            for case let .media(id, name, hash) in message.blocks {
                guard !id.isEmpty, seen.insert(id).inserted else { continue }
                items.append(Self(id: id, name: name, hash: hash, size: size(id)))
            }
        }
        return items
    }
}
