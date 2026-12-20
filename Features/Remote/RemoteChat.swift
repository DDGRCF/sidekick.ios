import Foundation
import Observation

enum ChatPanel: String, Identifiable {
    case transfers = "本次传输"
    case related = "关联会话"
    case config = "模型与权限", commands = "命令", files = "工作区文件", context = "工作区改动"
    case handover = "交接会话", btw = "旁白追问", request = "等待回复", compact = "压缩上下文"
    var id: String { rawValue }
}

struct FileTransfer: Identifiable {
    let id = UUID()
    let name: String
    let uploading: Bool
    var total = 0
    var completed = 0
    var cancelled = false
    var committing = false
    var reference = ""
    var hash = Data()
}

final class MediaPayload {
    let data: Data
    let hash: Data
    let mime: String

    init(_ data: Data, hash: Data, mime: String) {
        self.data = data
        self.hash = hash
        self.mime = mime
    }
}

@MainActor @Observable
final class RemoteChat {
    let entry: RemoteEntry
    private(set) var link: any ChatChannel
    private(set) var timeline = Timeline()
    private(set) var requests: [Fields] = []
    private(set) var screen = ""
    private(set) var dialog: Fields = [:]
    private(set) var connected = false
    private(set) var closed = false
    private(set) var loading = false
    private(set) var working: Bool
    private(set) var busy = false
    private(set) var conversation: String {
        didSet {
            if conversation != oldValue && !conversation.isEmpty { conversationChanged?(conversation) }
        }
    }
    @ObservationIgnored var conversationChanged: ((String) -> Void)?
    private(set) var options = SessionOptions(config: [:])
    var config: Fields { options.config }
    @ObservationIgnored private var configRevision = 0
    @ObservationIgnored private var usageRefresh: Task<Void, Never>?
    @ObservationIgnored var saveText: ((String) throws -> Void)?
    @ObservationIgnored private var pendingSave: Task<Void, Never>?
    var storageError: String?
    var draft = "" {
        didSet {
            guard saveText != nil, oldValue != draft, !left else { return }
            pendingSave?.cancel()
            pendingSave = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
                self?.flushDraft()
            }
            if draft.isEmpty { flushDraft() }
        }
    }

    func flushDraft() {
        guard pendingSave != nil else { return }
        pendingSave?.cancel()
        pendingSave = nil
        do { try saveText?(draft); storageError = nil }
        catch { storageError = error.localizedDescription }
    }

    var quote: ChatMessage?
    var error: String?
    var panel: ChatPanel?
    @ObservationIgnored let mediaCache = NSCache<NSString, MediaPayload>()
    @ObservationIgnored var readingMedia = Set<String>()
    var preview: URL?
    var progress: FileTransfer?
    var transfers: [FileTransfer] = []

    func cancelTransfer() {
        if progress?.committing == false { progress?.cancelled = true }
    }

    func checkTransfer() throws {
        guard connected, progress?.cancelled == false else { throw CancellationError() }
    }

    func recordTransfer(_ reference: String, hash: Data) {
        guard var item = progress else { return }
        item.reference = reference
        item.hash = hash
        transfers.insert(item, at: 0)
        transfers = Array(transfers.prefix(30))
    }

    var aside: [[String: String]] = []
    private var generation = 0
    private var subscribed = false
    private var left = false

    init(entry: RemoteEntry, link: any ChatChannel) {
        mediaCache.totalCostLimit = 24 * 1024 * 1024
        mediaCache.countLimit = 36
        self.entry = entry
        self.link = link
        conversation = entry.conversation
        working = entry.activity == 2
    }

    var base: Fields { ["session_id": entry.sessionID] }
    var canWrite: Bool { connected && !closed && !entry.sessionID.isEmpty }
    var running: Bool { working || timeline.streaming.flag("active") }
    var fields: Fields { ["session_id": entry.sessionID, "tool": entry.tool, "cwd": entry.cwd] }

    func load(_ channel: any ChatChannel) async {
        guard !left, !connected else { return }
        generation += 1
        link = channel
        error = nil
        timeline = Timeline()
        channel.event = { [weak self, weak channel] event in
            guard let self, self.link === channel else { return }
            self.receive(event)
        }
        do {
            if !entry.sessionID.isEmpty {
                let streams = entry.terminal ? [2] : [1, 3]
                subscribed = true
                _ = try await channel.call("subscribe", ["session_id": entry.sessionID, "streams": streams,
                                                       "initial_tail_limit": 100, "after_seq": "0"])
            }
            guard !left, link === channel else { return }
            connected = true
            if !entry.terminal && !conversation.isEmpty { await history() }
            if canWrite && !entry.terminal && link === channel {
                try? await refreshConfiguration()
                if link === channel { backfillUsage() }
            }
        } catch { if link === channel { self.error = error.localizedDescription } }
    }

    private func applyConfiguration(_ next: Fields) {
        configRevision += 1
        options = SessionOptions(config: next)
        working = next.flag("is_running")
    }

    func refreshConfiguration() async throws {
        guard canWrite else { throw LinkError.offline }
        let channel = link
        let current = generation
        let revision = configRevision
        let result = try await channel.call("get_session_config", base, "session_config")
        try Task.checkCancellation()
        guard current == generation, link === channel, canWrite else { throw CancellationError() }
        guard revision == configRevision else { return }
        guard result.string("session_id") == entry.sessionID else { throw LinkError.invalid }
        applyConfiguration(result)
    }

    /// Never replay a selection. A push can carry newer usage while the mutation is in flight.
    func changeConfiguration(_ field: String, to value: Any) async throws {
        guard canWrite else { throw LinkError.offline }
        let failure: String
        switch field {
        case "model": failure = "未确认模型切换"
        case "thinking_level": failure = "未确认思考强度切换"
        case "runtime_mode": failure = "未确认权限切换"
        default: throw LinkError.invalid
        }
        let originalModel = options.modelID
        func confirms(_ snapshot: Fields) -> Bool {
            guard snapshot.string("session_id") == entry.sessionID else { return false }
            if field == "model", let id = value as? String {
                return !id.isEmpty && SessionOptions(config: snapshot).modelID == id
            }
            if field == "thinking_level", !originalModel.isEmpty,
               SessionOptions(config: snapshot).modelID != originalModel { return false }
            if let text = value as? String { return !text.isEmpty && snapshot.string(field) == text }
            return snapshot.number(field) == (value as? Int)
        }
        usageRefresh?.cancel()
        let channel = link
        let current = generation
        let revision = configRevision
        var request = base
        request[field] = value
        let result = try await channel.call("set_session_config", request, "session_config")
        guard current == generation, link === channel, canWrite else { throw CancellationError() }
        if confirms(result) && configRevision == revision {
            applyConfiguration(result)
        } else if !confirms(config) {
            try await refreshConfiguration()
            guard confirms(config) else { throw LinkError.rejected(failure) }
        }
        backfillUsage()
    }

    private func backfillUsage() {
        usageRefresh?.cancel()
        guard canWrite, !config.isEmpty, !hasUsage else { return }
        let selected = options.modelID
        usageRefresh = Task { [weak self] in
            for delay in [700, 1500, 1500] {
                do { try await Task.sleep(for: .milliseconds(delay)) } catch { return }
                guard let self, self.canWrite, !self.hasUsage, self.options.modelID == selected else { return }
                try? await self.refreshConfiguration()
            }
        }
    }

    private var hasUsage: Bool { options.contextPercent != nil }

    func history(earlier: Bool = false) async {
        guard !loading, !left, !conversation.isEmpty else { return }
        var body: Fields = ["tool": entry.tool, "conversation_id": conversation, "limit": 100, "before_seq": "0"]
        if earlier {
            guard let anchor = timeline.earliest else { return }
            body["anchor"] = anchor
            body["before_seq"] = anchor.string("seq")
        }
        let current = generation
        loading = true
        defer { if current == generation { loading = false } }
        do {
            let page = try await link.call("get_messages", body, "messages")
            guard current == generation else { return }
            if page.number("reset_reason") != 0 { timeline.reset(); quote = nil }
            timeline.merge(page.rows("messages"), conversation: conversation, more: page.flag("has_more"))
        } catch { if current == generation { self.error = error.localizedDescription } }
    }

    private func recover() {
        generation += 1
        loading = false
        timeline.reset()
        requests = []
        if panel == .request { panel = nil }
        quote = nil
        Task { await history() }
    }

    private func receive(_ event: Fields) {
        guard !left, !closed, event.string("session_id") == entry.sessionID, !entry.sessionID.isEmpty else { return }
        let previous = timeline.lastEvent
        let seq = event.number("event_seq")
        guard timeline.accept(event: seq) else { return }
        if event.flag("reset") || (previous > 0 && seq > previous + 1) { recover() }
        if let message = event["message"] as? Fields {
            if conversation.isEmpty { conversation = message.string("conversation_id") }
            timeline.merge([message], conversation: conversation)
        } else if let draft = event["draft"] as? Fields {
            timeline.updateDraft(draft)
            working = timeline.streaming.flag("active")
        } else if let request = event["runtime_request"] as? Fields {
            let id = request.string("request_id")
            requests.removeAll { $0.string("request_id") == id }
            if !request.flag("resolved") && !id.isEmpty { requests.append(request) }
            if panel == .request && (requests.isEmpty || requests.first?.number("kind") == 1) { panel = nil }
        } else if let updated = event["updated"] as? Fields {
            working = updated.number("activity") == 2
            let next = updated.object("conversation").string("id")
            if !next.isEmpty && next != conversation { conversation = next; recover() }
        } else if let updated = event["config_updated"] as? Fields {
            if updated.string("session_id") == entry.sessionID {
                let previousModel = options.modelID
                applyConfiguration(updated)
                if previousModel != options.modelID { backfillUsage() }
            }
        } else if let bytes = (event["screen"] as? Fields)?.bytes("ansi") {
            screen = String(decoding: bytes, as: UTF8.self)
                .replacingOccurrences(of: #"\x1b\[[0-?]*[ -/]*[@-~]"#, with: "", options: .regularExpression)
        } else if let dialog = event["dialog"] as? Fields {
            self.dialog = dialog
        } else if event["closed"] != nil { finish() }
    }

    func disconnect() {
        usageRefresh?.cancel()
        progress?.cancelled = true
        flushDraft()
        link.event = nil
        connected = false
        subscribed = false
        generation += 1
        loading = false
        requests = []
        panel = nil
    }

    func leave() {
        flushDraft()
        left = true
        link.event = nil
        if subscribed {
            let channel = link
            let body = base
            Task { _ = try? await channel.call("unsubscribe", body) }
        }
        disconnect()
        mediaCache.removeAllObjects()
        clearPreview()
    }

    func finish() {
        usageRefresh?.cancel()
        closed = true
        requests = []
        panel = nil
        working = false
    }

    func perform(_ operation: @escaping @MainActor () async throws -> Void) {
        guard !busy, !left else { return }
        busy = true
        error = nil
        let channel = link
        Task {
            defer { busy = false }
            guard !left, connected, channel === link else { return }
            do { try await operation() }
            catch is CancellationError { return }
            catch { self.error = error.localizedDescription }
        }
    }

    func send() {
        guard canWrite, !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let snapshot = draft
        let original = quote
        let text = original?.quoting(in: snapshot) ?? snapshot
        perform {
            _ = try await self.link.call("input", ["session_id": self.entry.sessionID, "text": text, "submit": true])
            if self.draft == snapshot { self.draft = "" }
            if self.quote?.id == original?.id { self.quote = nil }
        }
    }

    func reply(to id: String, response: Fields) {
        perform {
            guard self.canWrite, self.requests.first?.string("request_id") == id else { throw LinkError.invalid }
            var body = self.base
            body["request_id"] = id
            body.merge(response) { _, new in new }
            _ = try await self.link.call("respond_runtime_request", body)
            self.requests.removeAll { $0.string("request_id") == id }
            self.panel = nil
        }
    }

    func key(_ value: Int) {
        perform {
            _ = try await self.link.call("keys", ["session_id": self.entry.sessionID, "keys": [value]])
        }
    }

    func clearPreview() {
        if let preview { try? FileManager.default.removeItem(at: preview.deletingLastPathComponent()) }
        preview = nil
    }
}
