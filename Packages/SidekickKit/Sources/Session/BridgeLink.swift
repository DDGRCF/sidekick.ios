import Foundation

enum LinkError: LocalizedError {
    case offline, handshake, invalid, timeout, rejected(String), limit
    var errorDescription: String? {
        switch self {
        case .offline: "工作站已断开，请重新连接。"
        case .handshake: "无法验证工作站，请检查配对码、公钥与工作站版本。"
        case .invalid: "工作站响应无效，请刷新。"
        case .timeout: "请求超时，操作可能已执行，请先核对记录。"
        case .rejected(let text): text.isEmpty ? "工作站拒绝了请求。" : text
        case .limit: "超出传输限制。"
        }
    }
}

// One instance per socket generation. Never replay a request on another channel.
@MainActor
final class BridgeLink {
    private let connection: URLSession
    private let socket: URLSessionWebSocketTask
    private let tunnel: Tunnel
    private let peer: Data
    private let phone: String
    private var sequence = 0
    private var pending: [Int: CheckedContinuation<String, Error>] = [:]
    private var deadlines: [Int: Task<Void, Never>] = [:]
    private var reader: Task<Void, Never>?
    private var heartbeat: Task<Void, Never>?
    private var writer: Task<Void, Never>?
    private var queue: [Data] = []
    private var closed = false
    var event: ((Fields) -> Void)?
    var disconnected: (() -> Void)?

    init(device: DeviceSession, id: String, pin: Data, psk: Data?) throws {
        guard let uuid = UUID(uuidString: id), let deviceID = device.tokens.device_id,
              var parts = URLComponents(url: device.origin, resolvingAgainstBaseURL: false),
              parts.scheme == "https" else { throw LinkError.invalid }
        parts.scheme = "wss"
        parts.path = "/ws/device"
        guard let url = parts.url else { throw LinkError.invalid }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.setValue("Bearer " + device.tokens.access_token, forHTTPHeaderField: "Authorization")
        request.setValue("3", forHTTPHeaderField: "X-OMS-Protocol")
        connection = URLSession(configuration: .ephemeral, delegate: RejectRedirects(), delegateQueue: nil)
        socket = connection.webSocketTask(with: request)
        socket.maximumMessageSize = 1024 * 1024
        phone = deviceID
        peer = withUnsafeBytes(of: uuid.uuid) { Data($0) }
        tunnel = try Tunnel(secret: device.privateKey, pinned: pin, psk: psk)
    }

    func start() async throws -> Fields {
        let watchdog = Task { [weak self] in
            try? await Task.sleep(for: .seconds(25))
            if !Task.isCancelled { self?.stop() }
        }
        defer { watchdog.cancel() }
        socket.resume()
        let registration: Fields = ["device_id": phone, "kind": "phone", "protocol_version": 1]
        try await socket.send(.string(try Self.json(registration)))
        guard case .string(let text) = try await socket.receive(), try Self.fields(text).flag("ok")
        else { throw LinkError.handshake }
        try await socket.send(.data(peer + tunnel.begin()))
        while true {
            let incoming = try await socket.receive()
            guard case .data(let data) = incoming, data.starts(with: peer) else { continue }
            if let last = try tunnel.finish(packet: Data(data.dropFirst(16))) {
                try await socket.send(.data(peer + last))
            }
            break
        }
        reader = Task { [weak self, socket] in
            do {
                while !Task.isCancelled {
                    let packet = try await socket.receive()
                    guard let self else { return }
                    try self.receive(packet)
                }
            } catch { self?.stop() }
        }
        let hello = try await call("hello", ["agent": "sidekick-ios/0.7.0",
            "capabilities": ["chat_identity_v2", "terminal", "history", "native_pty_v1"]], "hello")
        guard (hello["capabilities"] as? [String])?.contains("chat_identity_v2") == true else { throw LinkError.handshake }
        heartbeat = Task { [weak self, socket] in
            do {
                while !Task.isCancelled {
                    try await Task.sleep(for: .seconds(20))
                    try await socket.send(.string(#"{"ping":true}"#))
                }
            } catch { self?.stop() }
        }
        return hello
    }

    private static func json(_ value: Fields) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: value), as: UTF8.self)
    }

    private static func fields(_ json: String) throws -> Fields {
        guard let value = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? Fields else { throw LinkError.invalid }
        return value
    }

    func call(_ kind: String, _ body: Fields = [:], _ response: String = "ack") async throws -> Fields {
        try Task.checkCancellation()
        guard !closed else { throw LinkError.offline }
        guard pending.count < 32, queue.count < 140 else { throw LinkError.limit }
        sequence += 1
        let id = sequence
        let json = try Self.json(["id": String(id), "version": 3, kind: body])
        let frames: [Data]
        do { frames = try tunnel.seal(json: json) } catch { stop(); throw LinkError.invalid }
        let reply: String = try await withCheckedThrowingContinuation { continuation in
            pending[id] = continuation
            deadlines[id] = Task { [weak self] in
                try? await Task.sleep(for: .seconds(60))
                if !Task.isCancelled { self?.stop(reason: .timeout) }
            }
            queue.append(contentsOf: frames)
            if writer == nil { writer = Task { [weak self] in await self?.drain() } }
        }
        let value = try Self.fields(reply)
        if let error = value["error"] as? Fields { throw LinkError.rejected(error.string("message")) }
        guard let result = value[response] as? Fields else { throw LinkError.invalid }
        return result
    }

    private func drain() async {
        defer { writer = nil }
        do {
            while !queue.isEmpty {
                let frame = queue.removeFirst()
                try await socket.send(.data(peer + frame))
            }
        } catch { stop() }
    }

    private func receive(_ packet: URLSessionWebSocketTask.Message) throws {
        switch packet {
        case .string(let text):
            let control = try Self.fields(text)
            if control.string("event") == "updated", !control.flag("online"),
               let id = UUID(uuidString: control.string("device_id")),
               withUnsafeBytes(of: id.uuid, { Data($0) }) == peer { throw LinkError.offline }
        case .data(let data):
            guard data.starts(with: peer), let json = try tunnel.open(packet: Data(data.dropFirst(16))) else { return }
            let value = try Self.fields(json)
            guard value.number("version") == 3 else { throw LinkError.invalid }
            let reply = value.number("reply_to")
            if reply > 0 {
                deadlines.removeValue(forKey: reply)?.cancel()
                pending.removeValue(forKey: reply)?.resume(returning: json)
            } else if value.number("id") == 0, let update = value["event"] as? Fields {
                event?(update)
            }
        @unknown default: throw LinkError.invalid
        }
    }

    func stop(reason: LinkError = .offline) {
        guard !closed else { return }
        closed = true
        reader?.cancel()
        writer?.cancel()
        heartbeat?.cancel()
        socket.cancel(with: .goingAway, reason: nil)
        connection.invalidateAndCancel()
        for timer in deadlines.values { timer.cancel() }
        for item in pending.values { item.resume(throwing: reason) }
        pending.removeAll()
        deadlines.removeAll()
        queue.removeAll()
        disconnected?()
    }
}
