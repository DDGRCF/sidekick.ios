import Foundation

@MainActor private final class Peer: DesktopTransport {
    var failed = false
    var rendered = true
    var permissions = 3
    var answer: String?
    var received: [String] = []
    var inputs: [String] = []
    var closed = 0
    var local = ["candidate:local", "invalid"]
    func negotiate(_ offer: String) {
        precondition(offer == "v=0 offer")
        answer = "v=0 answer"
    }
    func accept(_ candidate: String) { received.append(candidate) }
    func drain() -> [String] { defer { local = [] }; return local }
    func transmit(_ message: String) -> Bool { inputs.append(message); return true }
    func shutdown() { closed += 1 }
}

@MainActor private final class StationLink: ChatChannel {
    var listeners: [String: (Fields) -> Void] = [:]
    var token = ""
    var actions: [String] = []
    var busy = false
    var selected = 0
    func call(_ kind: String, _ body: Fields, _ response: String) async throws -> Fields {
        precondition(kind == "desktop_preview" && response == "desktop_preview_resp")
        if token.isEmpty { token = body.string("token") }
        precondition(!token.isEmpty && token == body.string("token"))
        let action = body.string("action")
        actions.append(action)
        switch action {
        case "start", "interact": return ["state": busy ? "busy" : "waiting"]
        case "wait": return ["state": "offer", "offer": "v=0 offer", "ice": ["candidate:remote"]]
        case "answer":
            precondition(body.string("answer") == "v=0 answer" && body["ice"] as? [String] == ["candidate:local"])
            return ["state": "live", "source_count": 2]
        case "poll":
            selected = body.number("source_index")
            return ["state": "live", "source_count": 2]
        case "stop", "forget": return ["state": "stopped"]
        default: fatalError("Unexpected action")
        }
    }
}

@main struct DesktopContract {
    @MainActor static func main() async throws {
        for interact in [false, true] {
            let link = StationLink()
            let peer = Peer()
            let session = DesktopSession(peer: peer, link: link, interact: interact)
            let task = Task { await session.run() }
            let deadline = ContinuousClock.now.advanced(by: .seconds(3))
            while !session.live && ContinuousClock.now < deadline { await Task.yield() }
            precondition(session.live && peer.received == ["candidate:remote"])
            precondition(link.actions.first == (interact ? "interact" : "start"))
            precondition(session.send("l") == interact)
            precondition(session.send("t 你好") == interact)
            peer.permissions = 2
            precondition(!session.send("t blocked") && !session.send("p secret"))
            precondition(peer.inputs == (interact ? ["l", "t 你好"] : []))
            peer.permissions = 7
            precondition(session.send("p hello") == interact)
            precondition(!session.send("p " + String(repeating: "a", count: 4097)))
            session.select(2)
            while link.selected != 2 && ContinuousClock.now < deadline { await Task.yield() }
            precondition(link.selected == 2)
            session.stop()
            task.cancel()
            await task.value
            while link.actions.last != "stop" && ContinuousClock.now < deadline { await Task.yield() }
            precondition(peer.closed == 1 && !session.send("l") && link.actions.last == "stop")
        }
        let link = StationLink()
        link.busy = true
        let busy = DesktopSession(peer: Peer(), link: link, interact: false)
        await busy.run()
        precondition(busy.error != nil && !busy.live)
        precondition(SessionSignal.resolve(connected: true, requests: [1, 2], running: true, failed: false) == .approval)
        precondition(SessionSignal.resolve(connected: true, requests: [2], running: true, failed: false) == .question)
        precondition(SessionSignal.resolve(connected: false, requests: [1], running: true, failed: false) == .disconnected)
        precondition(SessionSignal.resolve(connected: true, requests: [], running: true, failed: true) == .failed)
        print("Desktop signaling, input grants, shutdown and session priority passed")
    }
}
