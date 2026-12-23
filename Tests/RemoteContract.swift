import Foundation

@MainActor private final class TestChannel: ChatChannel {
    var listeners: [String: (Fields) -> Void] = [:]
    var writes: [Data] = []
    var grids: [Fields] = []
    var calls: [String] = []
    var failInput = true
    var sentText = ""
    var settings: Fields = ["session_id": "s", "model": "test", "context_usage": ["percent": 15]]
    var change: ((Fields) -> Fields)?

    func call(_ kind: String, _ body: Fields, _ response: String) async throws -> Fields {
        calls.append(kind)
        switch kind {
        case "pty_write":
            precondition(body.string("session_id") == "term")
            writes.append(body.bytes("data")!)
        case "pty_resize":
            precondition(body.string("session_id") == "term" && body["force"] as? Bool == false)
            grids.append(body)
        case "subscribe" where body.string("session_id") == "second":
            precondition(body["streams"] as? [Int] == [4])
        case "subscribe" where body.string("session_id") == "term":
            precondition(body["streams"] as? [Int] == [4])
            dispatch(["session_id": "term", "event_seq": "1", "pty_output": [
                "data": Data([27, 91, 51, 49, 109, 228]).base64EncodedString(),
                "cols": 80, "rows": 24, "reset": true] as Fields])
        case "subscribe":
            precondition(body["streams"] as? [Int] == [1, 3])
            dispatch(["session_id": "s", "event_seq": "1", "draft": ["active": true, "text": "生成中"]])
        case "get_messages":
            precondition(body.string("conversation_id") == "a" && body.string("before_seq") == "0")
            return ["messages": [["seq": "1", "id": "q", "role": 1,
                                  "parts": [["text": ["text": "原文"]]]]]]
        case "get_session_config": return settings
        case "set_session_config":
            precondition(body.string("session_id") == "s")
            guard let change else { fatalError("Unexpected change") }
            return change(body)
        case "input":
            precondition(body.flag("submit") && body.string("session_id") == "s")
            sentText = body.string("text")
            if failInput { throw LinkError.timeout }
        case "respond_runtime_request":
            precondition(body.object("approval").string("feedback") == "暂缓")
            precondition(body.string("request_id") == "fresh" && body.object("approval").string("decision") == "deny")
        case "unsubscribe": break
        default: fatalError("Unexpected call \(kind)")
        }
        return [:]
    }
}

