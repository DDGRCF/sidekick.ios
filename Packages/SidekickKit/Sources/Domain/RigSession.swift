import Foundation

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

    init?(_ draft: String, tools: [String]) {
        guard let at = draft.lastIndex(where: { $0 == "@" || $0 == "＠" }) else { return nil }
        let before = draft[..<at]
        if let c = before.last, c.isASCII, c.isLetter || c.isNumber || "._+-".contains(c) { return nil }
        let query = String(draft[draft.index(after: at)...])
        guard !query.contains(where: \.isWhitespace) else { return nil }
        prefix = String(before)
        choices = tools.filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) }
        guard !choices.isEmpty else { return nil }
    }
}
