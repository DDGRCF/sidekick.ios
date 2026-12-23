import SwiftUI

struct StationsView: View {
    let account: AccountModel
    @State private var confirmLogout = false
    @State private var pairing = false
    @State private var enrollment: Enrollment?
    @State private var workspace: RemoteWorkspace?
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        List {
            if let message = error ?? account.error {
                Text(message).foregroundStyle(.red)
            }
            Section {
                if account.busy || busy {
                    ProgressView(busy ? NSLocalizedString("正在验证工作站…", comment: "") : NSLocalizedString("正在刷新…", comment: ""))
                }
                ForEach(account.stations ?? []) { station in
                    let paired = account.session?.pins?[station.id] != nil
                    Button {
                        if paired { Task { await connect(station) } } else { pairing = true }
                    } label: {
                        HStack(spacing: 12) {
                            SessionIcon(symbol: "desktopcomputer", highlighted: station.online && paired)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(station.name).font(.body.weight(.semibold))
                                Text(paired ? NSLocalizedString("已配对", comment: "") : NSLocalizedString("等待配对", comment: "")).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Circle().fill(station.online ? Color.green : Color.secondary).frame(width: 6, height: 6)
                            Text(!paired ? NSLocalizedString("配对", comment: "") : station.online ? NSLocalizedString("在线", comment: "") : NSLocalizedString("离线", comment: ""))
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        .frame(minHeight: 56).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Button("配对工作站", systemImage: "qrcode.viewfinder") { pairing = true }
                    .frame(minHeight: 44)
            } header: {
                let devices = account.stations ?? []
                if !devices.isEmpty {
                    Text(String(format: NSLocalizedString("%1$@ 台在线，共 %2$@ 台", comment: ""), "\(devices.filter { $0.online }.count)", "\(devices.count)")).textCase(nil)
                }
            } footer: {
                Label(account.address, systemImage: "lock").font(.footnote.monospaced())
            }
            if let library = account.library {
                NavigationLink { OfflineThreads(library: library) } label: {
                    Label("离线副本", systemImage: "tray")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(SidekickStyle.sidebar)
        .navigationTitle("工作站")
        .disabled(busy || account.busy)
        .refreshable { if !busy { await account.reload() } }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu("账号", systemImage: "person.crop.circle") {
                    NavigationLink { AlertPreferences() } label: { Label("任务提醒", systemImage: "bell.badge") }
                    AppearancePicker().pickerStyle(.menu)
                    NavigationLink { SummaryPreferences() } label: { Label("端侧模型", systemImage: "cpu") }
                    Divider()
                    Button("退出登录", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                        confirmLogout = true
                    }
                }.disabled(account.busy || busy)
            }
        }
        .confirmationDialog("退出并移除本机登录凭据、配对记录、草稿和离线副本？", isPresented: $confirmLogout, titleVisibility: .visible) {
            Button("退出登录", role: .destructive) { Task { await account.logout() } }
        }
        .sheet(isPresented: $pairing, onDismiss: {
            if let submission = enrollment {
                enrollment = nil
                Task { await connect(nil, submission) }
            }
        }) {
            if let origin = account.session?.origin {
                PairStation(origin: origin) { enrollment = $0 }
            }
        }
        .fullScreenCover(item: $workspace) { space in
            RemoteWorkspaceView(space: space).onDisappear { space.close() }
        }
    }

    private func connect(_ known: Station?, _ enrollment: Enrollment? = nil) async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            let device = try await account.credentials()
            let station: Station
            let pin: Data
            if let enrollment {
                (station, pin) = try await RelayClient(device.origin.absoluteString).approve(enrollment, device: device)
            } else if let known, let key = device.pins?[known.id] {
                station = known
                pin = key
            } else { throw LinkError.handshake }
            let space = RemoteWorkspace(account: account, station: station)
            try await space.open(device: device, pin: pin, secret: enrollment?.secret)
            workspace = space
        } catch {
            self.error = error is WireFailure ? LinkError.handshake.localizedDescription : error.localizedDescription
        }
    }
}
