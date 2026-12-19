import Foundation

struct ConversationSummary: Codable, Sendable {
    let title: String
    let progress: String
    let status: String
    let files: [String]
    let covered: Int
    let anchor: String
    let updated: Date
    let generated: Bool
    let awaitingReply: Bool?

    var markdown: String {
        var sections = ["### 主题\n" + title, "### " + (generated ? "已完成进展" : "最近请求") + "\n" + progress]
        if !status.isEmpty { sections.append("### " + (generated ? "当前状态" : "最近回复") + "\n" + status) }
        if !files.isEmpty { sections.append("### 提及文件\n" + files.map { "- " + $0 }.joined(separator: "\n")) }
        return sections.joined(separator: "\n\n")
    }

    func pendingCount(in messages: [ChatMessage]) -> Int {
        var count = 0
        for index in messages.indices.reversed() {
            guard SummaryInput.sequence(messages[index], index: index) > covered else { break }
            count += 1
        }
        return count
    }

    var text: String { [title, progress, status].joined(separator: "\n") }
}

/// Use only committed prose. Never include draft, thinking or tool payloads.
struct SummaryInput: Sendable {
    let prompt: String
    let request: String
    let reply: String
    let files: [String]
    let covered: Int
    let anchor: String
    let incremental: Bool

    static func sequence(_ message: ChatMessage, index: Int) -> Int {
        if let slash = message.id.firstIndex(of: "/"), let value = Int(message.id[..<slash]) { return value }
        return index + 1
    }

    private static func clean(_ text: String, user: Bool) -> String {
        let lines = text.prefix(1800).split(separator: "\n").compactMap { raw -> String? in
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty, ![">", "$ ", "~~~", "at ", "Traceback", "INFO ", "DEBUG ",
                "WARN ", "ERROR ", "[INFO", "[DEBUG", "[ERROR", "diff --git", "@@"].contains(where: line.hasPrefix)
            else { return nil }
            if user {
                if line.contains("sidekick_answer_v1") || line.hasPrefix("@.sidekick/attachments/") { return nil }
                if line.firstMatch(of: /^\[?\d{4}-\d\d-\d\d[T ]\d\d:\d\d/) != nil { return nil }
                if line.firstMatch(of: /^(?:File ".+", line \d+|#\d+\s+0x|Caused by:)/) != nil { return nil }
                if (line.contains("/") || line.contains("\\")) && !line.contains(where: \.isWhitespace),
                   line.hasPrefix("/") || line.hasPrefix("./") || line.hasPrefix("~/") || line.allSatisfy(\.isASCII) {
                    return nil
                }
                let phrase = line.lowercased().trimmingCharacters(in: .punctuationCharacters.union(.whitespaces))
                if phrase.wholeMatch(of: /(?:嗯+|好[的啊吧]?|对的?|是的?|行|可以[的了]?|没问题|确认|收到|谢谢|继续(?:吧|执行|处理)?|开始吧?|ok(?:ay)?|yes|thanks|go on|continue)/) != nil { return nil }
            }
            return line
        }
        let prose = lines.joined(separator: " ")
        if prose.count <= 420 { return prose }
        return String(prose.prefix(280)) + "…" + String(prose.suffix(139))
    }

    static func prepare(_ messages: [ChatMessage], prior: ConversationSummary?, automatic: Bool) -> Self? {
        guard let last = messages.last else { return nil }
        let latest = sequence(last, index: messages.count - 1)
        let recent = messages.indices.suffix(96)
        let prior = prior.flatMap { summary -> ConversationSummary? in
            guard summary.covered <= latest else { return nil }
            if let index = recent.first(where: { sequence(messages[$0], index: $0) == summary.covered }),
               messages[index].id != summary.anchor { return nil }
            return summary
        }
        let boundary = prior?.covered ?? 0
        guard latest > boundary else { return nil }
        var rows: [(seq: Int, user: Bool, text: String)] = []
        var files: [String] = []
        for index in recent {
            let message = messages[index]
            let seq = sequence(message, index: index)
            guard seq > boundary, message.role == .user || message.role == .assistant else { continue }
            var text = ""
            for block in message.blocks.prefix(24) {
                switch block {
                case .text(let part):
                    if text.utf8.count < 1800 { text += String(part.prefix(1800)) + "\n" }
                case .code(let name, _), .media(_, let name, _):
                    let file = (String(name.prefix(160)) as NSString).lastPathComponent
                    if files.count < 10, file.contains("."), !files.contains(file) { files.append(file) }
                case .detail: break
                }
            }
            let user = message.role == .user
            let cleaned = clean(text, user: user)
            if !cleaned.isEmpty {
                rows.append((seq, user, cleaned))
                if files.count < 10 {
                    for match in cleaned.matches(of: /[\w.-]{1,90}\.(?:swift|kt|rs|lua|js|ts|py|md|json|yml|toml|java|cpp|css|html)\b/) {
                        let file = String(match.output)
                        if !files.contains(file) { files.append(file) }
                        if files.count == 10 { break }
                    }
                }
            }
        }
        let question = rows.last { $0.user }
        let answer = rows.last { !$0.user && $0.seq > (question?.seq ?? boundary) }
        if automatic && (answer == nil || (question == nil && prior?.awaitingReply != true)) { return nil }
        guard let request = question?.text ?? prior.map({ $0.generated ? $0.title : $0.progress }),
              question != nil || answer != nil else { return nil }

        var prompt = prior.map { "已有概要\n" + String($0.text.prefix(500)) + "\n新增记录\n" } ?? "对话记录\n"
        var room = 1800 - prompt.count
        var picked: [Int: String] = [:]
        for row in [question, answer].compactMap({ $0 }) + rows.reversed() {
            guard room > 20, picked[row.seq] == nil else { continue }
            let line = (row.user ? "用户 " : "助手 ") + String(row.text.prefix(room - 5)) + "\n"
            picked[row.seq] = line
            room -= line.count
        }
        for key in picked.keys.sorted() { prompt += picked[key] ?? "" }
        for file in prior?.files ?? [] where !files.contains(file) { files.append(file) }
        return Self(prompt: prompt, request: request, reply: answer?.text ?? "",
                    files: Array(files.prefix(10)), covered: latest, anchor: last.id, incremental: prior != nil)
    }

    func result(title: String = "", progress: String = "", status: String = "") -> ConversationSummary {
        let proposed = title.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        let evidence = (request + reply).lowercased()
        let chars = Array(proposed.lowercased().prefix(18))
        let grounded = chars.count >= 4 && chars.indices.dropFirst().contains {
            evidence.contains(String(chars[($0 - 1)...$0]))
        }
        let inferred = !progress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let topic = inferred && grounded ? proposed : request
        return ConversationSummary(title: String(topic.prefix(18)),
            progress: inferred ? String(progress.prefix(700)) : request,
            status: inferred ? String(status.prefix(500)) : reply,
            files: files, covered: covered, anchor: anchor, updated: Date(), generated: inferred, awaitingReply: reply.isEmpty)
    }
}
