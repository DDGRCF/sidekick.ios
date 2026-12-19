import SwiftUI

struct ConversationView: View {
    let session: DemoSession
    @Environment(\.horizontalSizeClass) private var width

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(session.title)
                        .font(.title.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text(session.prompt)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .lineSpacing(4)
                        .textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 8) {
                        TerminalMark()
                        Text("Sidekick").font(.headline)
                        Rectangle().fill(.quaternary).frame(height: 1).padding(.leading, 4)
                    }
                    Text(session.answer)
                        .lineSpacing(5)
                        .textSelection(.enabled)
                    CodeSnippet(filename: session.filename, code: session.code)
                    Text(session.note)
                        .lineSpacing(5)
                        .textSelection(.enabled)
                }
            }
            .padding(.horizontal, width == .regular ? 32 : 20)
            .padding(.vertical, width == .regular ? 32 : 16)
            .frame(maxWidth: SidekickStyle.readingWidth)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("本地演示")
        .navigationBarTitleDisplayMode(.inline)
        .background(SidekickStyle.paper)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            DraftComposer(session: session)
        }
    }
}
