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
        HStack(alignment: .top, spacing: 12) {
            SessionIcon(symbol: draft.isEmpty ? session.symbol : "square.and.pencil", highlighted: selected)
            VStack(alignment: .leading, spacing: 6) {
                Text(session.title).font(.body.weight(.semibold))
                Text(draft.isEmpty ? session.prompt : draft)
                    .font(.subheadline).lineLimit(2).lineSpacing(3)
                    .foregroundStyle(.secondary)
                Text(draft.isEmpty ? session.filename : NSLocalizedString("未完成草稿", comment: ""))
                    .font(.caption.monospaced()).lineLimit(1)
                    .foregroundStyle(draft.isEmpty ? Color.secondary : SidekickStyle.accent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(selected ? SidekickStyle.surface : Color.clear, in: .rect(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }
}
