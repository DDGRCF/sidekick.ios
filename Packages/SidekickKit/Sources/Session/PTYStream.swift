import Foundation
import Observation

/// Exactly one writer per subscription. Bytes queued on an old socket never cross a reconnect.
@MainActor @Observable final class PTYStream {
    struct Grid: Equatable {
        let cols: Int
        let rows: Int
    }

    let id: String
    private(set) var remote: Grid?
    private(set) var attachedLocally = false
    private(set) var unread = false
    @ObservationIgnored private var selected = true
    var problem: String?

    func setSelected(_ value: Bool) {
        selected = value
        if value { unread = false }
    }
    @ObservationIgnored private var link: (any ChatChannel)?
    @ObservationIgnored private var pending = Data()
    @ObservationIgnored private var writer: Task<Void, Never>?
    @ObservationIgnored private var resizer: Task<Void, Never>?
    @ObservationIgnored private var measured: Grid?
    @ObservationIgnored private var sent: Grid?
    @ObservationIgnored private var buffered = Data()
    @ObservationIgnored private var renderer: ((Data, Bool) -> Void)?
    @ObservationIgnored private var epoch = 0

    init(id: String) { self.id = id }

    func bind(_ renderer: @escaping (Data, Bool) -> Void) {
        self.renderer = renderer
        renderer(buffered, true)
        buffered = Data()
    }

    func begin(_ channel: any ChatChannel) {
        stop()
        problem = nil
        unread = false
        remote = nil
        attachedLocally = false
        link = channel
        renderer?(Data(), true)
        scheduleResize()
    }

    func stop() {
        epoch += 1
        link = nil
        writer?.cancel()
        writer = nil
        resizer?.cancel()
        resizer = nil
        sent = nil
        pending = Data()
        buffered = Data()
    }

    func receive(_ packet: Fields) {
        guard link != nil else { return }
        let reset = packet.flag("reset")
        let grid = Grid(cols: packet.number("cols"), rows: packet.number("rows"))
        if grid.cols > 0 && grid.rows > 0 && grid != remote { remote = grid }
        let attached = packet.flag("attached_locally")
        if attached != attachedLocally || reset {
            attachedLocally = attached
            sent = nil
            scheduleResize()
        }
        guard let data = packet.bytes("data") else { problem = NSLocalizedString("终端数据无效，请重新连接。", comment: ""); return }
        if !selected && !data.isEmpty && !unread { unread = true }
        if let renderer { renderer(data, reset) }
        else {
            if reset { buffered = Data() }
            guard buffered.count + data.count <= 1024 * 1024 else {
                problem = NSLocalizedString("终端未就绪，输出过多，请重新打开。", comment: "")
                return
            }
            buffered.append(data)
        }
    }

    func write(_ bytes: Data) {
        guard let link, !bytes.isEmpty else { return }
        guard bytes.count <= 256 * 1024 - pending.count else {
            problem = NSLocalizedString("输入太长或连接繁忙，本次输入未发送。", comment: "")
            return
        }
        pending.append(bytes)
        guard writer == nil else { return }
        let current = epoch
        writer = Task { [weak self] in
            guard let self, self.epoch == current else { return }
            defer { if self.epoch == current { self.writer = nil } }
            while self.epoch == current && !self.pending.isEmpty {
                let chunk = self.pending.prefix(64 * 1024)
                self.pending.removeFirst(chunk.count)
                do {
                    _ = try await link.call("pty_write", ["session_id": self.id, "data": chunk.base64EncodedString()])
                } catch {
                    guard self.epoch == current else { return }
                    self.pending = Data()
                    self.problem = String(format: NSLocalizedString("终端输入未确认，请核对画面。%@", comment: ""), error.localizedDescription)
                    return
                }
            }
        }
    }

    func measure(cols: Int, rows: Int) {
        guard cols >= 20 && rows >= 8 else { return }
        let grid = Grid(cols: min(400, cols), rows: min(200, rows))
        guard measured != grid else { return }
        measured = grid
        scheduleResize()
    }

    private func scheduleResize() {
        resizer?.cancel()
        guard let link, let grid = measured, grid != sent, !attachedLocally else { return }
        let current = epoch
        resizer = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(160)) } catch { return }
            guard let self, self.epoch == current else { return }
            self.sent = grid
            do {
                _ = try await link.call("pty_resize", ["session_id": self.id, "cols": grid.cols,
                                                       "rows": grid.rows, "force": false])
            } catch {
                guard self.epoch == current, !Task.isCancelled else { return }
                self.sent = nil
                self.problem = String(format: NSLocalizedString("终端尺寸同步失败。%@", comment: ""), error.localizedDescription)
            }
        }
    }
}
