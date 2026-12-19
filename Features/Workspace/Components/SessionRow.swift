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
        VStack(alignment: .leading, spacing: 6) {
            Text(session.title)
                .font(.body.weight(.semibold))
            Text(draft.isEmpty ? session.prompt : draft)
                .font(.subheadline)
                .lineLimit(2)
                .foregroundStyle(selected ? .primary : .secondary)
            HStack(spacing: 6) {
                Image(systemName: draft.isEmpty ? session.symbol : "square.and.pencil")
                    .accessibilityHidden(true)
                Text(draft.isEmpty ? session.filename : "未完成草稿")
                    .lineLimit(1)
            }
            .font(.caption.monospaced())
            .foregroundStyle(selected ? .primary : .secondary)
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}
