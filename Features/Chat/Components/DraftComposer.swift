import SwiftUI

struct DraftComposer: View {
    @AppStorage private var draft: String
    private let editing: FocusState<Bool>.Binding
    private let quote: ChatMessage?
    private let removeQuote: () -> Void
    private let jump: () -> Void
    @State private var confirmClear = false

    init(session: DemoSession, editing: FocusState<Bool>.Binding, quote: ChatMessage?,
         removeQuote: @escaping () -> Void, jump: @escaping () -> Void) {
        self.editing = editing
        self.quote = quote
        self.removeQuote = removeQuote
        self.jump = jump
        _draft = AppStorage(wrappedValue: "", session.draftKey)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let quote {
                HStack(spacing: 8) {
                    Button(action: jump) {
                        Label(quote.preview, systemImage: "quote.opening")
                            .font(.subheadline)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .accessibilityIdentifier("jumpToQuote")
                    Button("取消引用", systemImage: "xmark.circle.fill", action: removeQuote)
                        .labelStyle(.iconOnly)
                        .buttonStyle(MessageButtonStyle())
                        .accessibilityIdentifier("removeQuote")
                }
                .padding(.leading, 12)
            }
            HStack(spacing: 8) {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(SidekickStyle.accent)
                TextField("写下草稿", text: $draft, prompt: Text("写下草稿").foregroundColor(.secondary), axis: .vertical)
                    .focused(editing)
                    .lineLimit(1...5)
                    .accessibilityIdentifier("draft")
                if editing.wrappedValue {
                    Button("完成") { editing.wrappedValue = false }
                        .font(.subheadline.weight(.semibold))
                        .frame(minWidth: 44, minHeight: 44)
                } else if !draft.isEmpty || quote != nil {
                    Menu {
                        Button("复制草稿", systemImage: "doc.on.doc") {
                            UIPasteboard.general.string = quote?.quoting(in: draft) ?? draft
                        }
                        Button("清空草稿", systemImage: "trash", role: .destructive) {
                            confirmClear = true
                        }
                    } label: {
                        Image(systemName: "ellipsis").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("草稿操作")
                }
            }
            .frame(minHeight: 56)
            .padding(.horizontal, 16)
            .modifier(ComposerSurface(focused: editing.wrappedValue))
            Text(draft.isEmpty ? NSLocalizedString("离线草稿 · 不会发送", comment: "") : NSLocalizedString("已保存在本机 · 不会发送", comment: ""))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        }
        .confirmationDialog("清空这段会话的草稿？", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("清空草稿", role: .destructive) {
                draft = ""
                removeQuote()
            }
            Button("取消", role: .cancel) {}
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: SidekickStyle.readingWidth)
        .frame(maxWidth: .infinity)
        .background(SidekickStyle.paper)
    }
}
