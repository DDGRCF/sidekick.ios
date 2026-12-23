import SwiftUI
import SwiftTerm

struct TerminalPane: View {
    @Bindable var chat: RemoteChat
    let space: RemoteWorkspace
    let pipe: PTYStream
    let side: Bool
    let collapsed: Bool
    @AppStorage("terminal.fontSize") private var fontSize = 13.0
    @State private var confirmDetach = false
    @State private var controls = TerminalControls()

    var body: some View {
        VStack(spacing: 0) {
            tabs
            ZStack {
                ForEach(space.terminalTabs.opened, id: \.entry.id) { tab in
                    if let stream = tab.pty {
                        let selected = tab === chat
                        TerminalSurface(pipe: stream, controls: controls, active: selected && tab.canWrite && !collapsed, fontSize: $fontSize)
                            .opacity(selected ? 1 : 0)
                            .allowsHitTesting(selected && tab.canWrite)
                            .accessibilityHidden(!selected)
                            .task { await tab.load(tab.link) }
                    }
                }
            }
            .padding(.horizontal, 5)
            if let message = pipe.problem ?? chat.error {
                HStack {
                    Text(verbatim: message).font(.footnote)
                    Spacer()
                    if chat.connected || chat.closed {
                        Button("关闭", systemImage: "xmark") {
                            if pipe.problem != nil { pipe.problem = nil } else { chat.error = nil }
                        }.labelStyle(.iconOnly).buttonStyle(MessageButtonStyle())
                    }
                }.padding(.horizontal, 12).foregroundStyle(.orange)
            }
            if chat.closed { Text("终端已结束").padding() }
            else if !chat.connected {
                if space.link == nil {
                    Button("重新连接") { Task { await space.reconnect() } }.disabled(space.busy).padding()
                } else if chat.error != nil {
                    Button("重新订阅终端") { Task { await chat.load(chat.link) } }.padding()
                } else { ProgressView().padding() }
            } else {
                tools
            }
        }
        .frame(minWidth: collapsed ? 320 : nil, maxWidth: .infinity, maxHeight: .infinity)
        .background(SidekickStyle.editor)
        .environment(\.colorScheme, .dark)
        .toolbar {
            if !side {
                ToolbarItem(placement: .principal) {
                    Label(chat.entry.label, systemImage: "terminal").font(.headline).lineLimit(1)
                }
                ToolbarItem(placement: .primaryAction) { ChatMenu(chat: chat, space: space).id(chat.entry.id) }
            }
        }
        .confirmationDialog("断开其他终端的连接？独立 Shell 中运行的任务可能会结束。", isPresented: $confirmDetach, titleVisibility: .visible) {
            Button("断开其他标签", role: .destructive) { space.terminalTabs.close(except: chat) }
        }
        .sheet(item: $chat.panel) { panel in ChatTools(panel: panel, chat: chat, space: space) }
    }

    private var tabs: some View {
        HStack(spacing: 4) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 4) {
                        ForEach(space.terminals) { item in
                            let current = item.id == chat.entry.id
                            let tab = space.terminalTabs.opened.first { $0.entry.id == item.id }
                            let unread = tab?.pty?.unread == true
                            Button {
                                guard !current else { return }
                                if side { space.showTerminal(item) } else { space.select(item) }
                            } label: {
                                HStack(spacing: 7) {
                                    AgentIcon(tool: item.tool, size: 17)
                                        .overlay(alignment: .topTrailing) {
                                            if unread {
                                                Circle().fill(.mint).frame(width: 8, height: 8).offset(x: 4, y: -3)
                                            }
                                        }
                                    Text(item.label).lineLimit(1).truncationMode(.middle).frame(maxWidth: 145)
                                    Text(String(item.sessionID.suffix(4))).font(.caption2.monospaced()).foregroundStyle(.secondary)
                                }
                                .font(.footnote.weight(.medium)).padding(.horizontal, 10)
                                .frame(height: 34).background(.white.opacity(current ? 0.13 : 0.035), in: .rect(cornerRadius: 10))
                                .frame(minHeight: 44)
                            }
                            .buttonStyle(.plain).disabled(space.link == nil)
                            .accessibilityIdentifier("terminalTab-" + item.sessionID)
                            .accessibilityValue(unread ? NSLocalizedString("有新输出", comment: "") : "")
                            .accessibilityAddTraits(current ? .isSelected : [])
                        }
                    }
                }.scrollIndicators(.hidden)
                .onChange(of: chat.entry.id, initial: true) { _, id in
                    proxy.scrollTo(id, anchor: .center)
                }
            }
            Button("新建独立 Shell", systemImage: "plus") {
                let owner = side ? space.chat : nil
                chat.perform {
                    try await space.start(tool: "shell", cwd: chat.entry.cwd, terminal: true, beside: owner)
                }
            }
            .labelStyle(.iconOnly).buttonStyle(MessageButtonStyle())
            .disabled(!chat.connected || chat.busy || chat.entry.cwd.isEmpty)
            .accessibilityIdentifier("newTerminal")
            if side {
                Button("收起终端", systemImage: "xmark") { space.showTerminal(nil) }
                    .labelStyle(.iconOnly).buttonStyle(MessageButtonStyle())
            }
        }.padding(.horizontal, 6)
    }

    private var tools: some View {
        HStack(spacing: 6) {
            Button("切换键盘", systemImage: "keyboard") { controls.keyboard() }
                .accessibilityIdentifier("terminalKeyboard")
            Button("粘贴", systemImage: "doc.on.clipboard") { controls.view?.paste(nil) }
            Menu("终端操作", systemImage: "command") {
                Button("Esc") { pipe.write(Data([27])) }
                Button("Tab") { pipe.write(Data([9])) }
                Button("中断 Ctrl-C") { pipe.write(Data([3])) }
                Button("清屏 Ctrl-L") { pipe.write(Data([12])) }
                if space.terminalTabs.opened.count > 1 {
                    Divider()
                    Button("断开其他标签") { confirmDetach = true }
                }
            }
            .id(chat.entry.id)
            .accessibilityIdentifier("terminalActions")
            Spacer(minLength: 0)
            if let grid = pipe.remote {
                Text("\(grid.cols)×\(grid.rows)").font(.caption.monospaced()).foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                if pipe.attachedLocally { Image(systemName: "desktopcomputer").accessibilityLabel("使用电脑尺寸") }
            }
            Spacer(minLength: 0)
            Button("缩小字体", systemImage: "textformat.size.smaller") { fontSize = max(8, fontSize - 1) }
            Button("放大字体", systemImage: "textformat.size.larger") { fontSize = min(24, fontSize + 1) }
                .accessibilityIdentifier("terminalLarger")
        }
        .buttonStyle(MessageButtonStyle()).labelStyle(.iconOnly)
        .padding(.horizontal, 6).background(.white.opacity(0.04))
    }
}

