import SwiftUI

struct MessageProse: View {
    let source: String
    let term: String

    var body: some View {
        let sections = ProseSection.parse(source)
        VStack(alignment: .leading, spacing: 10) {
            ForEach(sections.indices, id: \.self) { i in
                section(sections[i])
            }
        }
        .lineSpacing(5)
        .textSelection(.enabled)
    }

    private func rich(_ text: String) -> Text {
        let parsed = try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))
        return Text((parsed ?? AttributedString(text)).marking(term))
    }

    @ViewBuilder private func section(_ value: ProseSection) -> some View {
        switch value {
        case let .paragraph(text): rich(text)
        case let .heading(level, text):
            rich(text).font(level == 1 ? .title2 : level == 2 ? .title3 : .headline)
                .fontWeight(.semibold).accessibilityAddTraits(.isHeader)
        case let .listItem(marker, text):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(marker).foregroundStyle(.secondary).monospacedDigit()
                rich(text)
            }
        case let .task(done, text):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: done ? "checkmark.square" : "square")
                    .imageScale(.small).foregroundStyle(.secondary)
                    .accessibilityLabel(done ? NSLocalizedString("已完成", comment: "") : NSLocalizedString("未完成", comment: ""))
                rich(text)
            }
        case let .quote(text):
            rich(text).foregroundStyle(.secondary).padding(.leading, 12)
                .overlay(alignment: .leading) { Capsule().fill(.quaternary).frame(width: 3) }
        case .rule: Divider()
        case let .table(rows):
            ScrollView(.horizontal) {
                Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 8) {
                    ForEach(rows.indices, id: \.self) { i in
                        GridRow {
                            ForEach(rows[i].indices, id: \.self) { j in
                                rich(rows[i][j]).fontWeight(i == 0 ? .semibold : .regular)
                                    .frame(maxWidth: 250, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        if i == 0 { Divider().gridCellUnsizedAxes(.horizontal) }
                    }
                }.font(.subheadline).padding(12)
            }
            .background(.primary.opacity(0.04), in: .rect(cornerRadius: 10))
        }
    }
}
