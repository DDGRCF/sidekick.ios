import CryptoKit
import Foundation

@main
struct RelayContract {
    static func main() async throws {
        let origin = "https://relay.example:8443"
        for invalid in ["http://relay.example", "https://x@relay.example", "https://relay.example?a", "https://relay.example/test"] {
            precondition((try? RelayClient(invalid)) == nil)
        }
        let login = LoginAttempt()
        let start = try login.start(at: RelayClient(origin).origin)
        let redirect = URLComponents(url: start, resolvingAgainstBaseURL: false)?.queryItems?.first?.value
        guard let redirect, let callback = URL(string: redirect + "&code=sample") else { fatalError("Missing callback") }
        let code = try login.code(from: callback)
        precondition(code == "sample")
        precondition((try? LoginAttempt().code(from: callback)) == nil)
        precondition((try? login.code(from: URL(string: callback.absoluteString + "&code=other")!)) == nil)

        let client = try RelayClient(origin) { request in
            guard let url = request.url else { fatalError("Missing URL") }
            precondition(url.host == "relay.example" && url.port == 8443)
            let fields = try JSONDecoder().decode([String:String].self, from: request.httpBody ?? Data("{}".utf8))
            let bearer = request.value(forHTTPHeaderField: "Authorization")
            let response: String
            switch url.path {
            case "/auth/token/exchange":
                precondition(fields["code"] == "sample" && bearer == nil)
                return (Data(#"{"mfa_ticket":"ticket","totp_enrolled":true}"#.utf8), 202)
            case "/auth/totp/verify":
                precondition(fields["mfa_ticket"] == "ticket")
                if fields["code"] != "123456" {
                    return (Data(#"{"error":{"code":"invalid_totp"}}"#.utf8), 401)
                }
                response = #"{"access_token":"login","refresh_token":"initial","expires_at_ms":1,"user_id":"user","device_id":""}"#
            case "/devices/pair":
                precondition(bearer == "Bearer login" && fields["kind"] == "phone")
                guard let encoded = fields["pubkey"], Data(base64Encoded: encoded)?.count == 32 else {
                    fatalError("Missing device key")
                }
                response = #"{"access_token":"bound","refresh_token":"old","expires_at_ms":2,"device_id":"phone1"}"#
            case "/auth/token/refresh":
                precondition(fields["refresh_token"] == "old" && bearer == nil)
                response = #"{"access_token":"new","refresh_token":"rotated","expires_at_ms":3,"device_id":"phone1"}"#
            case "/devices/enroll/approve":
                precondition(bearer == "Bearer new" && fields["device_id"] == "phone1")
                precondition(Set(fields.keys) == ["device_id", "enroll_id", "user_code"])
                precondition(fields["enroll_id"] == "ticket" || fields["user_code"] == "000008")
                let key = Data(repeating: 1, count: 32).base64EncodedString()
                response = """
                {"ok":true,"bridge_device_id":"27aba4ed-1123-4d26-9ec0-2e80c0f19f89","bridge_name":"Desk","bridge_pubkey":"\(key)"}
                """
            case "/devices":
                precondition(bearer == "Bearer new" && request.httpMethod == "GET")
                response = """
                {"devices":[
                  {"id":"a","kind":"bridge","name":"Desk","online":false},
                  {"id":"b","kind":"phone","name":"Phone","online":true},
                  {"id":"c","kind":"bridge","name":"Revoked","online":true,"revoked_at":99},
                  {"id":"d","kind":"bridge","name":"Laptop","online":true}
                ]}
                """
            case "/auth/logout":
                precondition(fields["refresh_token"] == "rotated")
                response = "{}"
            default: fatalError("Unexpected request")
            }
            return (Data(response.utf8), 200)
        }
        guard case let .challenge(ticket, true) = try await client.exchange(code) else { fatalError("Missing MFA") }
        do {
            _ = try await client.verify(ticket: ticket, code: "invalid", enrolling: false)
            fatalError("Invalid code accepted")
        } catch RelayFailure.invalidCode {}
        let (tokens, _) = try await client.verify(ticket: ticket, code: "123456", enrolling: false)
        let device = try await client.register(tokens, name: "iPhone")
        let restored = try JSONDecoder().decode(DeviceSession.self, from: JSONEncoder().encode(device))
        let refreshed = try await client.refresh(restored)
        precondition(refreshed.privateKey == device.privateKey && refreshed.tokens.refresh_token == "rotated")
        let other = try RelayClient("https://other.example") { _ in fatalError("Credentials sent to another relay") }
        do {
            _ = try await other.stations(refreshed)
            fatalError("Origin mismatch accepted")
        } catch RelayFailure.origin {}
        let stations = try await client.stations(refreshed)
        precondition(stations.map(\.id) == ["d","a"])
        let pin = Data(repeating: 1, count: 32)
        let secret = Data(repeating: 2, count: 32).base64EncodedString()
        let qr = """
        {"v":1,"relay":"wss://relay.example:8443","eid":"ticket","pk":"\(pin.base64EncodedString())","psk":"\(secret)"}
        """
        let manual = try Enrollment(payload: "000008", password: secret, origin: client.origin)
        let codePair = try Enrollment(payload: qr, password: "", origin: client.origin)
        precondition((try? Enrollment(payload: qr, password: "", origin: other.origin)) == nil)
        precondition((try? Enrollment(payload: "000008", password: "xx", origin: client.origin)) == nil)
        for pairing in [manual, codePair] {
            let (station, key) = try await client.approve(pairing, device: refreshed)
            precondition(key == pin && station.name == "Desk")
            var changed = refreshed
            changed.pins = [station.id: Data(repeating: 3, count: 32)]
            do {
                _ = try await client.approve(pairing, device: changed)
                fatalError("Changed pin accepted")
            } catch RelayFailure.invalidData {}
        }
        try await client.logout(refreshed.tokens)

        let setup = try RelayClient(origin) { request in
            let path = request.url?.path
            switch path {
            case "/auth/totp/enroll":
                return (Data(#"{"secret":"test-secret"}"#.utf8), 200)
            case "/auth/totp/confirm":
                return (Data(#"{"recovery_codes":["backup"],"access_token":"a","refresh_token":"b","expires_at_ms":4}"#.utf8), 200)
            case "/auth/token/exchange":
                return (Data(#"{"access_token":"a","refresh_token":"b","expires_at_ms":4,"user_id":"user"}"#.utf8), 200)
            default:
                fatalError("Unexpected enrollment request")
            }
        }
        guard case .authenticated = try await setup.exchange("direct") else { fatalError("Expected direct login") }
        let totpSecret = try await setup.enroll(ticket: "setup")
        precondition(totpSecret == "test-secret")
        let (_, codes) = try await setup.verify(ticket: "setup", code: "123456", enrolling: true)
        precondition(codes == ["backup"])
        print("Relay contract passed")
    }
}
