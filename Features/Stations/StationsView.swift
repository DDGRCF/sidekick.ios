import SwiftUI

struct StationsView: View {
    let account: AccountModel
    @State private var confirmLogout = false

    var body: some View {
        List {
            Section {
                Label(account.address, systemImage: "lock")
                    .font(.footnote.monospaced()).foregroundStyle(.secondary)
                if let message = account.error {
                    Text(message).foregroundStyle(.red)
                    Button("重新加载") { Task { await account.reload() } }
                }
                if account.busy { ProgressView() }
            }
            if let stations = account.stations {
                Section {
                    if stations.isEmpty {
                        ContentUnavailableView("暂无工作站", systemImage: "desktopcomputer",
                                               description: Text("请确认 Bridge 与当前账号关联。"))
                    }
                    ForEach(stations) { station in
                        HStack(spacing: 12) {
                            Image(systemName: "desktopcomputer").foregroundStyle(.secondary)
                            Text(station.name).font(.headline)
                            Spacer()
                            Label(station.online ? "在线" : "离线", systemImage: "circle.fill")
                                .font(.caption)
                                .foregroundStyle(station.online ? Color.green : Color.secondary)
                        }
                        .padding(.vertical, 8)
                    }
                } header: {
                    Text("工作站 · " + String(stations.count))
                } footer: {
                    Text("下拉刷新中继状态。当前仅查看设备，尚未连接远程会话。")
                }
            }
        }
        .navigationTitle("工作站")
        .refreshable { await account.reload() }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("退出登录", systemImage: "rectangle.portrait.and.arrow.right") { confirmLogout = true }
                    .disabled(account.busy)
                    .confirmationDialog("退出并移除本机登录凭据？", isPresented: $confirmLogout, titleVisibility: .visible) {
                        Button("退出登录", role: .destructive) { Task { await account.logout() } }
                        Button("取消", role: .cancel) {}
                    }
            }
        }
    }
}
