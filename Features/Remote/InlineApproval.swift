import SwiftUI

/// Keeps the decision and its command in the same surface as the active draft.
struct InlineApproval: View {
    let chat: RemoteChat
    let item: Fields
    @Environment(\.verticalSizeClass) private var heightClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var contentHeight: CGFloat = 136
    @State private var collapsed = false
    @State private var showingFeedback = false
    @State private var feedback = ""

    private var id: String { item.string("request_id") }
    private var options: [Fields] { item.rows("approval_options") }
    private var previews: Set<String> { Set(options.map { $0.string("preview") }.filter { !$0.isEmpty }) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Button { collapsed.toggle() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "hand.raised.fill").foregroundStyle(.orange)
                        Text(item.string("title").isEmpty ? "等待审批" : item.string("title"))
                            .font(.subheadline.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading)
                        if chat.requests.count > 1 { Text("1 / \(chat.requests.count)").font(.caption.monospacedDigit()) }
                        Spacer(minLength: 0)
                        Image(systemName: collapsed ? "chevron.up" : "chevron.down")
                            .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("pendingRequest")
                .accessibilityValue(collapsed ? "已收起" : "已展开")
                if !collapsed {
                    Button("补充反馈", systemImage: showingFeedback || !feedback.isEmpty ? "text.bubble.fill" : "text.bubble") {
                        showingFeedback.toggle()
                    }
                    .labelStyle(.iconOnly).buttonStyle(MessageButtonStyle())
                }
            }
            if !collapsed {
                ScrollView {
                    details.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: min(contentHeight, heightClass == .compact ? 112 : 228))
                .padding(.bottom, 12)
            }
        }
        .padding(.horizontal, 12)
        .background(SidekickStyle.surface, in: .rect(cornerRadius: 18))
        .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(Color.orange.opacity(0.33)) }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !item.string("detail").isEmpty {
                Text(verbatim: item.string("detail")).font(.footnote).foregroundStyle(.secondary)
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            if previews.count == 1, let shared = previews.first { command(shared) }
            if showingFeedback {
                TextField("补充反馈（可选）", text: $feedback, axis: .vertical)
                    .font(.callout).lineLimit(1...3)
                    .padding(12).background(.primary.opacity(0.05), in: .rect(cornerRadius: 12))
            }
            if options.count == 2 && previews.count <= 1 && !typeSize.isAccessibilitySize
                && options.allSatisfy({ $0.string("description").isEmpty }) {
                HStack(spacing: 8) { decisions }
            } else {
                decisions
            }
            if item.flag("dismissible") {
                Button("取消此请求", role: .destructive) {
                    chat.reply(to: id, response: ["cancel": Fields()])
                }.disabled(chat.busy).frame(minHeight: 44)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var decisions: some View {
        ForEach(options.indices, id: \.self) { index in
            let option = options[index]
            let key = option.string("id")
            if previews.count > 1 && !option.string("preview").isEmpty { command(option.string("preview")) }
            if !option.string("description").isEmpty {
                Text(verbatim: option.string("description")).font(.footnote).foregroundStyle(.secondary)
            }
            Button {
                chat.reply(to: id, response: ["approval": ["decision": key, "feedback": feedback]])
            } label: {
                Text(option.string("label").isEmpty ? key : option.string("label"))
                    .font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                    .foregroundStyle(key == "deny" ? Color.red : SidekickStyle.accent)
                    .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 44)
                    .background(key == "deny" ? Color.red.opacity(0.08) : SidekickStyle.prompt,
                                in: .rect(cornerRadius: 12))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(chat.busy || !chat.canWrite || key.isEmpty)
            .accessibilityIdentifier("approval-" + key)
        }
    }

    private func command(_ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.mint)
            Text(verbatim: value).font(.footnote.monospaced()).lineSpacing(3)
                .foregroundStyle(.white).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12).background(SidekickStyle.editor, in: .rect(cornerRadius: 12))
    }
}
