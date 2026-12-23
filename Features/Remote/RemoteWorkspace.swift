import Foundation
import Observation
import CryptoKit

@Observable @MainActor
final class RemoteWorkspace: Identifiable {
    let account: AccountModel
    let station: Station
    let summaries: SummaryStore
    private(set) var link: (any ChatChannel)?
    private var stopChannel: (() -> Void)?
    var tools: [String] = []
    private var quotas: [String: Fields] = [:]

    func quota(for chat: RemoteChat) -> Fields {
        chat.options.quota(cached: quotas[chat.entry.tool.lowercased()] ?? [:])
    }

    private func rememberQuota(_ value: Fields, tool: String) {
        let key = tool.lowercased()
        guard !key.isEmpty, !value.isEmpty else { return }
        if let previous = quotas[key], previous.number("updated_unix_ms") > value.number("updated_unix_ms") { return }
        quotas[key] = value
    }
    var folders: [String] = []
    var capabilities: [String] = []
    var live: [RemoteEntry] = []
    var history: [RemoteEntry] = []
    var page = ""
    var error: String?
    var busy = false
    var chat: RemoteChat?
    let terminalTabs = TerminalTabs()
    private(set) var sideTerminal: RemoteChat?
    var supportsPTY: Bool { capabilities.contains("native_pty_v1") }
    var terminals: [RemoteEntry] { live.filter(\.terminal) }

    func showTerminal(_ item: RemoteEntry?) {
        if let item {
            guard let link, supportsPTY, item.terminal, chat?.entry.terminal == false,
                  sideTerminal?.entry.id != item.id else { return }
            sideTerminal = terminalTabs.open(item, link: link)
        } else if sideTerminal != nil {
            terminalTabs.close()
            sideTerminal = nil
        }
    }
    var scope = 0
    private var drafts: [String: String] = [:]
    private var closing = false
    private var generation = 0

    init(account: AccountModel, station: Station) {
        self.account = account
        self.station = station
        summaries = account.library?.summaries ?? SummaryStore()
    }

    #if DEBUG
    func useFixture(_ fixture: any ChatChannel) {
        link = fixture
        capabilities = ["desktop_preview_v5"]
        if ProcessInfo.processInfo.arguments.contains("-test-terminal") {
            capabilities.append("native_pty_v1")
            folders = ["/workspace/Docklet"]
        }
    }
    #endif

