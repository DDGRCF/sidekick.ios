import SwiftUI

struct MessageActions: View {
    let message: ChatMessage
    let quote: () -> Void
    @State private var copiedAt: Int?

    var body: some View {
        HStack(spacing: 4) {
            Button(action: quote) {
                Label("引用", systemImage: "quote.opening")
            }
            .accessibilityIdentifier("quote-" + message.id)
            Button {
                UIPasteboard.general.string = message.markdown
                copiedAt = UIPasteboard.general.changeCount
            } label: {
                Label(copiedAt != nil ? "已复制" : "复制全文", systemImage: copiedAt != nil ? "checkmark" : "doc.on.doc")
            }
            .onReceive(NotificationCenter.default.publisher(for: UIPasteboard.changedNotification)) { _ in
                if let copiedAt, copiedAt != UIPasteboard.general.changeCount { self.copiedAt = nil }
            }
            ShareLink(item: message.markdown) {
                Label("分享消息", systemImage: "square.and.arrow.up")
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(MessageButtonStyle())
        .foregroundStyle(.secondary)
        .font(.subheadline)
    }
}

struct MessageButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}
