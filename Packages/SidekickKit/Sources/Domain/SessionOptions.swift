import Foundation

struct SessionOptions {
    let config: Fields

    var models: [Fields] {
        config.rows("available_models").filter { !$0.string("id").isEmpty }
    }

    func selected(_ model: Fields) -> Bool {
        let id = config.string("model")
        return id.isEmpty ? model.flag("current") : id == model.string("id")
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
        let model = models.first(where: selected)
        let perModel = model?["thinking_levels"] as? [String] ?? []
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
        label = !name.isEmpty ? name : (minutes > 0 ? "\(minutes) 分钟" : "额度")
        let time = fields.number("resets_at_unix_sec")
        reset = (1...253402300799).contains(time) ? Date(timeIntervalSince1970: Double(time)) : nil
    }

    /// In mixed accounts a Gemini reset does not apply to Claude or GPT.
    static func current(_ quota: Fields, model: String) -> [QuotaWindow] {
        let all = windows(quota)
        let family: String
        let name = model.lowercased()
        if name.contains("gemini") { family = "gemini " }
        else if name.contains("claude") || name.contains("gpt") { family = "claude/gpt " }
        else { return all }
        let grouped = all.contains {
            let label = $0.label.lowercased()
            return label.hasPrefix("gemini ") || label.hasPrefix("claude/gpt ")
        }
        return grouped ? all.filter { $0.label.lowercased().hasPrefix(family) } : all
    }

    static func windows(_ quota: Fields) -> [QuotaWindow] {
        quota.rows("windows").compactMap(QuotaWindow.init)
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
        case "none", "off", "disabled": "关闭"
        case "minimal", "min": "极低"
        case "low": "轻量"
        case "medium", "normal": "均衡"
        case "high": "深入"
        case "xhigh", "very_high", "extra_high": "极高"
        case "max", "maximum": "最高"
        case "auto": "自动"
        case "default": "默认"
        case "": "未指定"
        default: value
        }
    }
}
