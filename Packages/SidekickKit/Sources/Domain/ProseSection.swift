import Foundation

enum ProseSection: Equatable {
    case paragraph(String)
    case heading(Int, String)
    case quote(String)
    case listItem(String, String)
    case task(Bool, String)
    case table([[String]])
    case rule

    static func parse(_ source: String) -> [Self] {
        let lines = source.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var sections: [Self] = []
        var prose: [String] = []
        func flush() {
            if !prose.isEmpty {
                sections.append(.paragraph(prose.joined(separator: "\n")))
                prose.removeAll(keepingCapacity: true)
            }
        }
        var index = 0
        while index < lines.count {
            let raw = lines[index]
            let line = raw.trimmingCharacters(in: .whitespaces)
            index += 1
            if line.isEmpty { flush(); continue }
            if line.contains("|"), index < lines.count, lines[index].contains("|") {
                let first = cells(line)
                let separator = cells(lines[index])
                if first.count >= 2, first.count <= 16, first.count == separator.count,
                   separator.allSatisfy({ $0.wholeMatch(of: /:?-{3,}:?/) != nil }) {
                    flush()
                    var rows = [first]
                    index += 1
                    while index < lines.count && lines[index].contains("|") {
                        let row = cells(lines[index])
                        guard row.count == first.count else { break }
                        rows.append(row)
                        index += 1
                    }
                    sections.append(.table(rows))
                    continue
                }
            }
            if let match = line.wholeMatch(of: /(#{1,6})\s+(.+)/) {
                flush()
                sections.append(.heading(match.1.count, String(match.2)))
            } else if line == "---" || line == "***" {
                flush()
                sections.append(.rule)
            } else if line.hasPrefix("> ") {
                flush()
                var quote = [String(line.dropFirst(2))]
                while index < lines.count && lines[index].hasPrefix("> ") {
                    quote.append(String(lines[index].dropFirst(2)))
                    index += 1
                }
                sections.append(.quote(quote.joined(separator: "\n")))
            } else if let match = line.wholeMatch(of: /[-*+] \[([ xX])\] (.+)/) {
                flush()
                sections.append(.task(match.1 != " ", String(match.2)))
            } else if let match = line.wholeMatch(of: /([-*+]|\d{1,9}[.)])\s+(.+)/) {
                flush()
                sections.append(.listItem(match.1.count == 1 ? "•" : String(match.1), String(match.2)))
            } else { prose.append(raw) }
        }
        flush()
        return sections
    }

    private static func cells(_ row: String) -> [String] {
        var value = row.trimmingCharacters(in: .whitespaces)
        if value.first == "|" { value.removeFirst() }
        if value.last == "|" && !value.hasSuffix("\\|") { value.removeLast() }
        var result: [String] = []
        var cell = ""
        for char in value {
            if char == "|" && cell.last == "\\" {
                cell.removeLast()
                cell.append(char)
            } else if char == "|" {
                result.append(cell.trimmingCharacters(in: .whitespaces))
                cell = ""
            } else { cell.append(char) }
        }
        result.append(cell.trimmingCharacters(in: .whitespaces))
        return result
    }
}
