import SwiftUI

struct DraftComposer: View {
    @AppStorage private var draft: String
    @FocusState private var editing: Bool
    @State private var confirmClear = false

    init(session: DemoSession) {
        _draft = AppStorage(wrappedValue: "", session.draftKey)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "square.and.pencil")
                    .foregroundStyle(SidekickStyle.accent)
                TextField("写下草稿", text: $draft, prompt: Text("写下草稿").foregroundColor(.secondary), axis: .vertical)
                    .focused($editing)
                    .lineLimit(1...5)
                    .accessibilityIdentifier("draft")
                if editing {
                    Button("完成") { editing = false }
                        .font(.subheadline.weight(.semibold))
                        .frame(minWidth: 44, minHeight: 44)
                } else if !draft.isEmpty {
                    Menu {
                        Button("复制草稿", systemImage: "doc.on.doc") {
                            UIPasteboard.general.string = draft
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
            .frame(minHeight: 48)
            .padding(.horizontal, 16)
            .glassEffect(.regular, in: .rect(cornerRadius: 24))
            Text(draft.isEmpty ? "本地演示 · 草稿不会发送" : "已保存在本机 · 不会发送")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        }
        .confirmationDialog("清空这段会话的草稿？", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("清空草稿", role: .destructive) { draft = "" }
            Button("取消", role: .cancel) {}
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: SidekickStyle.readingWidth)
        .frame(maxWidth: .infinity)
        .background(SidekickStyle.paper)
    }
}
