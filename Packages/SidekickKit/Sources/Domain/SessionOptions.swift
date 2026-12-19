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
