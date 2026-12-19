#if DEBUG
import SwiftUI

// UI tests enter here explicitly, without opening the Keychain, camera or a socket.
struct RemoteFixtureView: View {
    @State private var workspace: RemoteWorkspace

    init() {
        let station = Station(id: "fixture", kind: "bridge", name: "测试工作站", online: true, revoked_at: nil)
        let space = RemoteWorkspace(account: AccountModel(), station: station)
        space.useFixture(FixtureChannel())
        _workspace = State(initialValue: space)
    }

    var body: some View { RemoteWorkspaceView(space: workspace) }
}

@MainActor private final class FixtureChannel: ChatChannel {
    var event: ((Fields) -> Void)?
    private var model = "standard"
    private var level = "medium"
    private var config: Fields {
        ["model": model, "thinking_level": level, "context_usage": ["percent": 18],
         "available_models": [["id": "standard", "name": "标准模型"], ["id": "fast", "name": "快速模型"]],
         "available_thinking_levels": ["low", "medium", "high"],
         "quota": ["plan": "测试套餐", "windows": [["label": "5h", "used_percent": 38] as Fields,
                                                 ["label": "7d", "used_percent": 17] as Fields]] as Fields]
    }

    func call(_ kind: String, _ body: Fields, _ response: String) async throws -> Fields {
        switch kind {
        case "list_sessions":
            let session: Fields = ["id": "fixture", "tool": "Codex", "cwd": "/workspace/Sidekick",
                "title": "侧栏在窄屏下的行为", "backend": 3, "activity": 3,
                "last_reply_preview": "保留选中的会话，窗口变窄时优先显示正文。",
                "conversation": ["id": "thread"]]
            return ["sessions": [session]]
        case "subscribe":
            let request: Fields = ["kind": 1, "request_id": "req", "title": "运行测试需要确认",
                "detail": "在 Sidekick 工作区执行本地测试。", "approval_options": [
                    ["id": "once", "label": "仅允许这次", "preview": "scripts/test-chat"],
                    ["id": "deny", "label": "拒绝"]]]
            event?(["session_id": "fixture", "event_seq": "1", "runtime_request": request])
            return [:]
        case "get_messages":
            let rows: [Fields] = [
                ["seq": "1", "role": 1, "id": "q", "parts": [
                    ["text": ["text": "iPad 分屏后，怎么让正在读的对话留在前台？"]]]],
                ["seq": "2", "role": 2, "id": "a", "parts": [
                    ["text": ["text": "保留选中的会话，窗口变窄时优先显示正文。返回列表后，再把焦点交还给侧栏。"]],
                    ["text": ["text": "~~~swift\nif selection != nil {\n    column = .detail\n}\n~~~"]],
                    ["text": ["text": "**还需验证**\n\n- [x] 窄屏优先显示正文\n- [ ] 切换会话后恢复草稿"]]]]
            ]
            return ["messages": rows]
        case "get_session_config": return config
        case "set_session_config":
            if let id = body["model"] as? String { model = id }
            if let next = body["thinking_level"] as? String { level = next }
            return config
        case "respond_runtime_request":
            guard body.object("approval").string("decision") == "deny" else { throw LinkError.invalid }
            return [:]
        case "unsubscribe": return [:]
        default: throw LinkError.invalid
        }
    }
}
#endif
