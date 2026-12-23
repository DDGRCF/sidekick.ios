import Foundation

enum RelayFailure: LocalizedError {
    case origin, callback, invalidData, storage, expired, invalidCode, unavailable(Int)

    var errorDescription: String? {
        switch self {
        case .origin: NSLocalizedString("请输入 HTTPS 中继地址，只包含主机和可选端口。", comment: "")
        case .callback: NSLocalizedString("登录回调与本次请求不匹配，请重新登录。", comment: "")
        case .invalidData: NSLocalizedString("中继返回了无效数据，请检查地址与服务版本。", comment: "")
        case .storage: NSLocalizedString("无法访问设备钥匙串，请解锁设备后重试。", comment: "")
        case .expired: NSLocalizedString("登录已失效，请重新登录。", comment: "")
        case .invalidCode: NSLocalizedString("验证码无效或已用过，请重试。", comment: "")
        case .unavailable(let status): String(format: NSLocalizedString("中继请求失败（HTTP %1$@），请稍后重试。", comment: ""), "\(status)")
        }
    }
}

struct RelayTokens: Codable, Sendable {
    let access_token: String
    let refresh_token: String
    let expires_at_ms: Int64
    let device_id: String?
    let user_id: String?

    var valid: Bool {
        !access_token.isEmpty && !refresh_token.isEmpty && expires_at_ms > 0
    }
}

struct DeviceSession: Codable, Sendable {
    let origin: URL
    let privateKey: Data
    var tokens: RelayTokens
    var pins: [String: Data]?
}

struct Station: Decodable, Identifiable, Sendable {
    let id: String
    let kind: String
    let name: String
    let online: Bool
    let revoked_at: Int64?
}

enum LoginReply {
    case authenticated(RelayTokens)
    case challenge(ticket: String, enrolled: Bool)
}
