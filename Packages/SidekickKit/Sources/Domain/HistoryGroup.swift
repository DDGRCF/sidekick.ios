import Foundation

/// A single workspace supplies the entries. Conversation IDs are local to each tool.
struct HistoryKey: Hashable {
    let tool, conversation: String
}

extension RemoteEntry {
    var historyKey: HistoryKey { HistoryKey(tool: tool, conversation: conversation) }
    var sourceKey: HistoryKey? {
        guard (relation == 1 || relation == 2), !parent.isEmpty, parent != conversation else { return nil }
        return HistoryKey(tool: tool, conversation: parent)
    }

    func historyTime(now: Date = Date(), calendar: Calendar = .current) -> String {
        guard let updated else { return "" }
        if calendar.isDate(updated, inSameDayAs: now) {
            return String(format: "%02d:%02d", calendar.component(.hour, from: updated), calendar.component(.minute, from: updated))
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(updated, inSameDayAs: yesterday) { return NSLocalizedString("昨天", comment: "") }
        return String(format: "%02d-%02d", calendar.component(.month, from: updated), calendar.component(.day, from: updated))
    }

    func historyDetail(title: String, source: String? = nil) -> (text: String, folder: Bool) {
        let compact = title.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let excerpt = displayPreview == compact ? "" : displayPreview
        if let source, !source.isEmpty {
            let prefix = (relation == 2 ? NSLocalizedString("派生自 ", comment: "") : NSLocalizedString("上级 ", comment: "")) + source
            return (excerpt.isEmpty ? prefix : prefix + " · " + excerpt, false)
        }
        if !excerpt.isEmpty { return (excerpt, false) }
        if let folder { return (folder, true) }
        return (NSLocalizedString("暂无消息预览", comment: ""), false)
    }
}

struct HistoryGroup: Identifiable {
    let main: RemoteEntry
    var related: [RemoteEntry] = []
    var id: String { main.id }

    /// Follow each visible ancestor once. The first repeated key anchors a cycle.
    /// Keep pinned descendants accessible at the top, and flatten search results.
    static func group(_ entries: [RemoteEntry], pinned: Set<HistoryKey> = [], searching: Bool = false) -> [Self] {
        var index: [HistoryKey: RemoteEntry] = [:]
        var keys: [HistoryKey] = []
        for entry in entries where !entry.conversation.isEmpty && index[entry.historyKey] == nil {
            index[entry.historyKey] = entry
            keys.append(entry.historyKey)
        }
        var roots: [HistoryKey: HistoryKey] = [:]
        var offsets: [HistoryKey: Int] = [:]
        var groups: [Self] = []
        for key in keys {
            var current = key
            var path = Set<HistoryKey>()
            while !searching, roots[current] == nil, path.insert(current).inserted,
                  !pinned.contains(current), let parent = index[current]?.sourceKey, index[parent] != nil {
                current = parent
            }
            let root = roots[current] ?? current
            for member in path { roots[member] = root }
            guard let main = index[root], let entry = index[key] else { continue }
            if offsets[root] == nil {
                offsets[root] = groups.count
                groups.append(Self(main: main))
            }
            if key != root, let offset = offsets[root] { groups[offset].related.append(entry) }
        }
        return groups
    }
}

/// Live sessions do not carry a parent ID. It may arrive after its parent on a later page.
struct HistoryConnections {
    private(set) var parent: RemoteEntry?
    private(set) var branches: [RemoteEntry] = []
    private(set) var subtasks: [RemoteEntry] = []

    var isEmpty: Bool { parent == nil && branches.isEmpty && subtasks.isEmpty }

    init(current: HistoryKey, source: HistoryKey?, entries: [RemoteEntry]) {
        guard !current.conversation.isEmpty else { return }
        let parentKey = entries.first(where: { $0.historyKey == current })?.sourceKey ?? source
        var seen: Set<HistoryKey> = [current]
        for entry in entries where entry.tool == current.tool && !entry.conversation.isEmpty {
            guard seen.insert(entry.historyKey).inserted else { continue }
            if entry.historyKey == parentKey { parent = entry }
            else if entry.sourceKey == current {
                if entry.relation == 1 { subtasks.append(entry) }
                else { branches.append(entry) }
            }
        }
    }
}
