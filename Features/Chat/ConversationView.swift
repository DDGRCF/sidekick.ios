import SwiftUI

struct ConversationView: View {
    let session: DemoSession

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(session.prompt)
                    .foregroundStyle(.white)
                    .lineSpacing(4)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(SidekickStyle.ink, in: .rect(cornerRadius: 20))
                    .padding(.leading, 32)
                    .frame(maxWidth: .infinity, alignment: .trailing)

                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 8) {
                        TerminalMark()
                        Text("Sidekick").font(.headline)
                        Spacer()
                        Text("示例回复").font(.footnote).foregroundStyle(.secondary)
                    }
                    Text(session.answer)
                    CodeSnippet(filename: session.filename, code: session.code)
                    Text(session.note)
                }
                .lineSpacing(4)
                .textSelection(.enabled)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(maxWidth: SidekickStyle.readingWidth)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(session.title)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            DraftComposer(session: session)
        }
    }
}
