import AuthenticationServices
import Observation
import UIKit

@MainActor @Observable
final class AccountModel {
    enum Screen {
        case login
        case verify(String, String?)
        case recovery([String], RelayTokens)
        case stations
    }

    private(set) var screen: Screen = .login
    private(set) var busy = false
    private(set) var error: String?
    private(set) var stations: [Station]?
    private(set) var session: DeviceSession?
    private let vault = SessionVault()
    private var restored = false
    var address = "https://117.72.202.164"

    func restore() async {
        guard !restored else { return }
        restored = true
        await perform {
            guard let saved = try vault.read() else { return }
            address = saved.origin.absoluteString
            session = saved
            screen = .stations
            try await load()
        }
    }

    func login(using browser: WebAuthenticationSession) async {
        await perform {
            let client = try RelayClient(address)
            address = client.origin.absoluteString
            let attempt = LoginAttempt()
            let callback = try await browser.authenticate(using: attempt.start(at: client.origin),
                                                          callbackURLScheme: "sidekick")
            switch try await client.exchange(attempt.code(from: callback)) {
            case .authenticated(let tokens):
                try await register(tokens)
            case .challenge(let ticket, let enrolled):
                let secret = enrolled ? nil : try await client.enroll(ticket: ticket)
                screen = .verify(ticket, secret)
            }
        }
    }

    func verify(_ code: String) async {
        guard case let .verify(ticket, secret) = screen else { return }
        await perform {
            let (tokens, codes) = try await RelayClient(address).verify(
                ticket: ticket, code: code.trimmingCharacters(in: .whitespacesAndNewlines), enrolling: secret != nil)
            if codes.isEmpty {
                screen = .login
                try await register(tokens)
            } else {
                screen = .recovery(codes, tokens)
            }
        }
    }

    func finishEnrollment() async {
        guard case let .recovery(_, tokens) = screen else { return }
        await perform { try await register(tokens) }
    }

    private func register(_ tokens: RelayTokens) async throws {
        let client = try RelayClient(address)
        let device = try await client.register(tokens, name: UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone")
        try vault.save(device)
        session = device
        screen = .stations
        try? await client.logout(tokens)
        try await load()
    }

    func reload() async {
        await perform { try await load() }
    }

    private func load() async throws {
        guard var device = session else { return }
        let client = try RelayClient(device.origin.absoluteString)
        let nearExpiry = device.tokens.expires_at_ms <= Int64(Date.now.timeIntervalSince1970 * 1000) + 60_000
        if !nearExpiry {
            do {
                stations = try await client.stations(device)
                return
            } catch RelayFailure.expired {
                // Refresh once. Rotating refresh tokens must never be used concurrently.
            }
        }
        device = try await client.refresh(device)
        try vault.save(device)
        session = device
        stations = try await client.stations(device)
    }

    func logout() async {
        await perform {
            let previous = session
            try reset()
            if let previous {
                do {
                    try await RelayClient(previous.origin.absoluteString).logout(previous.tokens)
                } catch {
                    self.error = "本机已退出，中继未确认注销。"
                }
            }
        }
    }

    func cancelChallenge() {
        guard !busy else { return }
        error = nil
        screen = .login
    }

    private func reset() throws {
        try vault.clear()
        session = nil
        stations = nil
        screen = .login
    }

    private func perform(_ operation: () async throws -> Void) async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            try await operation()
        } catch is CancellationError {
            return
        } catch let failure as ASWebAuthenticationSessionError where failure.code == .canceledLogin {
            return
        } catch RelayFailure.expired {
            do {
                try reset()
                error = RelayFailure.expired.errorDescription
            } catch {
                self.error = RelayFailure.storage.errorDescription
            }
        } catch let failure as RelayFailure {
            error = failure.errorDescription
        } catch {
            self.error = "无法连接中继，请检查网络、HTTPS 证书或服务地址。"
        }
    }
}
