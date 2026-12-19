import SwiftUI

struct UsageSections: View {
    let options: SessionOptions
    let quota: Fields

    var body: some View {
        let windows = QuotaWindow.windows(quota)
        Section("账号额度") {
            if !quota.string("plan").isEmpty { LabeledContent("套餐", value: quota.string("plan")) }
            if !quota.string("summary").isEmpty { Text(verbatim: quota.string("summary")) }
            if windows.isEmpty && quota.string("summary").isEmpty {
                Text("当前工具尚未提供额度数据").foregroundStyle(.secondary)
            }
            ForEach(windows.indices, id: \.self) { index in
                let item = windows[index]
                VStack(alignment: .leading, spacing: 8) {
                    LabeledContent(item.label, value: "剩余 \(100 - item.used)%")
                    ProgressView(value: Double(100 - item.used), total: 100).accessibilityHidden(true)
                    if let reset = item.reset {
                        Text("\(reset.formatted(date: .abbreviated, time: .shortened)) 重置")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }.padding(.vertical, 4)
            }
            let time = quota.number("updated_unix_ms")
            if time > 0 {
                let date = Date(timeIntervalSince1970: Double(time) / 1000)
                Text("更新于 \(date.formatted(date: .abbreviated, time: .shortened))")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }

        let usage = options.config.object("context_usage")
        if !usage.isEmpty {
            Section("会话用量") {
                if let percent = options.contextPercent {
                    LabeledContent("上下文已用", value: "\(percent)%")
                }
                if usage.number("max_tokens") > 0 {
                    LabeledContent("上下文 Token", value: "\(usage.number("used_tokens").formatted()) / \(usage.number("max_tokens").formatted())")
                }
                tokens(usage, "input_tokens", "累计输入")
                tokens(usage, "output_tokens", "累计输出")
                tokens(usage, "cache_read_tokens", "缓存读取")
                tokens(usage, "cache_write_tokens", "缓存写入")
                if usage.flag("has_cost") {
                    let cost = usage["cost_usd"] as? Double ?? 0
                    LabeledContent("累计费用", value: cost.formatted(.currency(code: "USD").precision(.fractionLength(2...6))))
                }
            }
        }
    }

    @ViewBuilder private func tokens(_ usage: Fields, _ key: String, _ name: String) -> some View {
        if usage.number(key) > 0 { LabeledContent(name, value: usage.number(key).formatted()) }
    }
}
