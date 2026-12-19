import SwiftUI

@main
struct SidekickApp: App {
    @AppStorage("appearance") private var appearance = AppAppearance.system
    @State private var account = AccountModel()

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
            .tint(SidekickStyle.accent)
            .preferredColorScheme(appearance.scheme)
        }
    }
}
