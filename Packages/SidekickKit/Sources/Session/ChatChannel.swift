import Foundation

enum LinkError: LocalizedError {
    case offline, handshake, invalid, timeout, rejected(String), limit
    var errorDescription: String? {
        switch self {
        case .offline: NSLocalizedString("工作站已断开，请重新连接。", comment: "")
        case .handshake: NSLocalizedString("无法验证工作站，请检查配对码、公钥与工作站版本。", comment: "")
        case .invalid: NSLocalizedString("工作站响应无效，请刷新。", comment: "")
        case .timeout: NSLocalizedString("请求超时，操作可能已执行，请先核对记录。", comment: "")
        case .rejected(let text): text.isEmpty ? NSLocalizedString("工作站拒绝了请求。", comment: "") : text
        case .limit: NSLocalizedString("超出传输限制。", comment: "")
        }
    }
}

@MainActor protocol ChatChannel: AnyObject {
    var listeners: [String: (Fields) -> Void] { get set }
    func call(_ kind: String, _ body: Fields, _ response: String) async throws -> Fields
}

extension ChatChannel {
    func listen(_ session: String, handler: ((Fields) -> Void)?) { listeners[session] = handler }

    func dispatch(_ update: Fields) { listeners[update.string("session_id")]?(update) }

    func call(_ kind: String, _ body: Fields) async throws -> Fields {
        try await call(kind, body, "ack")
    }
}
