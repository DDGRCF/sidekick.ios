import SwiftUI

struct UsageSections: View {
    let options: SessionOptions
    let quota: Fields

    var body: some View {
        let windows = QuotaWindow.windows(quota)
        Section {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("剩余额度").font(.subheadline.weight(.semibold))
                    Spacer()
                    if !quota.string("plan").isEmpty {
                        Text(verbatim: quota.string("plan")).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    }
                }
                if !quota.string("summary").isEmpty { Text(verbatim: quota.string("summary")) }
                if windows.isEmpty && quota.string("summary").isEmpty {
                    Text("当前工具尚未提供额度数据").font(.footnote).foregroundStyle(.secondary)
                }
                if !windows.isEmpty {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 12, alignment: .leading)],
                              alignment: .leading, spacing: 16) {
                        ForEach(windows.indices, id: \.self) { index in
                            QuotaMeter(window: windows[index])
                        }
                    }
                }
            }.padding(.vertical, 6)
            let time = quota.number("updated_unix_ms")
            if time > 0 {
                let date = Date(timeIntervalSince1970: Double(time) / 1000)
                Text(String(format: NSLocalizedString("更新于 %1$@", comment: ""), "\(date.formatted(date: .abbreviated, time: .shortened))"))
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
                tokens(usage, "input_tokens", NSLocalizedString("累计输入", comment: ""))
                tokens(usage, "output_tokens", NSLocalizedString("累计输出", comment: ""))
                tokens(usage, "cache_read_tokens", NSLocalizedString("缓存读取", comment: ""))
                tokens(usage, "cache_write_tokens", NSLocalizedString("缓存写入", comment: ""))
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

private struct QuotaMeter: View {
    let window: QuotaWindow

    var body: some View {
        let remaining = 100 - window.used
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().stroke(Color.secondary.opacity(0.16), lineWidth: 4)
                    Circle().trim(from: 0, to: CGFloat(remaining) / 100)
                        .stroke(AngularGradient(colors: remaining <= 10 ? [.orange, .red] : [.cyan, .blue, .indigo, .purple],
                                                center: .center), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }.frame(width: 34, height: 34).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: window.label).font(.caption).foregroundStyle(.secondary)
                    Text("\(remaining)%").font(.system(.title3, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                }
            }
            if let reset = window.reset {
                Text(String(format: NSLocalizedString("%1$@ 重置", comment: ""), "\(reset.formatted(date: .abbreviated, time: .shortened))"))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.accessibilityElement(children: .combine)
    }
}
