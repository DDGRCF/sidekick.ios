import Foundation
import Observation

@MainActor protocol DesktopTransport: AnyObject {
    var failed: Bool { get }
    var rendered: Bool { get }
    var answer: String? { get }
    var permissions: Int { get }
    func negotiate(_ offer: String)
    func drain() -> [String]
    func accept(_ candidate: String)
    func transmit(_ message: String) -> Bool
    func shutdown()
}

@MainActor @Observable final class DesktopSession {
    private let peer: any DesktopTransport
    private let link: any ChatChannel
    private let token = UUID().uuidString
    private let interact: Bool
    private let chooseAgain: Bool
    private var stopped = false
    private var started = false
    private var nextSource = 0
    private(set) var count = 0
    private(set) var live = false
    private(set) var permissions = 0
    private(set) var status = NSLocalizedString("正在连接工作站…", comment: "")
    private(set) var error: String?
    var inputError: String?

    init(peer: any DesktopTransport, link: any ChatChannel, interact: Bool, chooseAgain: Bool = false) {
        self.peer = peer
        self.link = link
        self.interact = interact
        self.chooseAgain = chooseAgain
    }

    func stop(forget: Bool = false) {
        guard !stopped else { return }
        stopped = true
        peer.shutdown()
        let action = forget && live ? "forget" : "stop"
        live = false
        permissions = 0
        guard started else { return }
        Task { [link, token] in
            _ = try? await link.call("desktop_preview", ["token": token, "action": action], "desktop_preview_resp")
        }
    }

    func select(_ index: Int) {
        if live && index > 0 && index <= count { nextSource = index }
    }

    @discardableResult func send(_ command: String) -> Bool {
        guard live, interact, !peer.failed else { return false }
        let required: Int
        switch command.first {
        case "t":
            guard command.hasPrefix("t "), (3...258).contains(command.utf8.count),
                  !command.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else { return false }
            required = 1
        case "p":
            guard command.hasPrefix("p "), (3...4098).contains(command.utf8.count),
                  !command.contains("\0") else { return false }
            required = 5
        case "k": required = 1
        case "m", "s", "l", "r", "d", "u": required = 2
        default: return false
        }
        guard peer.permissions & required == required, peer.transmit(command) else {
            inputError = NSLocalizedString("输入未送达，请检查电脑授权和连接。", comment: "")
            return false
        }
        inputError = nil
        return true
    }

    private func check() throws {
        guard !stopped, !Task.isCancelled else { throw CancellationError() }
        if peer.failed { throw LinkError.rejected(NSLocalizedString("视频连接中断，请重新连接。", comment: "")) }
    }

    func run() async {
        guard !started, !stopped else { return }
        started = true
        defer { stop() }
        var action = interact ? "interact" : "start"
        var answer: String?
        var sent = 0
        var received = 0
        var deadline = ContinuousClock.now.advanced(by: .seconds(90))
        do {
            while true {
                try check()
                var body: Fields = ["action": action, "token": token]
                if chooseAgain && (action == "start" || action == "interact") { body["choose_again"] = true }
                if action == "answer" { body["answer"] = answer }
                if action == "poll" && nextSource != 0 {
                    body["source_index"] = nextSource
                    nextSource = 0
                }
                if action == "answer" || action == "poll" {
                    let ice = peer.drain().filter(Self.validICE).prefix(32 - sent)
                    if !ice.isEmpty { body["ice"] = Array(ice); sent += ice.count }
                }
                let reply = try await link.call("desktop_preview", body, "desktop_preview_resp")
                try check()
                let state = reply.string("state")
                switch state {
                case "busy": throw LinkError.rejected(NSLocalizedString("工作站正在共享屏幕，请稍后重试。", comment: ""))
                case "waiting":
                    status = NSLocalizedString("请在电脑上确认共享范围", comment: "")
                    action = "wait"
                case "offer":
                    let offer = reply.string("offer")
                    guard answer == nil, offer.hasPrefix("v=0"), offer.utf8.count <= 32768 else { throw LinkError.invalid }
                    status = NSLocalizedString("正在建立视频直连…", comment: "")
                    deadline = .now.advanced(by: .seconds(25))
                    peer.negotiate(offer)
                    while peer.answer == nil {
                        try check()
                        guard ContinuousClock.now < deadline else { throw LinkError.timeout }
                        try await Task.sleep(for: .milliseconds(40))
                    }
                    guard let result = peer.answer, result.hasPrefix("v=0"), result.utf8.count <= 32768 else { throw LinkError.invalid }
                    answer = result
                    action = "answer"
                case "connecting", "live":
                    guard answer != nil else { throw LinkError.invalid }
                    action = "poll"
                    if state == "live" { count = min(4, max(1, reply.number("source_count"))) }
                default: throw LinkError.rejected(NSLocalizedString("屏幕共享已结束。", comment: ""))
                }
                for candidate in reply["ice"] as? [String] ?? [] {
                    guard answer != nil, received < 32, Self.validICE(candidate) else { throw LinkError.invalid }
                    peer.accept(candidate)
                    received += 1
                }
                if action == "poll" {
                    for _ in 0..<(live ? 32 : 2) {
                        try check()
                        live = state == "live" && peer.rendered
                        permissions = live && interact ? peer.permissions : 0
                        if nextSource != 0 { break }
                        try await Task.sleep(for: .milliseconds(110))
                    }
                }
                if !live && ContinuousClock.now >= deadline { throw LinkError.timeout }
            }
        } catch is CancellationError {} catch {
            if !stopped { self.error = error.localizedDescription }
        }
    }

    private nonisolated static func validICE(_ value: String) -> Bool {
        value.hasPrefix("candidate:") && value.utf8.count <= 1024 && value.utf8.allSatisfy { (32...126).contains($0) }
    }
}