@MainActor private final class TerminalControls {
    weak var view: TerminalView?
    func keyboard() {
        guard let view else { return }
        if view.isFirstResponder { view.resignFirstResponder() }
        else { view.becomeFirstResponder() }
    }
}

private struct TerminalSurface: UIViewRepresentable {
    let pipe: PTYStream
    let controls: TerminalControls
    let active: Bool
    @Binding var fontSize: Double

    func makeCoordinator() -> Coordinator { Coordinator(pipe, fontSize: $fontSize) }

    func makeUIView(context: Context) -> TerminalView {
        let view = TerminalView(frame: .zero, font: .monospacedSystemFont(ofSize: fontSize, weight: .regular))
        view.nativeBackgroundColor = UIColor(SidekickStyle.editor)
        view.nativeForegroundColor = .white
        view.caretColor = .systemMint
        view.keyboardAppearance = .dark
        view.terminalDelegate = context.coordinator
        view.accessibilityIdentifier = "nativeTerminal"
        view.addGestureRecognizer(UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.zoom(_:))))
        pipe.bind { [weak view] bytes, reset in
            guard let view else { return }
            if reset { view.getTerminal().resetToInitialState() }
            if !bytes.isEmpty { view.feed(byteArray: Array(bytes)[...]) }
        }
        return view
    }

    func updateUIView(_ view: TerminalView, context: Context) {
        if active {
            controls.view = view
        } else {
            if controls.view === view { controls.view = nil }
            if view.isFirstResponder { view.resignFirstResponder() }
        }
        view.isUserInteractionEnabled = active
        if view.font.pointSize != fontSize {
            view.font = .monospacedSystemFont(ofSize: fontSize, weight: .regular)
        }
        if active && view.bounds.width > 0 && view.bounds.height > 0 {
            pipe.measure(cols: view.getTerminal().cols, rows: view.getTerminal().rows)
        }
    }

    static func dismantleUIView(_ view: TerminalView, coordinator: Coordinator) {
        view.terminalDelegate = nil
        view.resignFirstResponder()
        view.updateUiClosed()
    }

    @MainActor final class Coordinator: NSObject, @preconcurrency TerminalViewDelegate {
        let pipe: PTYStream
        let fontSize: Binding<Double>
        var initial: Double = 13
        init(_ pipe: PTYStream, fontSize: Binding<Double>) {
            self.pipe = pipe
            self.fontSize = fontSize
        }
        @objc func zoom(_ gesture: UIPinchGestureRecognizer) {
            if gesture.state == .began { initial = fontSize.wrappedValue }
            if gesture.state == .changed {
                fontSize.wrappedValue = min(24, max(8, (initial * Double(gesture.scale)).rounded()))
            }
        }
        func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
            if source.isUserInteractionEnabled { pipe.measure(cols: newCols, rows: newRows) }
        }
        func send(source: TerminalView, data: ArraySlice<UInt8>) { pipe.write(Data(data)) }
        func bell(source: TerminalView) { UISelectionFeedbackGenerator().selectionChanged() }
        func setTerminalTitle(source: TerminalView, title: String) {}
        func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
        func scrolled(source: TerminalView, position: Double) {}
        // Remote escape sequences never read the device clipboard or launch URLs.
        func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {}
        func clipboardCopy(source: TerminalView, content: Data) {}
        func clipboardRead(source: TerminalView) -> Data? { nil }
        func iTermContent(source: TerminalView, content: ArraySlice<UInt8>) {}
        func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
    }
}
