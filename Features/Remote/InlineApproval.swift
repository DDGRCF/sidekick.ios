import SwiftUI

struct InlineApproval: View {
    let chat: RemoteChat
    let item: Fields
    @Environment(\.verticalSizeClass) private var heightClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var contentHeight: CGFloat = 180
    @State private var collapsed = false
    @State private var showingFeedback = false
    @State private var feedback = ""

    private var id: String { item.string("request_id") }
    private var options: [Fields] { item.rows("approval_options") }
    private var previews: Set<String> { Set(options.map { $0.string("preview") }.filter { !$0.isEmpty }) }
    private var title: String { item.string("title").isEmpty ? NSLocalizedString("等待审批", comment: "") : item.string("title") }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            header
            if !collapsed {
                ScrollView {
                    details.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: min(contentHeight, heightClass == .compact ? 116 : 264))
                .padding(.bottom, 12)
            }
        }
        .padding(.horizontal, 12)
        .background(LinearGradient(colors: [SidekickStyle.approval.opacity(0.1), .clear],
                                   startPoint: .topLeading, endPoint: .bottom), in: shape)
        .background(SidekickStyle.surface, in: shape)
        .overlay {
            shape.strokeBorder(LinearGradient(colors: [SidekickStyle.approval.opacity(0.54), SidekickStyle.rule],
                                              startPoint: .topLeading, endPoint: .bottomTrailing))
                .allowsHitTesting(false)
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: collapsed)
    }

    private var header: some View {
        HStack(spacing: 2) {
            Button { collapsed.toggle() } label: {
                HStack(spacing: 11) {
                    AgentIcon(tool: chat.entry.tool, size: 23)
                        .frame(width: 38, height: 38)
                        .background(SidekickStyle.surface, in: .rect(cornerRadius: 12))
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "lock.shield.fill").font(.system(size: 13))
                                .foregroundStyle(SidekickStyle.approval)
                                .padding(2).background(SidekickStyle.surface, in: Circle()).offset(x: 4, y: 3)
                        }
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Text("权限请求").foregroundStyle(SidekickStyle.approval)
                            Text(verbatim: chat.entry.tool).foregroundStyle(.secondary).lineLimit(1)
                            if chat.requests.count > 1 { Text("1 / \(chat.requests.count)").monospacedDigit() }
                        }.font(.caption.weight(.semibold))
                        Text(verbatim: title).font(.subheadline.weight(.semibold))
                            .lineLimit(collapsed ? 1 : 2).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: collapsed ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
                .frame(minHeight: 48).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("pendingRequest")
            .accessibilityValue(collapsed ? NSLocalizedString("已收起", comment: "") : NSLocalizedString("已展开", comment: ""))
            if !collapsed {
                Button("补充反馈", systemImage: showingFeedback || !feedback.isEmpty ? "text.bubble.fill" : "text.bubble") {
                    showingFeedback.toggle()
                }
                .labelStyle(.iconOnly).buttonStyle(MessageButtonStyle())
                .accessibilityIdentifier("approvalFeedback")
            }
        }
        .padding(.vertical, 6)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 9) {
            if !item.string("detail").isEmpty {
                Text(verbatim: item.string("detail")).font(.footnote).foregroundStyle(.secondary)
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            if previews.count == 1, let shared = previews.first { ApprovalCommand(value: shared) }
            if !chat.entry.cwd.isEmpty {
                Label { Text(verbatim: chat.entry.cwd).lineLimit(1).truncationMode(.middle) }
                    icon: { Image(systemName: "folder") }
                    .font(.caption.monospaced()).foregroundStyle(.secondary)
                    .accessibilityLabel(String(format: NSLocalizedString("会话目录 %@", comment: ""), chat.entry.cwd))
            }
            if showingFeedback {
                TextField("补充反馈（可选）", text: $feedback, axis: .vertical)
                    .font(.callout).lineLimit(1...3).accessibilityIdentifier("approvalFeedbackField")
                    .padding(12).background(.primary.opacity(0.05), in: .rect(cornerRadius: 12))
            }
            if (2...3).contains(options.count), previews.count <= 1, !typeSize.isAccessibilitySize,
               options.allSatisfy({ $0.string("description").isEmpty }) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { decisions(compact: true) }
                    VStack(spacing: 8) { decisions(compact: false) }
                }
            } else {
                decisions(compact: false)
            }
            if item.flag("dismissible") {
                Button("取消此请求", role: .destructive) {
                    chat.reply(to: id, response: ["cancel": Fields()], confirmation: NSLocalizedString("已取消请求", comment: ""))
                }.disabled(chat.busy || !chat.canWrite).frame(minHeight: 44)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func decisions(compact: Bool) -> some View {
        ForEach(options.indices, id: \.self) { index in
            let option = options[index]
            let key = option.string("id")
            let label = option.string("label").isEmpty ? key : option.string("label")
            let once = ["once", "allow_once", "accept_once", "approve_once"].contains(key)
            let deny = ["deny", "reject", "decline"].contains(key)
            if previews.count > 1 && !option.string("preview").isEmpty {
                ApprovalCommand(value: option.string("preview"))
            }
            if !option.string("description").isEmpty {
                Text(verbatim: option.string("description")).font(.footnote).foregroundStyle(.secondary)
            }
            Button {
                chat.reply(to: id, response: ["approval": ["decision": key, "feedback": feedback]], confirmation: label)
            } label: {
                HStack(spacing: 5) {
                    if once || deny { Image(systemName: once ? "checkmark" : "xmark").font(.caption.bold()) }
                    Text(verbatim: label).fixedSize(horizontal: compact, vertical: true)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(once ? Color.white : deny ? Color.red : Color.primary)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background {
                    if once { SidekickStyle.action }
                    else { (deny ? Color.red : Color.primary).opacity(0.085) }
                }
                .clipShape(.rect(cornerRadius: 14))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(chat.busy || !chat.canWrite || key.isEmpty)
            .accessibilityIdentifier("approval-" + key)
        }
    }
}

private struct ApprovalCommand: View {
    let value: String
    @State private var expanded = false
    @State private var copied = false

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            Image(systemName: "terminal").foregroundStyle(.mint).frame(height: 44)
            Text(verbatim: value).font(.footnote.monospaced()).lineSpacing(3)
                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.vertical, 2)
            Button("展开预览", systemImage: "arrow.up.left.and.arrow.down.right") { expanded = true }
                .accessibilityIdentifier("expandApprovalCommand")
            Button(copied ? NSLocalizedString("已复制", comment: "") : NSLocalizedString("复制预览", comment: ""), systemImage: copied ? "checkmark" : "doc.on.doc") {
                UIPasteboard.general.string = value
                copied = true
            }
            .accessibilityIdentifier("copyApprovalCommand")
            .task(id: copied) {
                guard copied else { return }
                do { try await Task.sleep(for: .seconds(2)); copied = false } catch {}
            }
        }
        .labelStyle(.iconOnly).buttonStyle(MessageButtonStyle(size: 14))
        .padding(.leading, 12).padding(.trailing, 4).padding(.vertical, 3)
        .foregroundStyle(.white).background(SidekickStyle.editor, in: .rect(cornerRadius: 14))
        .sheet(isPresented: $expanded) {
            NavigationStack {
                ScrollView {
                    Text(verbatim: value).font(.body.monospaced()).lineSpacing(5).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding()
                }
                .navigationTitle("审批预览").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("完成") { expanded = false }.accessibilityIdentifier("closeApprovalCommand") }
            }
        }
    }
}
