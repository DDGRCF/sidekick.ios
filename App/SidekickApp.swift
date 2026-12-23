import SwiftUI
import ActivityKit
import UserNotifications

@main
struct SidekickApp: App {
    @AppStorage("appearance") private var appearance = AppAppearance.system
    @State private var account = AccountModel()

    init() {
        UNUserNotificationCenter.current().delegate = AlertDelegate.shared
        let orphaned = Activity<SessionAttributes>.activities.map(\.id)
        Task {
            for id in orphaned { await SessionActivity.end(id, content: nil, immediate: true) }
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-test-remote-chat") {
                    RemoteFixtureView()
                } else {
                    AccountView(account: account)
                }
                #else
                AccountView(account: account)
                #endif
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                MLXSummaryEngine.shared.cancelGeneration()
            }
            .tint(SidekickStyle.accent)
            .preferredColorScheme(appearance.scheme)
        }
    }
}
