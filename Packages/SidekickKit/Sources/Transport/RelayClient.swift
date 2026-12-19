import Foundation
import CryptoKit

struct LoginAttempt {
    let nonce = UUID().uuidString

    func start(at origin: URL) throws -> URL {
        var parts = URLComponents(url: origin.appending(path: "auth/github/start"), resolvingAgainstBaseURL: false)
        parts?.queryItems = [URLQueryItem(name: "redirect_uri", value: "sidekick://auth/callback?nonce=" + nonce)]
        guard let url = parts?.url else { throw RelayFailure.origin }
        return url
    }

    func code(from url: URL) throws -> String {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme == "sidekick", parts.host == "auth", parts.path == "/callback",
              parts.port == nil, parts.user == nil, parts.password == nil, parts.fragment == nil,
              let items = parts.queryItems, items.count == 2,
              items.first(where: { $0.name == "nonce" })?.value == nonce,
              let code = items.first(where: { $0.name == "code" })?.value, !code.isEmpty
        else { throw RelayFailure.callback }
        return code
    }
}

final class RejectRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

struct RelayClient: Sendable {
    typealias Transport = @Sendable (URLRequest) async throws -> (Data, Int)
    let origin: URL
    private let send: Transport

    init(_ address: String, transport: Transport? = nil) throws {
        let text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var parts = URLComponents(string: text, encodingInvalidCharacters: false),
              parts.scheme?.lowercased() == "https", let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
              parts.path.isEmpty || parts.path == "/", (1...65535).contains(parts.port ?? 443)
        else { throw RelayFailure.origin }
        parts.path = ""
        guard let origin = parts.url else { throw RelayFailure.origin }
        self.origin = origin
        self.send = transport ?? { request in
            let (data, response) = try await URLSession.shared.data(for: request, delegate: RejectRedirects())
            guard let http = response as? HTTPURLResponse else { throw RelayFailure.invalidData }
            return (data, http.statusCode)
        }
    }

    private func request(_ path: String, _ fields: [String: String]? = nil,
                         bearer: String? = nil) async throws -> (Data, Int) {
        var request = URLRequest(url: origin.appending(path: path), cachePolicy: .reloadIgnoringLocalCacheData,
                                 timeoutInterval: 20)
        request.httpShouldHandleCookies = false
        request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        if let bearer { request.setValue("Bearer " + bearer, forHTTPHeaderField: "Authorization") }
        if let fields {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(fields)
        }
        let (data, status) = try await send(request)
        if status == 401 || status == 403 {
            struct Failure: Decodable {
                struct Reason: Decodable { let code: String }
                let error: Reason
            }
            let code = try? JSONDecoder().decode(Failure.self, from: data).error.code
            if code == "invalid_totp" { throw RelayFailure.invalidCode }
            throw RelayFailure.expired
        }
        guard status == 200 || (status == 202 && path == "auth/token/exchange")
        else { throw RelayFailure.unavailable(status) }
        return (data, status)
    }

