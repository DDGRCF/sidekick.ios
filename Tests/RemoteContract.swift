import Foundation

@MainActor private final class TestChannel: ChatChannel {
    var event: ((Fields) -> Void)?
    var calls: [String] = []
    var failInput = true
    var sentText = ""
    var settings: Fields = ["session_id": "s", "model": "test", "context_usage": ["percent": 15]]
    var change: ((Fields) -> Fields)?

    func call(_ kind: String, _ body: Fields, _ response: String) async throws -> Fields {
        calls.append(kind)
        switch kind {
        case "subscribe":
            precondition(body["streams"] as? [Int] == [1, 3])
            event?(["session_id": "s", "event_seq": "1", "draft": ["active": true, "text": "生成中"]])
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
    @MainActor static func main() async {
        let channel = TestChannel()
        let row: Fields = ["id": "s", "conversation": ["id": "a"], "tool": "test", "backend": 3]
        let chat = RemoteChat(entry: RemoteEntry(row), link: channel)
        await chat.load(channel)
        precondition(chat.canWrite && chat.running && chat.timeline.messages.count == 1)
        let old = channel.event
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
        next.event?(["session_id": "s", "event_seq": "2", "runtime_request": ["request_id": "expired"]])
        next.event?(["session_id": "s", "event_seq": "3", "runtime_request": ["request_id": "expired", "resolved": true]])
        chat.reply(to: "expired", response: ["approval": ["decision": "deny"]])
        while chat.busy { await Task.yield() }
        precondition(!next.calls.contains("respond_runtime_request"))
        chat.draft = "未发送，保留"
        next.event?(["session_id": "s", "event_seq": "4", "runtime_request": ["request_id": "question", "kind": 2]])
        chat.panel = .request
        next.event?(["session_id": "s", "event_seq": "5", "runtime_request": ["request_id": "fresh", "kind": 1]])
        precondition(chat.panel == .request && chat.requests.count == 2)
        next.event?(["session_id": "s", "event_seq": "6", "runtime_request": ["request_id": "question", "kind": 2, "resolved": true]])
        precondition(chat.panel == nil && chat.requests.count == 1)
        for _ in 0..<2 { chat.reply(to: "fresh", response: ["approval": ["decision": "deny", "feedback": "暂缓"]]) }
        while chat.busy { await Task.yield() }
        precondition(next.calls.filter { $0 == "respond_runtime_request" }.count == 1 && chat.requests.isEmpty)
        precondition(chat.draft == "未发送，保留" && chat.panel == nil)
        next.change = { [weak next] body in
            precondition(body.string("model") == "fast")
            let pushed: Fields = ["session_id": "s", "model": "fast", "context_usage": ["percent": 41]]
            next?.event?(["session_id": "s", "event_seq": "7", "config_updated": pushed])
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
        chat.leave()
        let readOnly = RemoteChat(entry: RemoteEntry(row, history: true), link: next)
        await readOnly.load(next)
        precondition(!readOnly.canWrite)
        print("Remote chat contract passed")
    }
}
