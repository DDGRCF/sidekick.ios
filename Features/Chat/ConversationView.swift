import SwiftUI

struct ConversationView: View {
    let session: DemoSession
    @AppStorage private var draft: String

    init(session: DemoSession) {
        self.session = session
        _draft = AppStorage(wrappedValue: "", "demo.draft." + session.id)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(session.prompt)
                    .padding()
                    .background(.indigo.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                VStack(alignment: .leading, spacing: 8) {
                    Label("Sidekick · 示例", systemImage: "terminal.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(.indigo)
                    Text(session.answer).lineSpacing(4).textSelection(.enabled)
                }
            }
            .frame(maxWidth: 680)
            .padding()
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(session.title)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                TextField("写下草稿", text: $draft, axis: .vertical)
                    .lineLimit(1...5)
                    .padding(12)
                    .background(.background.opacity(0.7), in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityIdentifier("draft")
                Label("演示草稿仅保存在此设备，不会发送", systemImage: "internaldrive")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            .frame(maxWidth: 680, alignment: .leading)
            .glassEffect(.regular, in: .rect(cornerRadius: 28))
            .padding(.horizontal)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity)
        }
    }
}