    func open(device: DeviceSession, pin: Data, secret: Data?) async throws {
        let channel = try BridgeLink(device: device, id: station.id, pin: pin, psk: secret)
        do {
            let hello = try await channel.start()
            guard !closing else { throw CancellationError() }
            if secret != nil { try account.remember(station, key: pin, for: device) }
            tools = hello.rows("tools").filter { $0.flag("installed") }.map { $0.string("name") }
            quotas.removeAll()
            for item in hello.rows("tools") { rememberQuota(item.object("quota"), tool: item.string("name")) }
            folders = hello.rows("workspaces").map { $0.string("cwd") }
            capabilities = hello["capabilities"] as? [String] ?? []
            link = channel
            stopChannel = { [weak channel] in channel?.stop() }
            channel.disconnected = { [weak self, weak channel] in
                guard let self, self.link === channel else { return }
                self.link = nil
                self.terminalTabs.close(except: self.sideTerminal ?? self.chat)
                self.chat?.disconnect()
                self.sideTerminal?.disconnect()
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
            if let chat, let link {
                await chat.load(link)
                if self.link === link { await sideTerminal?.load(link) }
            }
            else { await refresh() }
        } catch { self.error = error.localizedDescription }
    }

    func close() {
        closing = true
        terminalTabs.close()
        sideTerminal = nil
        if chat?.pty == nil { chat?.leave() }
        stopChannel?()
        if account.library == nil { summaries.reset() }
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
                for (tool, quota) in result.object("tool_quotas") {
                    if let value = quota as? Fields { rememberQuota(value, tool: tool) }
                }
                live = result.rows("sessions").map { RemoteEntry($0) }.filter { !$0.sessionID.isEmpty }
            }
        } catch { if current == generation { self.error = error.localizedDescription } }
    }

    func select(_ item: RemoteEntry?) {
        let native = supportsPTY && item?.terminal == true && link != nil
        sideTerminal = nil
        if !native { terminalTabs.close() }
        if let old = chat {
            drafts[old.entry.id] = old.draft
            if old.pty == nil { old.leave() }
        }
        chat = nil
        guard let item, let link else { return }
        if native {
            chat = terminalTabs.open(item, link: link)
            return
        }
        let next = RemoteChat(entry: item, link: link)
        if let library = account.library {
            next.saveDownload = { [station] item in try library.saveDownload(item, station: station.id) }
        }
        if !item.sessionID.isEmpty && !item.terminal && account.session != nil {
            let alerts = SessionAlerts(tool: item.tool)
            next.stateChanged = { alerts.refresh($0) }
        }
        if !item.sessionID.isEmpty {
            next.conversationChanged = { [weak self, weak next] id in
                guard let self, let next, self.chat === next,
                      let index = self.live.firstIndex(where: { $0.id == item.id }) else { return }
                self.live[index].conversation = id
            }
        }
        if !item.sessionID.isEmpty, !item.terminal, let library = account.library {
            let key = draftKey(item)
            do { next.draft = try library.draft(key) }
            catch { next.draft = drafts[item.id] ?? ""; next.storageError = error.localizedDescription }
            next.saveText = { text in try library.saveDraft(text, id: key) }
        } else { next.draft = drafts[item.id] ?? "" }
        chat = next
    }

    func start(tool: String, cwd: String, resume: String = "", fork: Bool = false,
               terminal: Bool = false, beside: RemoteChat? = nil) async throws {
        guard let link else { throw LinkError.offline }
        let original = chat
        let originalSide = sideTerminal
        var fields: Fields = ["tool": tool, "cwd": cwd]
        if fork { fields["fork"] = ["conversation_id": resume] }
        else if terminal { fields["pty"] = ["cols": 80, "rows": 24] }
        else {
            fields["native"] = Fields()
            fields["resume_conversation_id"] = resume
        }
        let reply = try await link.call("start_session", fields, "session_started")
        guard self.link === link else { throw LinkError.offline }
        // A late start reply must not take focus from a different tab.
        if terminal && (chat !== original || sideTerminal !== originalSide) {
            let row = RemoteEntry(reply.object("session"))
            guard row.terminal, !row.sessionID.isEmpty else { throw LinkError.invalid }
            live = [row] + live.filter { $0.id != row.id }
            return
        }
        if let beside {
            let row = RemoteEntry(reply.object("session"))
            guard row.terminal, !row.sessionID.isEmpty else { throw LinkError.invalid }
            live = [row] + live.filter { $0.id != row.id }
            if chat === beside { showTerminal(row) }
        } else { try activate(reply.object("session")) }
    }

    func resume(_ item: RemoteEntry) async throws {
        guard let link, item.relation != 1, !item.conversation.isEmpty else { throw LinkError.invalid }
        let result = try await link.call("list_sessions", [:], "sessions")
        guard self.link === link, chat?.entry == item else { return }
        let matches = result.rows("sessions").filter { row in
            row.string("tool") == item.tool && row.string("cwd") == item.cwd &&
            row.object("conversation").string("id") == item.conversation
        }
        if let exact = matches.first(where: { $0.string("id") == item.liveID }) {
            try activate(exact)
        } else if matches.count == 1, let row = matches.first {
            try activate(row)
        } else if !matches.isEmpty {
            throw LinkError.rejected(NSLocalizedString("有多个运行中的实例，请在「进行中」选择。", comment: ""))
        } else if item.resumable {
            try await start(tool: item.tool, cwd: item.cwd, resume: item.conversation)
        } else { throw LinkError.rejected(NSLocalizedString("工作站上的会话已经结束。", comment: "")) }
    }

    func switchMode(_ source: RemoteChat) async throws {
        guard let link, chat === source, source.canWrite, !source.running else { throw LinkError.invalid }
        let row: Fields
        if source.entry.terminal {
            let native = ["source_terminal_id": source.entry.sessionID]
            let reply = try await link.call("start_session", ["tool": "pi", "cwd": source.entry.cwd,
                                            "native": native], "session_started")
            row = reply.object("session")
        } else {
            let reply = try await link.call("switch_to_terminal", ["session_id": source.entry.sessionID,
                                            "cols": 80, "rows": 24], "switch_to_terminal_resp")
            row = reply.object("session")
        }
        guard self.link === link, chat === source else { return }
        try activate(row)
        live.removeAll { $0.id == source.entry.id && $0.id != chat?.entry.id }
        if !source.draft.isEmpty { chat?.draft = source.draft }
    }

    func activate(_ session: Fields) throws {
        let row = RemoteEntry(session)
        guard !row.sessionID.isEmpty else { throw LinkError.invalid }
        scope = 0
        live = [row] + live.filter { $0.id != row.id }
        select(row)
    }

    private func draftKey(_ item: RemoteEntry) -> String {
        let key = [station.id, item.tool, item.cwd, item.sessionID, item.conversation]
        return Data(SHA256.hash(data: Data(key.joined(separator: "\u{0}").utf8))).base64EncodedString()
    }

    func displayTitle(_ item: RemoteEntry) -> String {
        guard !item.terminal else { return item.label }
        return summaries.title(summaryKey(item), fallback: item.label)
    }

    func activity(_ item: RemoteEntry, fallback: Int) -> Int {
        guard let chat, !chat.entry.sessionID.isEmpty else { return fallback }
        let sameHistory = item.sessionID.isEmpty && item.tool == chat.entry.tool && item.conversation == chat.conversation
        guard chat.entry.id == item.id || sameHistory else { return fallback }
        if chat.closed { return 0 }
        guard chat.connected else { return fallback }
        if let request = chat.requests.first { return request.number("kind") == 1 ? 3 : 4 }
        return chat.running ? 2 : 1
    }

    func conversationID(_ item: RemoteEntry) -> String {
        if !item.sessionID.isEmpty, let chat, chat.entry.id == item.id, !chat.conversation.isEmpty {
            return chat.conversation
        }
        return item.conversation
    }

    func summaryKey(_ item: RemoteEntry, conversation: String? = nil) -> String {
        let id = conversation ?? conversationID(item)
        let identity = [station.id, item.tool, id.isEmpty ? item.id : "conversation/" + id]
        return "thread/" + Data(SHA256.hash(data: Data(identity.joined(separator: "\u{0}").utf8))).base64EncodedString()
    }

    func loadedMessages(_ item: RemoteEntry) -> [ChatMessage]? {
        guard let chat, summaryKey(chat.entry, conversation: chat.conversation) == summaryKey(item),
              !chat.timeline.messages.isEmpty else { return nil }
        return chat.timeline.messages
    }

    func summaryMessages(_ item: RemoteEntry) async throws -> [ChatMessage] {
        if let messages = loadedMessages(item) { return messages }
        let id = conversationID(item)
        guard let link, !id.isEmpty else { throw LinkError.offline }
        let request: Fields = ["tool": item.tool, "conversation_id": id, "limit": 96, "before_seq": "0"]
        let page = try await link.call("get_messages", request, "messages")
        guard self.link === link, id == conversationID(item) else { throw CancellationError() }
        var timeline = Timeline()
        timeline.merge(page.rows("messages"), conversation: id)
        return timeline.messages
    }

    func storageKey(_ item: RemoteEntry, forCopy: Bool = false) -> String {
        let id = forCopy ? item.copyID(conversation: conversationID(item)) : item.id
        let identity = [account.address, account.session?.tokens.device_id ?? "", station.id, id]
        return Data(SHA256.hash(data: Data(identity.joined(separator: "\u{0}").utf8))).base64EncodedString()
    }
}
