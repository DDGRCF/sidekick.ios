import SwiftUI

enum DemoSession: String, CaseIterable, Identifiable {
    case layout, recovery
    var id: String { rawValue }

    var symbol: String { self == .layout ? "rectangle.split.2x1" : "arrow.triangle.2.circlepath" }
    var title: String { self == .layout ? "适配 iPad 分屏" : "断线恢复" }
    var prompt: String { self == .layout ? "窗口变窄时，怎样保留正在编辑的内容？" : "断线后要重新发送上一条消息吗？" }
    var answer: String {
        switch self {
        case .layout:
            "按会话分别保存草稿。试着在下方输入一段文字，再切换会话或调整窗口宽度。"
        case .recovery:
            "先检查历史记录，确认工作站是否收到了消息。发送结果不确定时，避免重复执行同一条指令。"
        }
    }
}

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
                    .background(.background, in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityIdentifier("draft")
                Label("演示草稿仅保存在此设备，不会发送", systemImage: "internaldrive")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: 680)
            .padding()
            .frame(maxWidth: .infinity)
            .background(.bar)
        }
    }
}
