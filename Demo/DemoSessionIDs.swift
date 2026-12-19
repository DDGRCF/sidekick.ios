// Demo identifiers are fixed, comma-free slugs. A single ID from 0.3 remains valid.
struct DemoSessionIDs: RawRepresentable, Equatable {
    private var ids: Set<String>

    init(rawValue: String = "") {
        ids = Set(rawValue.split(separator: ",").map(String.init))
    }

    var rawValue: String { ids.sorted().joined(separator: ",") }

    func contains(_ id: String) -> Bool { ids.contains(id) }

    mutating func toggle(_ id: String) {
        if ids.remove(id) == nil { ids.insert(id) }
    }
}
