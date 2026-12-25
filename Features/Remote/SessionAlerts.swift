import ActivityKit
import SwiftUI
import UserNotifications

// Only pass IDs and value types across the main actor boundary.
enum SessionActivity {
    private typealias Live = Activity<SessionAttributes>
    typealias Content = ActivityContent<SessionAttributes.ContentState>

    @concurrent static func update(_ id: String, content: Content) async {
        guard !Task.isCancelled else { return }
        await Live.activities.first { $0.id == id }?.update(content)
    }

    @concurrent static func end(_ id: String, content: Content?, immediate: Bool) async {
        await Live.activities.first { $0.id == id }?.end(
            content, dismissalPolicy: immediate ? .immediate : .after(Date().addingTimeInterval(12)))
    }
}

final class AlertDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = AlertDelegate()
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }
}

struct AlertPreferences: View {
    @AppStorage("session.alerts") private var alerts = false
    @AppStorage("session.live") private var live = true
    @State private var blocked = false
    @State private var requesting = false

    var body: some View {
        Form {
            Section {
                Toggle("锁屏与灵动岛", isOn: $live)
                Toggle("审批、提问与本轮结束", isOn: Binding(get: { alerts }, set: { enabled in
                    guard enabled else { alerts = false; return }
                    requesting = true
                    Task {
                        defer { requesting = false }
                        let center = UNUserNotificationCenter.current()
                        alerts = (try? await center.requestAuthorization(options: [.alert, .sound])) == true
                        blocked = !alerts
                    }
                })).disabled(requesting)
                if blocked || !ActivityAuthorizationInfo().areActivitiesEnabled {
                    Link(NSLocalizedString("打开系统设置", comment: ""), destination: URL(string: UIApplication.openSettingsURLString)!)
                }
            } footer: {
                Text("仅跟踪当前连接的对话。锁屏仅显示工具和任务状态。灵动岛需要支持的机型。应用挂起或退出后无法接收新事件。")
            }
        }
        .navigationTitle("任务提醒")
        .task {
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            blocked = settings.authorizationStatus == .denied
            if blocked { alerts = false }
        }
    }
}

@MainActor final class SessionAlerts {
    private var activity: Activity<SessionAttributes>?
    private var previous: SessionSignal = .idle
    private var lastCount = 0
    private var requestID = ""
    private var since = Date()
    private var pendingEnd: Task<Void, Never>?
    private var update: Task<Void, Never>?
    private var lastUpdate = Date.distantPast
    private let key = UUID().uuidString
    private let tool: String
    private let stationId: String
    private let convId: String
    private let sid: String
    private let center = UNUserNotificationCenter.current()

    init(tool: String, stationId: String = "", convId: String = "", sid: String = "") {
        let supported = ["codex", "claude", "pi", "opencode", "openai", "devin", "grok", "omp", "antigravity", "agy"]
        self.tool = supported.contains(tool.lowercased()) ? tool : "Docklet"
        self.stationId = stationId
        self.convId = convId
        self.sid = sid
    }

    func refresh(_ chat: RemoteChat) {
        let phase = SessionSignal.resolve(connected: chat.canWrite, requests: chat.requests.map { $0.number("kind") },
                                          running: chat.running, failed: chat.taskFailed)
        let count = chat.requests.count
        let request = chat.requests.first?.string("request_id") ?? ""
        let changed = previous != phase || request != requestID
        if phase == .disconnected {
            pendingEnd?.cancel()
            previous = .idle
            requestID = ""
            end(nil)
            clear()
            return
        }
        guard changed || count != lastCount || Date().timeIntervalSince(lastUpdate) > 60 ||
              (activity == nil && phase != .idle && UIApplication.shared.applicationState == .active) else { return }
        let old = previous
        previous = phase
        requestID = request
        lastCount = count
        lastUpdate = Date()
        if changed {
            pendingEnd?.cancel()
            since = Date()
            clear()
        }
        if phase == .idle {
            guard old == .working else {
                if old != .idle { end(nil) }
                return
            }
            pendingEnd = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                self?.notify(.finished)
                self?.end(.finished)
            }
            return
        }
        if changed && (phase.pending || phase == .failed) { notify(phase) }
        if phase == .failed { end(.failed); return }
        guard UserDefaults.standard.object(forKey: "session.live") as? Bool ?? true,
              ActivityAuthorizationInfo().areActivitiesEnabled else { end(nil); return }
        let value = ActivityContent(state: SessionAttributes.ContentState(phase: phase, pending: count, since: since),
                                    staleDate: Date().addingTimeInterval(300))
        if let activity {
            update?.cancel()
            update = Task { [id = activity.id] in await SessionActivity.update(id, content: value) }
        } else if UIApplication.shared.applicationState == .active {
            activity = try? Activity.request(attributes: SessionAttributes(tool: tool), content: value, pushType: nil)
        }
    }

    private func notify(_ phase: SessionSignal) {
        guard UserDefaults.standard.bool(forKey: "session.alerts") else { return }
        let content = UNMutableNotificationContent()
        let custom = stationId.isEmpty ? nil : AgentIdentities.lookup(stationId: stationId, convId: convId, sid: sid, tool: tool)
        content.title = custom?.name ?? tool
        content.body = phase.label
        content.threadIdentifier = key
        if phase.pending { content.sound = .default }
        if let custom {
            let mood = switch phase {
            case .finished: "done"
            case .failed: "failed"
            case .working: "working"
            case .approval: "approval"
            case .question: "question"
            default: "idle"
            }
            if let png = PixelImageRenderer.notificationPNG(slot: custom.portrait, mood: mood) {
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("docklet-avatar-\(UUID().uuidString).png")
                if (try? png.write(to: url, options: .atomic)) != nil,
                   let attachment = try? UNNotificationAttachment(identifier: "avatar", url: url, options: nil) {
                    content.attachments = [attachment]
                }
            }
        }
        center.add(UNNotificationRequest(identifier: key, content: content, trigger: nil), withCompletionHandler: nil)
    }

    private func clear() {
        center.removePendingNotificationRequests(withIdentifiers: [key])
        center.removeDeliveredNotifications(withIdentifiers: [key])
    }

    private func end(_ phase: SessionSignal?) {
        update?.cancel()
        guard let activity else { return }
        self.activity = nil
        let content = phase.map {
            ActivityContent(state: SessionAttributes.ContentState(phase: $0, pending: 0, since: since), staleDate: nil)
        }
        Task { [id = activity.id] in await SessionActivity.end(id, content: content, immediate: phase == nil) }
    }
}
