import SwiftUI

struct ConversationSearch: View {
    @Binding var query: String
    @Binding var position: Int
    let count: Int
    let close: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 0) {
            TextField("搜索消息或代码", text: $query)
                .focused($focused)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .accessibilityIdentifier("messageQuery")
            if !query.isEmpty {
                Text(count == 0 ? NSLocalizedString("无匹配", comment: "") : "\(position + 1)/\(count)")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("messageCount")
            }
            Group {
                Button("较早的匹配", systemImage: "chevron.up") {
                    if count > 1 { position = (position + 1) % count }
                }
                Button("较新的匹配", systemImage: "chevron.down") {
                    if count > 1 { position = (position + count - 1) % count }
                }
            }
            .disabled(count < 2)
            Button("结束搜索", systemImage: "xmark.circle.fill", action: close)
                .accessibilityIdentifier("closeMessageSearch")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(MessageButtonStyle())
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
        .background(.bar)
        .onAppear { focused = true }
    }
}
