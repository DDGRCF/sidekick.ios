import Foundation

struct ComposerToken: Equatable {
    let command: Bool
    let query: String
    let prefix: String

    init?(_ draft: String) {
        guard let end = draft.last, !end.isWhitespace else { return nil }
        let start = draft.lastIndex(where: \.isWhitespace).map { draft.index(after: $0) } ?? draft.startIndex
        let marker = draft[start]
        guard marker == "@" || (start == draft.startIndex && marker == "/") else { return nil }
        let suffix = draft[draft.index(after: start)...]
        guard suffix.count <= 128, marker != "/" || !suffix.contains("/") else { return nil }
        command = marker == "/"
        query = String(suffix)
        prefix = String(draft[..<start])
    }

    func inserting(_ value: String) -> String {
        if command { return (value.hasPrefix("/") ? value : "/" + value) + " " }
        return prefix + "@" + value + " "
    }
}
