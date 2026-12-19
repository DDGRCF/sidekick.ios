import SwiftUI

struct MessageActions: View {
    let message: ChatMessage
    let quote: () -> Void

    var body: some View {
        Button("引用", systemImage: "arrowshape.turn.up.left", action: quote)
            .labelStyle(.iconOnly)
            .buttonStyle(MessageButtonStyle(size: 14))
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("quote-" + message.id)
    }
}

struct MessageButtonStyle: ButtonStyle {
    var size: CGFloat = 16

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size, weight: .medium))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .background(.primary.opacity(configuration.isPressed ? 0.08 : 0), in: Circle())
    }
}
