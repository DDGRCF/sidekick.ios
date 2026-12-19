import Foundation
import Observation
import CryptoKit

struct RemoteEntry: Identifiable, Hashable {
    let sessionID, conversation, tool, cwd, title, preview: String
    let backend, relation, activity: Int
    let resumable: Bool
    let parent: String
    var id: String { sessionID.isEmpty ? "history/\(tool)/\(conversation)" : "live/" + sessionID }
    var terminal: Bool { backend == 1 || backend == 2 }
    var label: String { title.isEmpty ? (cwd as NSString).lastPathComponent : title }

    init(_ row: Fields, history: Bool = false) {
        sessionID = history ? "" : row.string("id")
        conversation = row.object("conversation").string("id")
        resumable = row.object("conversation").flag("resumable")
        tool = row.string("tool")
        cwd = row.string("cwd")
        title = row.string("title")
        preview = row.string(history ? "preview" : "last_reply_preview")
        backend = row.number("backend")
        relation = row.number("relation")
        activity = row.number("activity")
        parent = row.string("parent_id")
    }
}

@Observable @MainActor
final class RemoteWorkspace: Identifiable {
    let account: AccountModel
    let station: Station
    private(set) var link: BridgeLink?
    var tools: [String] = []
    var folders: [String] = []
    var capabilities: [String] = []
    var live: [RemoteEntry] = []
    var history: [RemoteEntry] = []
    var page = ""
    var error: String?
    var busy = false
    var chat: RemoteChat?
    var scope = 0
    private var drafts: [String: String] = [:]
    private var closing = false
    private var generation = 0

    init(account: AccountModel, station: Station) {
        self.account = account
        self.station = station
    }

    func open(device: DeviceSession, pin: Data, secret: Data?) async throws {
        let channel = try BridgeLink(device: device, id: station.id, pin: pin, psk: secret)
        do {
            let hello = try await channel.start()
            guard !closing else { throw CancellationError() }
            if secret != nil { try account.remember(station, key: pin, for: device) }
            tools = hello.rows("tools").filter { $0.flag("installed") }.map { $0.string("name") }
            folders = hello.rows("workspaces").map { $0.string("cwd") }
            capabilities = hello["capabilities"] as? [String] ?? []
            link = channel
            channel.disconnected = { [weak self, weak channel] in
                guard let self, self.link === channel else { return }
                self.link = nil
                self.chat?.disconnect()
                self.error = LinkError.offline.localizedDescription
            }
        } catch {
            channel.stop()
            throw error
        }
    }

    func reconnect() async {
        guard !busy, link == nil else { return }
        busy = true
        defer { busy = false }
        do {
            let device = try await account.credentials()
            guard let pin = device.pins?[station.id] else { throw LinkError.handshake }
            try await open(device: device, pin: pin, secret: nil)
            error = nil
            if let chat, let link { await chat.load(link) }
            else { await refresh() }
        } catch { self.error = error.localizedDescription }
    }

    func close() {
        closing = true
        link?.stop()
        chat = nil
        drafts.removeAll()
    }

    func refresh(more: Bool = false) async {
        guard let link else { return }
        generation += 1
        let current = generation
        let historyMode = scope != 0
        error = nil
        do {
            if historyMode {
                let result = try await link.call("list_history", ["limit": 50, "page_token": more ? page : ""], "history")
                guard current == generation else { return }
                let entries = result.rows("entries").map { RemoteEntry($0, history: true) }
                var seen = Set<String>()
                history = ((more ? history : []) + entries).filter { !$0.conversation.isEmpty && seen.insert($0.id).inserted }
                page = result.string("next_page_token")
            } else {
                let result = try await link.call("list_sessions", [:], "sessions")
                guard current == generation else { return }
                live = result.rows("sessions").map { RemoteEntry($0) }.filter { !$0.sessionID.isEmpty }
            }
        } catch { if current == generation { self.error = error.localizedDescription } }
    }

    func select(_ item: RemoteEntry?) {
        if let old = chat {
            drafts[old.entry.id] = old.draft
            old.leave()
        }
        chat = nil
        guard let item, let link else { return }
        let next = RemoteChat(entry: item, link: link)
        next.draft = drafts[item.id] ?? ""
        chat = next
    }

    func start(tool: String, cwd: String, resume: String = "", fork: Bool = false,
               terminal: Bool = false) async throws {
        guard let link else { throw LinkError.offline }
        var fields: Fields = ["tool": tool, "cwd": cwd]
        if fork { fields["fork"] = ["conversation_id": resume] }
        else if terminal { fields["pty"] = ["cols": 80, "rows": 24] }
        else {
            fields["native"] = Fields()
            fields["resume_conversation_id"] = resume
        }
        let reply = try await link.call("start_session", fields, "session_started")
        try activate(reply.object("session"))
    }

    func activate(_ session: Fields) throws {
        let row = RemoteEntry(session)
        guard !row.sessionID.isEmpty else { throw LinkError.invalid }
        scope = 0
        live = [row] + live.filter { $0.id != row.id }
        select(row)
    }

    func storageKey(_ item: RemoteEntry) -> String {
        let identity = [account.address, account.session?.tokens.device_id ?? "", station.id, item.id]
        return Data(SHA256.hash(data: Data(identity.joined(separator: "\u{0}").utf8))).base64EncodedString()
    }
}
