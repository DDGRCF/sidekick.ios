import Foundation

struct SessionOptions {
    let config: Fields

    var models: [Fields] {
        config.rows("available_models").filter { !$0.string("id").isEmpty }
    }

    func selected(_ model: Fields) -> Bool {
        let id = config.string("model")
        if models.contains(where: { $0.string("id") == id }) { return id == model.string("id") }
        return model.flag("current")
    }

    var levels: [String] {
        let advertised = config["available_thinking_levels"] as? [String] ?? []
        let perModel = models.first(where: selected)?["thinking_levels"] as? [String] ?? []
        var seen = Set<String>()
        return (advertised.isEmpty ? perModel : advertised).filter { !$0.isEmpty && seen.insert($0).inserted }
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
        reset = time > 0 ? Date(timeIntervalSince1970: Double(time)) : nil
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

    /// Preserve the grab point inside the thumb. A tap elsewhere jumps directly to that position.
    func dragPosition(selected: String, start: Double, location: Double, width: Double, height: Double) -> Double {
        let travel = max(1, width - height)
        let radius = height / 2
        var offset = 0.0
        if let initial = position(of: selected) {
            let distance = start - (radius + initial * travel)
            if abs(distance) <= radius * 0.84 { offset = distance }
        }
        return min(1, max(0, (location - radius - offset) / travel))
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
