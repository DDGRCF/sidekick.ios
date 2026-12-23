import Foundation

struct SessionOptions {
    let config: Fields
    let models: [Fields]
    let modelID: String
    let currentModel: Fields

    init(config: Fields) {
        self.config = config
        let available = config.rows("available_models").filter {
            !$0.string("id").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        models = available
        // The session's explicit model ID overrides stale flags. Multiple current flags are ambiguous.
        let reported = config.string("model")
        if reported.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let flagged = available.filter { $0.flag("current") }
            let current: Fields = flagged.count == 1 ? flagged[0] : [:]
            currentModel = current
            modelID = current.string("id")
        } else {
            modelID = reported
            currentModel = available.first { $0.string("id") == reported } ?? [:]
        }
    }

    var modelTitle: String {
        let name = currentModel.string("name").trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { return name }
        return modelID.isEmpty ? NSLocalizedString("选择模型", comment: "") : modelID
    }

    func selected(_ model: Fields) -> Bool {
        !modelID.isEmpty && modelID == model.string("id")
    }

    func matchingModels(_ query: String) -> [Fields] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let catalog = models
        var matches: [(rank: Int, other: Int, index: Int)] = []
        for (index, model) in catalog.enumerated() {
            let name = model.string("name").lowercased()
            let id = model.string("id").lowercased()
            let provider = model.string("provider").lowercased()
            let rank: Int
            if term.isEmpty || name == term || id == term { rank = 0 }
            else if name.hasPrefix(term) || id.hasPrefix(term) { rank = 1 }
            else if provider.hasPrefix(term) { rank = 2 }
            else if name.contains(term) || id.contains(term) || provider.contains(term) { rank = 3 }
            else { continue }
            matches.append((rank, selected(model) ? 0 : 1, index))
        }
        matches.sort { $0 < $1 }
        return matches.map { catalog[$0.index] }
    }

    var levels: [String] {
        let advertised = config["available_thinking_levels"] as? [String] ?? []
        let perModel = currentModel["thinking_levels"] as? [String] ?? []
        var seen = Set<String>()
        return (perModel.isEmpty ? advertised : perModel).filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    var contextPercent: Int? {
        guard let usage = config["context_usage"] as? Fields, !usage.isEmpty else { return nil }
        let percent = usage.number("percent")
        return (0...100).contains(percent) ? percent : nil
    }

    func quota(cached: Fields) -> Fields {
        let current = config.object("quota")
        if current.isEmpty || cached.number("updated_unix_ms") > current.number("updated_unix_ms") {
            return cached
        }
        return current
    }
}

struct QuotaWindow {
    let label: String
    let used: Int
    let reset: Date?

    init?(_ fields: Fields) {
        let value = fields.number("used_percent")
        guard (0...100).contains(value), !fields.isEmpty else { return nil }
        used = value
        let minutes = fields.number("window_minutes")
        let name = fields.string("label")
        label = !name.isEmpty ? name : (minutes > 0 ? String(format: NSLocalizedString("%1$@ 分钟", comment: ""), "\(minutes)") : NSLocalizedString("额度", comment: ""))
        let time = fields.number("resets_at_unix_sec")
        reset = (1...253402300799).contains(time) ? Date(timeIntervalSince1970: Double(time)) : nil
    }

    private static func family(_ name: String) -> String? {
        let name = name.lowercased()
        if name.contains("gemini") { return "gemini " }
        if name.contains("claude") || name.contains("gpt") { return "claude/gpt " }
        return nil
    }

    /// In mixed accounts a Gemini reset does not apply to Claude or GPT.
    static func current(_ quota: Fields, model: String, name: String = "") -> [QuotaWindow] {
        let all = windows(quota)
        let grouped = all.contains {
            let label = $0.label.lowercased()
            return label.hasPrefix("gemini ") || label.hasPrefix("claude/gpt ")
        }
        guard grouped else { return all }
        guard let bucket = family(model) ?? family(name) else { return [] }
        return all.filter { $0.label.lowercased().hasPrefix(bucket) }
    }

    private var groupOrder: Int {
        let lower = label.lowercased()
        if lower.hasPrefix("gemini ") { return 0 }
        if lower.hasPrefix("claude/gpt ") { return 1 }
        return 2
    }

    static func windows(_ quota: Fields) -> [QuotaWindow] {
        quota.rows("windows").compactMap(QuotaWindow.init).sorted { $0.groupOrder < $1.groupOrder }
    }
}

/// The provider defines the order and wire values. Only the presentation is localized.
struct ReasoningScale: Equatable {
    let levels: [String]

    func position(of value: String) -> Double? {
        guard let index = levels.firstIndex(of: value) else { return nil }
        return Double(index) / Double(max(1, levels.count - 1))
    }

    func value(at fraction: Double) -> String? {
        guard fraction.isFinite, !levels.isEmpty else { return nil }
        let index = Int((min(1, max(0, fraction)) * Double(levels.count - 1)).rounded())
        return levels[index]
    }

    static let thumbWidth = 16.0
    static let inset = 10.0 + thumbWidth / 2

    static func isOff(_ value: String) -> Bool {
        ["", "off", "none", "disabled"].contains(value.lowercased())
    }

    /// Match Android's spectrum using active levels only. Off always uses neutral grey.
    func colorPosition(of value: String) -> Double? {
        guard !Self.isOff(value) else { return nil }
        let active = levels.filter { !Self.isOff($0) }
        guard active.count > 1 else { return 0.5 }
        return ReasoningScale(levels: active).position(of: value) ?? 0.5
    }

    /// Preserve the grab point inside the thumb. A tap elsewhere jumps directly to that position.
    func dragPosition(selected: String, start: Double, location: Double, width: Double) -> Double {
        let travel = max(1, width - 2 * Self.inset)
        var offset = 0.0
        if let initial = position(of: selected) {
            let distance = start - (Self.inset + initial * travel)
            if abs(distance) <= Self.thumbWidth / 2 { offset = distance }
        }
        return min(1, max(0, (location - Self.inset - offset) / travel))
    }

    func adjacent(to value: String, step: Int) -> String? {
        guard let index = levels.firstIndex(of: value) else { return levels.first }
        guard levels.indices.contains(index + step) else { return nil }
        return levels[index + step]
    }

    static func label(_ value: String) -> String {
        switch value.lowercased() {
        case "none", "off", "disabled": NSLocalizedString("关闭推理", value: "关闭", comment: "Reasoning effort")
        case "minimal", "min": NSLocalizedString("极低", comment: "")
        case "low": NSLocalizedString("轻量", comment: "")
        case "medium", "normal": NSLocalizedString("均衡", comment: "")
        case "high": NSLocalizedString("深入", comment: "")
        case "xhigh", "very_high", "extra_high": NSLocalizedString("极高", comment: "")
        case "max", "maximum": NSLocalizedString("最高", comment: "")
        case "auto": NSLocalizedString("自动", comment: "")
        case "default": NSLocalizedString("默认", comment: "")
        case "": NSLocalizedString("未指定", comment: "")
        default: value
        }
    }
}
