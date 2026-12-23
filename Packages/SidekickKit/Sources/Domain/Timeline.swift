import Foundation

struct Timeline {
    private var entries: [Int: ChatMessage] = [:]
    struct Attachment {
        let path: String
        let format: InlineMedia
        let size: Int
        let thumbnail: Data?
    }

    // Preview hints stay in the live session and are excluded from saved copies.
    private(set) var attachments: [String: Attachment] = [:]
    private var anchors: [Int: String] = [:]
    private(set) var messages: [ChatMessage] = []
    private(set) var hasMore = false
    private(set) var revision = 0
    private(set) var streaming: Fields = [:]
    private(set) var lastEvent = 0

    var earliest: Fields? {
        guard let seq = entries.keys.min(), let id = anchors[seq], !id.isEmpty else { return nil }
        return ["seq": String(seq), "message_id": id]
    }

    mutating func accept(event: Int) -> Bool {
        guard event > lastEvent || event == 0 else { return false }
        lastEvent = event
        return true
    }

    mutating func updateDraft(_ draft: Fields) {
        if draft.string("turn_id") == streaming.string("turn_id"),
           draft.number("revision") < streaming.number("revision") { return }
        streaming = draft
    }

    mutating func reset() {
        entries.removeAll()
        anchors.removeAll()
        attachments.removeAll()
        streaming = [:]
        messages = []
        hasMore = false
        revision += 1
    }

    mutating func merge(_ rows: [Fields], conversation: String, more: Bool? = nil) {
        if let more { hasMore = more }
        for row in rows {
            let seq = row.number("seq")
            guard seq > 0, row.string("conversation_id").isEmpty || conversation == row.string("conversation_id"),
                  more == nil || entries[seq] == nil else { continue }
            anchors[seq] = row.string("id")
            let role: ChatMessage.Role = switch row.number("role") {
            case 1: .user
            case 2: .assistant
            case 4: .tool
            default: .system
            }
            let parts = row.rows("parts")
            for part in parts {
                guard let media = part["media"] as? Fields, !media.string("media_id").isEmpty else { continue }
                let thumb = media.string("thumbnail")
                let image = !thumb.isEmpty && thumb.utf8.count <= 350_000 ? Data(base64Encoded: thumb) : nil
                let format = InlineMedia(name: media.string("filename"), mime: media.string("mime_type"), kind: media.number("kind"))
                attachments[media.string("media_id")] = Attachment(path: media.string("path"), format: format, size: media.number("size_bytes"), thumbnail: image)
            }
            let blocks = parts.flatMap(ChatMessage.Block.parse)
            entries[seq] = ChatMessage(id: "\(seq)/" + row.string("id"), role: role, blocks: blocks)
        }
        messages = entries.keys.sorted().compactMap { entries[$0] }.filter { !$0.blocks.isEmpty }
        revision += 1
    }
}

extension ChatMessage.Block {
    static func parse(_ part: Fields) -> [Self] {
        if let text = part["text"] as? Fields { return splitFences(text.string("text")) }
        if let thinking = part["thinking"] as? Fields { return [.detail(title: NSLocalizedString("思考", comment: ""), content: thinking.string("text"))] }
        if let call = part["tool_call"] as? Fields {
            return [.detail(title: call.string("name"), content: call.string("input_json"))]
        }
        if let result = part["tool_result"] as? Fields {
            return [.detail(title: result.flag("is_error") ? NSLocalizedString("执行出错", comment: "") : NSLocalizedString("执行结果", comment: ""), content: result.string("output"))]
        }
        if let media = part["media"] as? Fields {
            let name = media.string("filename")
            return [.media(id: media.string("media_id"), name: name.isEmpty ? NSLocalizedString("附件", comment: "") : name,
                           hash: media.bytes("sha256_plain") ?? Data())]
        }
        if let event = part["system_event"] as? Fields {
            return [.text([event.string("title"), event.string("detail")].filter { !$0.isEmpty }.joined(separator: "\n"))]
        }
        return []
    }

    static func splitFences(_ text: String) -> [Self] {
        guard !text.isEmpty else { return [] }
        guard text.contains("~~~") || text.contains("```") else { return [.text(text)] }
        var result: [Self] = []
        var lines: [String] = []
        var fence = ""
        var language = ""
        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            let marker = String(trimmed.prefix { $0 == trimmed.first })
            if fence.isEmpty && marker.count >= 3 && (marker.first == "`" || marker.first == "~") {
                let prose = lines.joined(separator: "\n")
                if !prose.isEmpty { result.append(.text(prose)) }
                lines = []
                fence = marker
                language = trimmed.dropFirst(marker.count).trimmingCharacters(in: .whitespaces)
            } else if !fence.isEmpty && marker == trimmed && marker.hasPrefix(fence) {
                result.append(.code(filename: language.isEmpty ? NSLocalizedString("代码", comment: "") : language, source: lines.joined(separator: "\n")))
                lines = []
                fence = ""
            } else { lines.append(line) }
        }
        if !fence.isEmpty { lines.insert(fence + language, at: 0) }
        if !lines.isEmpty { result.append(.text(lines.joined(separator: "\n"))) }
        return result
    }
}

extension Timeline {
    /// Only position media already present in this same message. Never fetch a prose URL.
    func displayBlocks(for message: ChatMessage) -> [ChatMessage.Block] {
        guard message.role == .assistant || message.role == .user else { return message.blocks }
        var media: [String: ChatMessage.Block] = [:]
        var paths: [String: String] = [:]
        for block in message.blocks {
            guard case let .media(id, _, _) = block, !id.isEmpty else { continue }
            media[id] = block
            paths[id] = attachments[id]?.path
        }
        guard !media.isEmpty else { return message.blocks }

        func match(_ reference: String) -> String? {
            var path = reference
            if path.hasPrefix("file://") { path = String(path.dropFirst(7)) }
            if path.contains("://") { return nil }
            path = path.removingPercentEncoding ?? path
            if path.hasPrefix("./") { path = String(path.dropFirst(2)) }
            guard !path.isEmpty else { return nil }
            let exact = paths.filter { $0.value == path }
            if exact.count == 1 { return exact.first?.key }
            guard !path.hasPrefix("/") else { return nil }
            let relative = paths.filter { $0.value.hasSuffix("/" + path) }
            return relative.count == 1 ? relative.first?.key : nil
        }

        var placed = Set<String>()
        var output: [ChatMessage.Block] = []
        for block in message.blocks {
            guard case let .text(source) = block else { output.append(block); continue }
            var text: [String] = []
            func flush() {
                let value = text.joined(separator: "\n").trimmingCharacters(in: .newlines)
                if !value.isEmpty { output.append(.text(value)) }
                text.removeAll(keepingCapacity: true)
            }
            for line in source.components(separatedBy: "\n") {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                var id: String?
                if message.role == .assistant, let link = trimmed.wholeMatch(of: /!\[[^\]]*\]\((.+)\)/) {
                    id = match(String(link.1))
                } else if message.role == .user && trimmed.hasPrefix("@.docklet/attachments/") {
                    id = match(String(trimmed.dropFirst()))
                }
                guard let id, let attachment = media[id] else { text.append(line); continue }
                if placed.insert(id).inserted { flush(); output.append(attachment) }
            }
            flush()
        }
        var seen = Set<String>()
        return output.filter {
            if case let .media(id, _, _) = $0, !id.isEmpty { return seen.insert(id).inserted }
            return true
        }
    }
}