@main struct RemoteContract {
    private static func checkHistory() {
        func item(_ id: String, _ parent: String = "", _ relation: Int = 0,
                  tool: String = "codex", preview: String = "", cwd: String = "") -> RemoteEntry {
            RemoteEntry(["tool": tool, "conversation": ["id": id], "title": " \n", "cwd": cwd,
                         "parent_id": parent, "relation": relation, "preview": preview], history: true)
        }
        let root = item("main")
        let live = RemoteEntry(["id": "instance", "tool": "codex", "conversation": ["id": "main"]])
        precondition(live.copyID(conversation: "main") == root.id)
        precondition(live.copyID(conversation: "other") != root.id && live.copyID(conversation: "") == live.id)
        let branch = item("branch", "main", 2)
        let nested = item("sub", "branch", 1)
        let other = item("main", tool: "claude")
        let orphan = item("detached", "main", 1, tool: "pi")
        let visible = [nested, other, root, branch, branch, orphan]
        let groups = HistoryGroup.group(visible)
        precondition(groups.map(\.main) == [root, other, orphan])
        precondition(groups[0].related == [nested, branch] && groups[1].related.isEmpty)
        let flat = HistoryGroup.group(visible, searching: true)
        precondition(flat.map(\.main) == [nested, other, root, branch, orphan] && flat.allSatisfy { $0.related.isEmpty })
        let pinned = HistoryGroup.group(visible, pinned: [branch.historyKey])
        precondition(pinned.first?.main == branch && pinned.first?.related == [nested])
        let loop = HistoryGroup.group([item("a", "b", 2), item("b", "a", 1), item("c", "c", 1)])
        precondition(loop.count == 2 && loop[0].main.conversation == "a" && loop[0].related.count == 1)
        let early = HistoryConnections(current: branch.historyKey, source: nil, entries: [root, nested])
        precondition(early.parent == nil && early.subtasks == [nested])
        let complete = HistoryConnections(current: branch.historyKey, source: nil, entries: visible)
        precondition(complete.parent == root && complete.subtasks == [nested] && complete.branches.isEmpty)
        precondition(HistoryConnections(current: root.historyKey, source: nil, entries: visible).branches == [branch])

        precondition(root.label == "main" && root.historyDetail(title: "main").text == "暂无消息预览")
        let original = "查看  [说明](https://example.invalid/abc(v2))\n /tmp/input.txt  和 ![布局](file:///tmp/a"
        let cleaned = item("sample", preview: original, cwd: #"C:\Projects\Sidekick\"#)
        precondition(cleaned.preview == original && cleaned.displayPreview == "查看 说明 和 布局")
        let fallback = cleaned.historyDetail(title: " 查看 说明  和 布局 ")
        precondition(fallback.folder && fallback.text == "Sidekick")
        precondition(item("r", cwd: "/").folder == "根目录")
        precondition(item("u", preview: #"https://example.invalid file:///a content://b ~/c C:\d"#).displayPreview.isEmpty)
        precondition(item("p", preview: "看 [说明](https://example.invalid/a(b(c))) /tmp/log，继续").displayPreview == "看 说明，继续")
        let sourced = item("f", "main", 2, preview: "已保存", cwd: "/home/demo/")
        precondition(sourced.historyDetail(title: "修正分屏", source: "本机标题").text == "派生自 本机标题 · 已保存")
        precondition(sourced.historyDetail(title: "已保存", source: "本机标题").text == "派生自 本机标题")

        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let date = RemoteEntry(["updated_unix_ms": "3660000"], history: true)
        precondition(date.historyTime(now: Date(timeIntervalSince1970: 7200), calendar: utc) == "01:01")
        precondition(date.historyTime(now: Date(timeIntervalSince1970: 86400), calendar: utc) == "昨天")
        precondition(date.historyTime(now: Date(timeIntervalSince1970: 172800), calendar: utc) == "01-01")
        precondition(root.historyTime().isEmpty)
    }

    @MainActor private static func checkTerminalTabs() async {
        let channel = TestChannel()
        let tabs = TerminalTabs()
        let first = RemoteEntry(["id": "term", "tool": "shell", "backend": 1])
        let second = RemoteEntry(["id": "second", "tool": "shell", "backend": 1])
        let original = tabs.open(first, link: channel)
        await original.load(channel)
        var output = Data()
        original.pty?.bind { data, _ in output.append(data) }
        let other = tabs.open(second, link: channel)
        await other.load(channel)
        channel.dispatch(["session_id": "term", "event_seq": "2", "pty_output": ["data": "uK0="]])
        precondition(original.pty?.unread == true && other.pty?.unread == false)
        let restored = tabs.open(first, link: channel)
        precondition(restored.pty?.unread == false)
        await restored.load(channel)
        precondition(original === restored && output == Data("\u{1B}[31m中".utf8))
        precondition(channel.calls == ["subscribe", "subscribe"] && tabs.opened.count == 2)
        tabs.close(except: restored)
        precondition(channel.listeners.count == 1 && restored.canWrite && !other.canWrite)
        tabs.close()
        precondition(channel.listeners.isEmpty && tabs.opened.isEmpty && !original.canWrite)
    }

    @MainActor private static func checkPTY() async {
        let channel = TestChannel()
        let entry = RemoteEntry(["id": "term", "tool": "shell", "backend": 1])
        precondition(RemoteChat(entry: entry, link: channel).pty == nil)
        let chat = RemoteChat(entry: RemoteEntry(["id": "s", "backend": 3]), link: channel, nativePTY: true)
        let term = RemoteChat(entry: entry, link: channel, nativePTY: true)
        await chat.load(channel)
        await term.load(channel)
        guard let pipe = term.pty else { fatalError("Missing PTY") }
        precondition(chat.pty == nil && chat.canWrite && term.canWrite)
        var screen = Data()
        pipe.bind { data, reset in
            if reset { screen = Data() }
            screen.append(data)
        }
        let packet: Fields = ["session_id": "term", "event_seq": "2",
                              "pty_output": ["data": Data([184, 173]).base64EncodedString()]]
        channel.dispatch(packet)
        channel.dispatch(packet)
        precondition(screen == Data("\u{1B}[31m中".utf8) && pipe.remote == .init(cols: 80, rows: 24))
        pipe.measure(cols: 82, rows: 28)
        pipe.measure(cols: 110, rows: 32)
        let bytes = Data(repeating: 65, count: 70000)
        pipe.write(bytes)
        pipe.write(Data([3]))
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while (channel.grids.isEmpty || channel.writes.count < 2) && ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(5))
        }
        precondition(channel.grids.count == 1 && channel.grids[0].number("cols") == 110 &&
                     channel.grids[0].number("rows") == 32)
        precondition(channel.writes.map(\.count) == [65536, 4465] && channel.writes.reduce(Data(), +) == bytes + Data([3]))
        let old = channel.listeners["term"]
        pipe.write(Data([13]))
        term.disconnect()
        channel.dispatch(["session_id": "s", "event_seq": "2", "runtime_request": ["request_id": "still-active"]])
        precondition(chat.requests.count == 1 && channel.listeners["term"] == nil)
        channel.dispatch(["session_id": "s", "event_seq": "5", "draft": ["active": true]])
        channel.dispatch(["session_id": "s", "event_seq": "6", "runtime_request": ["request_id": "after-gap"]])
        precondition(chat.requests.first?.string("request_id") == "after-gap")
        let next = TestChannel()
        await term.load(next)
        old?(packet)
        await Task.yield()
        precondition(screen.count == 6 && channel.writes.count == 2 && next.writes.isEmpty)
        term.leave()
        chat.leave()
    }

    @MainActor static func main() async {
        await checkTerminalTabs()
        await checkPTY()
        checkHistory()
        let channel = TestChannel()
        let row: Fields = ["id": "s", "conversation": ["id": "a"], "tool": "test", "backend": 3]
        let chat = RemoteChat(entry: RemoteEntry(row), link: channel)
        await chat.load(channel)
        precondition(chat.canWrite && chat.running && chat.timeline.messages.count == 1)
        let old = channel.listeners["s"]
        old?(["session_id": "another", "event_seq": "2", "closed": Fields()])
        precondition(chat.canWrite)
        var saved: String?
        chat.saveText = { saved = $0 }
        chat.quote = chat.timeline.messages.first
        chat.draft = "继续"
        chat.send()
        chat.send()
        while chat.busy { await Task.yield() }
        precondition(channel.calls.filter { $0 == "input" }.count == 1 && channel.sentText == "> 原文\n\n继续")
        precondition(chat.draft == "继续" && chat.error != nil)
        chat.flushDraft()
        precondition(saved == "继续")
        chat.disconnect()
        let next = TestChannel()
        next.failInput = false
        await chat.load(next)
        old?(["session_id": "s", "event_seq": "8", "closed": Fields()])
        precondition(chat.canWrite && !next.calls.contains("input"))
        chat.send()
        while chat.busy { await Task.yield() }
        precondition(chat.draft.isEmpty && chat.quote == nil && saved == "")
        chat.progress = FileTransfer(name: "attachment", uploading: true)
        chat.cancelTransfer()
        do {
            try chat.checkTransfer()
            fatalError("Canceled transfer allowed")
        } catch is CancellationError {} catch { fatalError("Unexpected transfer failure") }
        chat.progress = FileTransfer(name: "completed", uploading: true, committing: true)
        chat.cancelTransfer()
        precondition(chat.progress?.cancelled == false)
        chat.recordTransfer("path", hash: Data())
        precondition(chat.transfers.first?.reference == "path")
        chat.progress = nil
        next.dispatch(["session_id": "s", "event_seq": "2", "runtime_request": ["request_id": "expired"]])
        next.dispatch(["session_id": "s", "event_seq": "3", "runtime_request": ["request_id": "expired", "resolved": true]])
        chat.reply(to: "expired", response: ["approval": ["decision": "deny"]], confirmation: "拒绝")
        while chat.busy { await Task.yield() }
        precondition(!next.calls.contains("respond_runtime_request") && chat.receipt == nil)
        chat.draft = "未发送，保留"
        next.dispatch(["session_id": "s", "event_seq": "4", "runtime_request": ["request_id": "question", "kind": 2]])
        chat.panel = .request
        next.dispatch(["session_id": "s", "event_seq": "5", "runtime_request": ["request_id": "fresh", "kind": 1]])
        precondition(chat.panel == .request && chat.requests.count == 2)
        next.dispatch(["session_id": "s", "event_seq": "6", "runtime_request": ["request_id": "question", "kind": 2, "resolved": true]])
        precondition(chat.panel == nil && chat.requests.count == 1)
        for _ in 0..<2 { chat.reply(to: "fresh", response: ["approval": ["decision": "deny", "feedback": "暂缓"]], confirmation: "拒绝") }
        while chat.busy { await Task.yield() }
        precondition(next.calls.filter { $0 == "respond_runtime_request" }.count == 1 && chat.requests.isEmpty)
        precondition(chat.draft == "未发送，保留" && chat.panel == nil && chat.receipt?.label == "拒绝")
        next.change = { [weak next] body in
            precondition(body.string("model") == "fast")
            let pushed: Fields = ["session_id": "s", "model": "fast", "context_usage": ["percent": 41]]
            next?.dispatch(["session_id": "s", "event_seq": "7", "config_updated": pushed])
            return ["session_id": "s", "model": "fast", "context_usage": ["percent": 15]]
        }
        do { try await chat.changeConfiguration("model", to: "fast") }
        catch { fatalError("Confirmed model was rejected") }
        precondition(chat.config.string("model") == "fast" && chat.config.object("context_usage").number("percent") == 41)
        next.settings = ["session_id": "s", "model": "fast", "thinking_level": "medium"]
        next.change = { _ in ["session_id": "other", "thinking_level": "high"] }
        do {
            try await chat.changeConfiguration("thinking_level", to: "high")
            fatalError("Accepted another session's selection")
        } catch LinkError.rejected {} catch { fatalError("Expected unconfirmed level") }
        precondition(chat.config.string("thinking_level") == "medium")
        next.change = { _ in ["session_id": "s", "model": "fast", "thinking_level": "high"] }
        do { try await chat.changeConfiguration("thinking_level", to: "high") }
        catch { fatalError("Confirmed reasoning was rejected") }
        precondition(chat.config.string("thinking_level") == "high")
        precondition(next.calls.filter { $0 == "set_session_config" }.count == 3)
        next.change = { _ in ["session_id": "s", "model": "other", "thinking_level": "low"] }
        do {
            try await chat.changeConfiguration("thinking_level", to: "low")
            fatalError("Accepted a different model's reasoning level")
        } catch LinkError.rejected {} catch { fatalError("Expected unconfirmed model") }
        precondition(chat.options.modelID == "fast" && chat.config.string("thinking_level") == "medium")
        next.change = { _ in
            ["session_id": "s", "available_models": [["id": "new", "name": "新模型", "current": true] as Fields]]
        }
        do { try await chat.changeConfiguration("model", to: "new") }
        catch { fatalError("Rejected the only current model") }
        precondition(chat.options.modelID == "new" && chat.options.modelTitle == "新模型")
        var assigned: String?
        var updatedEntry: RemoteEntry?
        chat.sessionUpdated = { updatedEntry = $0 }
        chat.conversationChanged = { assigned = $0 }
        next.dispatch(["session_id": "other", "event_seq": "8", "updated": ["conversation": ["id": "wrong"]]])
        precondition(assigned == nil)
        next.dispatch(["session_id": "s", "event_seq": "8", "updated": ["id": "s", "tool": "test", "title": "原生标题", "last_reply_preview": "已修复", "conversation": ["id": "replacement"]]])
        precondition(assigned == "replacement" && chat.conversation == "replacement")
        precondition(updatedEntry?.label == "原生标题" && updatedEntry?.displayPreview == "已修复")
        chat.leave()
        let readOnly = RemoteChat(entry: RemoteEntry(row, history: true), link: next)
        await readOnly.load(next)
        precondition(!readOnly.canWrite)
        print("Remote chat contract passed")
    }
}
