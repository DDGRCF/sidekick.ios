import SwiftUI

@main
struct SidekickApp: App {
    var body: some Scene {
        WindowGroup {
            WorkspaceView()
                .tint(.indigo)
        }
    }
}

struct WorkspaceView: View {
    @State private var columns: NavigationSplitViewVisibility = .all
    @SceneStorage("session") private var selection: String?

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            List(selection: $selection) {
                Section {
                    Label("本地演示 · 未连接工作站", systemImage: "desktopcomputer")
                        .foregroundStyle(.secondary)
                }
                Section("会话") {
                    ForEach(DemoSession.allCases) { session in
                        NavigationLink(value: session.id) {
                            VStack(alignment: .leading, spacing: 6) {
                                Label(session.title, systemImage: session.symbol)
                                    .font(.headline)
                                Text(session.prompt)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                            .padding(.vertical, 6)
                        }
                        .accessibilityIdentifier(session.id)
                    }
                }
            }
            .navigationTitle("Sidekick")
        } detail: {
            if let selection, let session = DemoSession(rawValue: selection) {
                ConversationView(session: session)
                    .id(session.id)
            } else {
                ContentUnavailableView("选择会话", systemImage: "bubble.left.and.bubble.right",
                                       description: Text("从侧栏打开一个本地示例。"))
            }
        }
    }
}
