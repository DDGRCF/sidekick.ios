import SwiftUI

struct SessionRow: View {
    let session: DemoSession
    let selected: Bool
    @AppStorage private var draft: String

    init(session: DemoSession, selected: Bool) {
        self.session = session
        self.selected = selected
        _draft = AppStorage(wrappedValue: "", session.draftKey)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: session.symbol)
                .font(.body)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(session.title)
                    .font(.body.weight(.semibold))
                Text(draft.isEmpty ? session.prompt : "草稿 · " + draft)
                    .font(.subheadline)
                    .foregroundStyle(selected || !draft.isEmpty ? .primary : .secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}
