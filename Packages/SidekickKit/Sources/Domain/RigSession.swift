import Foundation
import Observation

/// 对话重置后同一进程可能指向另一段历史。移交回执和打开会话都需核对身份。
struct RigSession {
    let turn, session, conversation: String

    init?(_ call: Fields) {
        turn = call.string("turn_id")
        session = call.string("session_id")
        conversation = call.string("conversation_id")
        guard !turn.isEmpty, !session.isEmpty, !conversation.isEmpty else { return nil }
    }

    func transferred(in snapshot: Fields) -> Bool {
        snapshot.rows("calls").contains {
            $0.string("turn_id") == turn && $0.string("session_id") == session
                && $0.string("conversation_id") == conversation && $0.string("status") == "independent"
        }
    }

    func entry(in snapshot: Fields) -> RemoteEntry? {
        snapshot.rows("sessions").lazy.map { RemoteEntry($0) }.first {
            $0.sessionID == session && $0.conversation == conversation
        }
    }
}

struct RigMention {
    let prefix: String
    let choices: [String]

    init?(_ draft: String, tools: [String], alias: (String) -> String = { $0 }) {
        guard let at = draft.lastIndex(where: { $0 == "@" || $0 == "＠" }) else { return nil }
        let before = draft[..<at]
        if let c = before.last, c.isASCII, c.isLetter || c.isNumber || "._+-".contains(c) { return nil }
        let query = String(draft[draft.index(after: at)...])
        guard !query.contains(where: \.isWhitespace) else { return nil }
        prefix = String(before)
        choices = tools.filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) || alias($0).localizedCaseInsensitiveContains(query) }
        guard !choices.isEmpty else { return nil }
    }
}

struct RigIdentity: Identifiable, Codable, Equatable {
    let tool: String
    static let riveBunny = 10
    var portrait: Int
    var name: String
    var bio = ""

    var id: String { tool }
    var label: String { name.lowercased() == tool.lowercased() ? name : name + " · " + tool }

    init(_ tool: String) {
        self.tool = tool
        name = tool.prefix(1).uppercased() + tool.dropFirst()
        switch tool.lowercased() {
        case "rig": portrait = Self.riveBunny
        case "pi": portrait = 1
        case "codex": portrait = 2
        case "claude": portrait = 3
        case "omp": portrait = 4
        case "opencode": portrait = 5
        case "devin": portrait = 6
        case "grok": portrait = 7
        case "agy", "antigravity": portrait = 8
        default: portrait = 1 + tool.utf8.reduce(0) { ($0 + Int($1)) % 8 }
        }
    }

}

@Observable @MainActor final class RigPeople {
    private let defaults: UserDefaults
    private let key: String
    private var values: [String: RigIdentity]

    init(station: String, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        key = "rig.profiles." + station
        let data = defaults.data(forKey: "rig.profiles." + station) ?? Data()
        values = (try? JSONDecoder().decode([String: RigIdentity].self, from: data)) ?? [:]
    }

    subscript(tool: String) -> RigIdentity {
        guard let value = values[tool], value.tool == tool, (0...RigIdentity.riveBunny).contains(value.portrait) else {
            return RigIdentity(tool)
        }
        return value
    }

    func save(_ profile: RigIdentity) {
        var next = profile
        next.name = next.name.trimmingCharacters(in: .whitespacesAndNewlines)
        next.bio = next.bio.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !next.name.isEmpty, (0...RigIdentity.riveBunny).contains(next.portrait) else { return }
        values[profile.tool] = next
        defaults.set(try? JSONEncoder().encode(values), forKey: key)
    }
}

/// 历史最多保留 32 行。用轮次和同角色序号保持列表身份，避免头部裁剪后复用上一轮的卡片。
struct RigTranscriptRow: Identifiable {
    let id: String
    let line: Fields
    let calls: [Fields]

    static func rows(in snapshot: Fields) -> [Self] {
        var calls = Dictionary(grouping: snapshot.rows("calls")) { $0.string("turn_id") }
        var counts = [String: Int]()
        return snapshot.rows("lines").map { line in
            let turn = line.string("turn_id")
            let role = line.string("role")
            let key = "\(turn):\(role)"
            let index = counts[key, default: 0]
            counts[key] = index + 1
            let attached = role == "assistant" ? calls.removeValue(forKey: turn) : nil
            return Self(id: "\(key):\(index)", line: line, calls: attached ?? [])
        }
    }
}
