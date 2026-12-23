import SwiftUI

extension DesktopPeer: DesktopTransport {}

private struct DisplaySurface: UIViewRepresentable {
    let peer: DesktopPeer
    func makeUIView(context: Context) -> UIView { peer.surface }
    func updateUIView(_ uiView: UIView, context: Context) {}
}

struct DesktopView: View {
    let chat: RemoteChat
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var session: DesktopSession?
    @State private var peer: DesktopPeer?
    @State private var text = ""
    @State private var pointer = true
    @State private var last = CGSize.zero
    @State private var forget = false
    @State private var chooseAgain = false

    var body: some View {
        NavigationStack {
            Group {
                if let session, let peer {
                    VStack(spacing: 0) {
                        ZStack {
                            Color.black
                            DisplaySurface(peer: peer).allowsHitTesting(false)
                            if let error = session.error {
                                VStack(spacing: 18) {
                                    Text(error).multilineTextAlignment(.center)
                                    Button("返回共享选项") { reset() }.buttonStyle(.bordered)
                                }.padding().foregroundStyle(.white)
                            } else if !session.live {
                                ProgressView(session.status).tint(.white).foregroundStyle(.white)
                            } else if session.permissions & 2 != 0 && pointer {
                                trackpad(session)
                            }
                        }.clipped()
                        if let issue = session.inputError { Text(issue).font(.footnote).foregroundStyle(.red) }
                        if session.live { controls(session) }
                    }
                    .task { await session.run() }
                } else {
                    VStack(spacing: 18) {
                        Image(systemName: "display.2").font(.system(size: 46)).foregroundStyle(SidekickStyle.accent)
                        Text("连接电脑屏幕").font(.title2.bold())
                        Text("在电脑上选择共享来源。画面与键鼠通过直连传输，退出或切到后台即停止。")
                            .foregroundStyle(.secondary).multilineTextAlignment(.center)
                        Toggle("在电脑上重新选择来源", isOn: $chooseAgain)
                            .font(.subheadline).padding(.horizontal)
                        Button("仅查看", systemImage: "eye") { start(false) }.buttonStyle(.borderedProminent)
                            .accessibilityIdentifier("desktopViewOnly")
                        Button("申请键鼠控制", systemImage: "keyboard") { start(true) }.buttonStyle(.bordered)
                            .accessibilityIdentifier("desktopInteract")
                    }.frame(maxWidth: 360).padding()
                }
            }
            .navigationTitle(session == nil ? NSLocalizedString("远程桌面", comment: "") : chat.entry.tool)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { end() }.accessibilityIdentifier("desktopClose") }
                if let session, session.live {
                    ToolbarItem(placement: .primaryAction) {
                        Menu("共享来源", systemImage: "display") {
                            ForEach(1...max(1, session.count), id: \.self) { index in
                                Button(String(format: NSLocalizedString("屏幕 %1$@", comment: ""), "\(index)")) { session.select(index) }
                            }
                            Button("忘记授权并结束", role: .destructive) { forget = true }
                        }
                    }
                }
            }
            .confirmationDialog("删除电脑上为此设备记住的共享授权？", isPresented: $forget) {
                Button("忘记授权并结束", role: .destructive) { session?.stop(forget: true); end() }
            }
        }
        .onDisappear { session?.stop() }
        .onChange(of: phase) { _, value in if value == .background { end() } }
        .onChange(of: chat.connected) { _, value in if !value { end() } }
    }

    private func start(_ interactive: Bool) {
        guard chat.connected, phase == .active else { return }
        let receiver = DesktopPeer()
        peer = receiver
        session = DesktopSession(peer: receiver, link: chat.link, interact: interactive, chooseAgain: chooseAgain)
    }

    private func reset() {
        session?.stop()
        session = nil
        peer = nil
        text = ""
        last = .zero
    }

    private func end() { reset(); dismiss() }

    private func trackpad(_ session: DesktopSession) -> some View {
        Color.clear.contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 3).onChanged { value in
                let delta = value.translation
                let x = min(512, max(-512, Int((delta.width - last.width) * 2)))
                let y = min(512, max(-512, Int((delta.height - last.height) * 2)))
                last = delta
                if x != 0 || y != 0 { session.send("m \(x) \(y)") }
            }.onEnded { _ in last = .zero })
            .onTapGesture { session.send("l") }
            .onLongPressGesture { session.send("r") }
            .accessibilityLabel("触控板，滑动移动，轻点左键，长按右键")
    }

    private func controls(_ session: DesktopSession) -> some View {
        VStack(spacing: 4) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    if session.permissions == 0 { Label("仅查看", systemImage: "eye") }
                    if session.permissions & 2 != 0 {
                        Button(pointer ? NSLocalizedString("暂停鼠标", comment: "") : NSLocalizedString("启用鼠标", comment: ""), systemImage: "computermouse") { pointer.toggle() }
                            .tint(pointer ? .mint : .secondary)
                        Button("右键") { session.send("r") }
                        Button("上滚") { session.send("s -2") }
                        Button("下滚") { session.send("s 2") }
                    }
                    if session.permissions & 1 != 0 {
                        if session.permissions & 4 != 0 {
                            Button("粘贴到电脑") {
                                if let value = UIPasteboard.general.string, !value.isEmpty {
                                    if value.utf8.count > 4096 { session.inputError = NSLocalizedString("每次最多粘贴 4096 字节。", comment: "") }
                                    else { session.send("p " + value) }
                                }
                            }
                        }
                        ForEach(["Esc", "Tab", NSLocalizedString("退格", comment: ""), NSLocalizedString("回车", comment: ""), "Ctrl+C", "←", "↑", "→", "↓"], id: \.self) { label in
                            Button(label) {
                                let keys = ["Esc": 65307, "Tab": 65289, NSLocalizedString("退格", comment: ""): 65288, NSLocalizedString("回车", comment: ""): 65293,
                                            "←": 65361, "↑": 65362, "→": 65363, "↓": 65364]
                                if let key = keys[label] { session.send("k 0 \(key)") }
                                else if label == "Ctrl+C" { session.send("k 1 99") }
                            }
                        }
                    }
                }.buttonStyle(.bordered).frame(minHeight: 44)
            }.scrollIndicators(.hidden)
            if session.permissions & 1 != 0 {
                HStack {
                    TextField("输入到电脑", text: $text)
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                    Button("发送") {
                        if session.send("t " + text) { text = "" }
                    }.disabled(text.isEmpty || text.utf8.count > 256)
                }.padding(10).background(SidekickStyle.surface, in: .rect(cornerRadius: 12))
                if text.utf8.count > 256 { Text("每次最多发送 256 字节").font(.caption) }
            }
        }.padding(10).background(SidekickStyle.sidebar)
    }
}