    private func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        guard let value = try? JSONDecoder().decode(type, from: data) else { throw RelayFailure.invalidData }
        return value
    }

    private func tokens(_ data: Data) throws -> RelayTokens {
        let result = try decode(RelayTokens.self, data)
        guard result.valid else { throw RelayFailure.invalidData }
        return result
    }

    func exchange(_ code: String) async throws -> LoginReply {
        let (data, status) = try await request("auth/token/exchange", ["code": code])
        if status == 202 {
            struct Challenge: Decodable { let mfa_ticket: String; let totp_enrolled: Bool }
            let value = try decode(Challenge.self, data)
            guard !value.mfa_ticket.isEmpty else { throw RelayFailure.invalidData }
            return .challenge(ticket: value.mfa_ticket, enrolled: value.totp_enrolled)
        }
        return .authenticated(try tokens(data))
    }

    func enroll(ticket: String) async throws -> String {
        struct Enrollment: Decodable { let secret: String }
        let (data, _) = try await request("auth/totp/enroll", ["mfa_ticket": ticket])
        let secret = try decode(Enrollment.self, data).secret
        guard !secret.isEmpty else { throw RelayFailure.invalidData }
        return secret
    }

    func verify(ticket: String, code: String, enrolling: Bool) async throws -> (RelayTokens, [String]) {
        let (data, _) = try await request(enrolling ? "auth/totp/confirm" : "auth/totp/verify",
                                          ["mfa_ticket": ticket, "code": code])
        struct Recovery: Decodable { let recovery_codes: [String] }
        let recovery = enrolling ? try decode(Recovery.self, data).recovery_codes : []
        return (try tokens(data), recovery)
    }

    func register(_ login: RelayTokens, name: String) async throws -> DeviceSession {
        let key = Curve25519.KeyAgreement.PrivateKey()
        let fields = ["kind": "phone", "name": name, "pubkey": key.publicKey.rawRepresentation.base64EncodedString()]
        let (data, _) = try await request("devices/pair", fields, bearer: login.access_token)
        let bound = try tokens(data)
        guard bound.device_id?.isEmpty == false else { throw RelayFailure.invalidData }
        return DeviceSession(origin: origin, privateKey: key.rawRepresentation, tokens: bound)
    }

    func refresh(_ session: DeviceSession) async throws -> DeviceSession {
        guard session.origin == origin else { throw RelayFailure.origin }
        let (data, _) = try await request("auth/token/refresh", ["refresh_token": session.tokens.refresh_token])
        var updated = session
        updated.tokens = try tokens(data)
        guard updated.tokens.device_id == session.tokens.device_id else { throw RelayFailure.invalidData }
        return updated
    }

    func stations(_ session: DeviceSession) async throws -> [Station] {
        guard session.origin == origin else { throw RelayFailure.origin }
        struct Devices: Decodable { let devices: [Station] }
        let (data, _) = try await request("devices", bearer: session.tokens.access_token)
        return try decode(Devices.self, data).devices
            .filter { $0.kind == "bridge" && $0.revoked_at == nil }
            .sorted { $0.online != $1.online ? $0.online : $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func logout(_ tokens: RelayTokens) async throws {
        _ = try await request("auth/logout", ["refresh_token": tokens.refresh_token])
    }
}

struct Enrollment: Sendable {
    let code: String
    let id: String
    let key: Data?
    let secret: Data

    init(payload: String, password: String, origin: URL) throws {
        let value = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        let psk: String
        if value.hasPrefix("{") {
            struct QR: Decodable {
                let v: Int
                let relay, eid, pk, psk: String
            }
            guard let qr = try? JSONDecoder().decode(QR.self, from: Data(value.utf8)),
                  qr.v == 1, !qr.eid.isEmpty, let pin = Data(base64Encoded: qr.pk), pin.count == 32,
                  var relay = URLComponents(string: qr.relay) else { throw RelayFailure.invalidData }
            if relay.scheme == "wss" { relay.scheme = "https" }
            if relay.path == "/ws/device" { relay.path = "" }
            guard let url = relay.string, try RelayClient(url).origin == origin else { throw RelayFailure.origin }
            key = pin
            id = qr.eid
            code = ""
            psk = qr.psk
        } else {
            guard value.utf8.count == 6, value.utf8.allSatisfy({ (48...57).contains($0) })
            else { throw RelayFailure.invalidCode }
            key = nil
            id = ""
            code = value
            psk = password.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let bytes = Data(base64Encoded: psk), bytes.count == 32 else { throw RelayFailure.invalidData }
        secret = bytes
    }
}

extension RelayClient {
    func approve(_ enrollment: Enrollment, device: DeviceSession) async throws -> (Station, Data) {
        struct Approval: Decodable {
            let ok: Bool
            let bridge_device_id, bridge_name, bridge_pubkey: String
        }
        guard origin == device.origin, let phone = device.tokens.device_id else { throw RelayFailure.origin }
        let (data, _) = try await request("devices/enroll/approve",
            ["enroll_id": enrollment.id, "user_code": enrollment.code, "device_id": phone],
            bearer: device.tokens.access_token)
        let reply = try decode(Approval.self, data)
        guard reply.ok, UUID(uuidString: reply.bridge_device_id) != nil,
              let key = Data(base64Encoded: reply.bridge_pubkey), key.count == 32,
              enrollment.key == nil || enrollment.key == key,
              device.pins?[reply.bridge_device_id].map({ $0 == key }) ?? true
        else { throw RelayFailure.invalidData }
        return (Station(id: reply.bridge_device_id, kind: "bridge", name: reply.bridge_name,
                        online: true, revoked_at: nil), key)
    }
}
