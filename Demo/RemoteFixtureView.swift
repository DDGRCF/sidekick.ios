#if DEBUG
import SwiftUI
import CryptoKit

// UI tests enter here explicitly, without opening the Keychain, camera or a socket.
struct RemoteFixtureView: View {
    @State private var workspace: RemoteWorkspace

    init() {
        let station = Station(id: "fixture", kind: "bridge", name: NSLocalizedString("测试工作站", comment: ""), online: true, revoked_at: nil)
        let space = RemoteWorkspace(account: AccountModel(), station: station)
        space.useFixture(FixtureChannel())
        _workspace = State(initialValue: space)
    }

    var body: some View { RemoteWorkspaceView(space: workspace) }
}

@MainActor private final class FixtureChannel: ChatChannel {
    var listeners: [String: (Fields) -> Void] = [:]
    private lazy var illustration: Data = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        return UIGraphicsImageRenderer(size: CGSize(width: 460, height: 158), format: format).pngData { renderer in
            let ctx = renderer.cgContext
            func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: UIColor, _ radius: CGFloat = 4) {
                ctx.setFillColor(color.cgColor)
                ctx.addPath(UIBezierPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: radius).cgPath)
                ctx.fillPath()
            }
            let ink = UIColor(red: 0.18, green: 0.22, blue: 0.45, alpha: 1)
            let mist = UIColor(red: 0.89, green: 0.91, blue: 0.96, alpha: 1)
            box(0, 0, 460, 158, mist, 0)
            box(24, 17, 228, 124, .white, 10)
            box(29, 22, 74, 114, ink, 7)
            for y in [35, 55, 75, 95] {
                box(37, CGFloat(y), 57, 13, UIColor.white.withAlphaComponent(y == 55 ? 0.42 : 0.12))
                box(42, CGFloat(y + 5), 34, 3, .white)
            }
            for x in [114, 303] {
                let start = CGFloat(x)
                if x == 303 { box(292, 17, 144, 124, .white, 10) }
                box(start + 47, 35, 77, 16, mist)
                box(start, 65, 94, 4, ink)
                box(start, 76, 115, 4, ink)
                box(start, 87, 65, 4, ink)
                box(start, 112, 122, 15, mist, 7)
            }
            let arrow = UIImage(systemName: "arrow.right")?.withTintColor(ink, renderingMode: .alwaysOriginal)
            arrow?.draw(in: CGRect(x: 262, y: 70, width: 20, height: 17))
        }
    }()
    private var model = "standard"
    private var level = "medium"
    private var config: Fields {
        ["session_id": "fixture", "model": model, "thinking_level": level, "context_usage": ["percent": 18],
         "available_models": [["id": "standard", "name": NSLocalizedString("标准模型", comment: ""), "provider": "Codex"],
                              ["id": "fast", "name": NSLocalizedString("快速模型", comment: ""), "provider": "Codex"]],
         "available_thinking_levels": ["low", "medium", "high"],
         "quota": ["plan": NSLocalizedString("测试套餐", comment: ""), "windows": [["label": "5h", "used_percent": 38] as Fields,
                                                 ["label": "7d", "used_percent": 17] as Fields]] as Fields]
    }

    func call(_ kind: String, _ body: Fields, _ response: String) async throws -> Fields {
        switch kind {
        case "list_sessions":
            let session: Fields = ["id": "fixture", "tool": "Codex", "cwd": "/workspace/Docklet",
                "title": NSLocalizedString("侧栏在窄屏下的行为", comment: ""), "backend": 3, "activity": 3,
                "last_reply_preview": NSLocalizedString("保留选中的会话，窗口变窄时优先显示正文。", comment: ""),
                "conversation": ["id": "thread"]]
            if ProcessInfo.processInfo.arguments.contains("-test-terminal") {
                let term: Fields = ["id": "term", "tool": "shell", "backend": 1, "cwd": "/workspace/Docklet"]
                return ["sessions": [term, session]]
            }
            return ["sessions": [session]]
        case "list_history":
            let now = Int(Date().timeIntervalSince1970 * 1000)
            let history: [Fields] = [
                ["tool": "Codex", "conversation": ["id": "sub"], "cwd": "/workspace/Docklet",
                 "parent_id": "branch", "relation": 1, "title": NSLocalizedString("检查焦点顺序", comment: ""),
                 "preview": NSLocalizedString("已记录键盘导航路径。", comment: ""), "updated_unix_ms": String(now)],
                ["tool": "Codex", "conversation": ["id": "branch"], "cwd": "/workspace/Docklet",
                 "parent_id": "thread", "relation": 2, "title": NSLocalizedString("窄屏返回手势", comment: ""),
                 "preview": NSLocalizedString("查看 [分屏说明](https://example.invalid/layout)", comment: ""), "updated_unix_ms": String(now - 60_000)],
                ["tool": "Codex", "conversation": ["id": "thread"], "cwd": "/workspace/Docklet",
                 "session_id": "fixture", "title": NSLocalizedString("侧栏在窄屏下的行为", comment: ""), "preview": NSLocalizedString("侧栏在窄屏下的行为", comment: ""),
                 "updated_unix_ms": String(now - 120_000)]
            ]
            return ["entries": history]
        case "start_session" where body.string("tool") == "shell":
            guard body.object("pty").number("cols") == 80 else { throw LinkError.invalid }
            return ["session": ["id": "newterm", "tool": "shell", "backend": 1, "cwd": body.string("cwd")] as Fields]
        case "subscribe" where body.string("session_id") != "fixture":
            guard body["streams"] as? [Int] == [4] else { throw LinkError.invalid }
            let data = Data("\u{1b}[32mDocklet\u{1b}[0m  \(NSLocalizedString("终端已连接", comment: ""))\r\n$ ".utf8)
            dispatch(["session_id": body.string("session_id"), "event_seq": "1",
                      "pty_output": ["data": data.base64EncodedString(), "cols": 80, "rows": 24, "reset": true] as Fields])
            return [:]
        case "pty_resize", "pty_write": return [:]
        case "subscribe":
            let request: Fields = ["kind": 1, "request_id": "req", "title": NSLocalizedString("运行测试需要确认", comment: ""),
                "detail": NSLocalizedString("在 Docklet 工作区执行本地测试。", comment: ""), "approval_options": [
                    ["id": "once", "label": NSLocalizedString("仅允许这次", comment: ""), "preview": "scripts/test-chat"],
                    ["id": "deny", "label": NSLocalizedString("拒绝", comment: "")]]]
            dispatch(["session_id": "fixture", "event_seq": "1", "runtime_request": request])
            return [:]
        case "get_media":
            guard body.string("media_id") == "layout" else { throw LinkError.invalid }
            let offset = body.number("offset")
            let end = min(offset + body.number("limit"), illustration.count)
            return ["media_id": "layout", "total_size": String(illustration.count), "next_offset": String(end),
                    "data": illustration[offset..<end].base64EncodedString(), "mime_type": "image/png",
                    "eof": end == illustration.count, "sha256_plain": Data(SHA256.hash(data: illustration)).base64EncodedString()]
        case "get_messages":
            if body.string("conversation_id") != "thread" {
                let request = body.string("conversation_id") == "sub" ? NSLocalizedString("检查焦点顺序", comment: "") : NSLocalizedString("检查窄屏返回手势", comment: "")
                let rows: [Fields] = [
                    ["seq": "1", "role": 1, "id": "request", "parts": [["text": ["text": request]]]],
                    ["seq": "2", "role": 2, "id": "answer", "parts": [["text": ["text": NSLocalizedString("已记录键盘导航路径。", comment: "")]]]]
                ]
                return ["messages": rows]
            }
            let picture: Fields = ["media_id": "layout", "filename": NSLocalizedString("窗口布局.png", comment: ""), "kind": 1,
                                   "size_bytes": String(illustration.count), "mime_type": "image/png"]
            let rows: [Fields] = [
                ["seq": "1", "role": 1, "id": "q", "parts": [
                    ["text": ["text": NSLocalizedString("iPad 分屏后，怎么让正在读的对话留在前台？", comment: "")]]]],
                ["seq": "2", "role": 2, "id": "a", "parts": [
                    ["text": ["text": NSLocalizedString("保留选中的会话，窗口变窄时优先显示正文。返回列表后，再把焦点交还给侧栏。", comment: "")]],
                    ["text": ["text": "~~~swift\nif selection != nil {\n    column = .detail\n}\n~~~"]],
                    ["media": picture],
                    ["text": ["text": NSLocalizedString("**还需验证**\n\n- [x] 窄屏优先显示正文\n- [ ] 切换会话后恢复草稿", comment: "")]]]]
            ]
            return ["messages": rows]
        case "get_workspace_context":
            return ["git_branch": "feature/layout",
                    "changed_files": [["status": "M", "path": "Conversation.swift", "added": 2, "removed": 1]],
                    "git_diff": "@@ -1 +1,2 @@\n-column = .sidebar\n+if selection != nil { column = .detail }\n+restoreDraft()"]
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
