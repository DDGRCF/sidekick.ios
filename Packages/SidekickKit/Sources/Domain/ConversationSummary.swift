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
                let phrase = line.lowercased().trimmingCharacters(in: .punctuationCharacters)
                if ["嗯", "好", "好的", "对", "是", "行", "可以", "确认", "收到", "谢谢", "继续", "继续吧",
                    "开始", "开始吧", "ok", "yes", "thanks", "go on", "continue"].contains(phrase) { return nil }
            }
            return line
        }
        return String(lines.joined(separator: " ").prefix(420))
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
                    if file.contains("."), !files.contains(file) { files.append(file) }
                case .detail: break
                }
            }
            let user = message.role == .user
            let cleaned = clean(text, user: user)
            if !cleaned.isEmpty { rows.append((seq, user, cleaned)) }
        }
        guard let question = rows.last(where: { $0.user }) else { return nil }
        let answer = rows.last { !$0.user && $0.seq > question.seq }
        if automatic && answer == nil { return nil }

        var prompt = prior.map { "已有概要\n" + String($0.text.prefix(500)) + "\n新增记录\n" } ?? "对话记录\n"
        var room = 1800 - prompt.count
        var picked: [Int: String] = [:]
        for row in [question] + [answer].compactMap({ $0 }) + rows.reversed() {
            guard room > 20, picked[row.seq] == nil else { continue }
            let line = (row.user ? "用户 " : "助手 ") + String(row.text.prefix(room - 5)) + "\n"
            picked[row.seq] = line
            room -= line.count
        }
        for key in picked.keys.sorted() { prompt += picked[key] ?? "" }
        for file in prior?.files ?? [] where !files.contains(file) { files.append(file) }
        return Self(prompt: prompt, request: question.text, reply: answer?.text ?? "",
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
            files: files, covered: covered, anchor: anchor, updated: Date(), generated: inferred)
    }
}
