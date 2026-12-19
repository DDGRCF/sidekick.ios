import SwiftUI

@main
struct SidekickApp: App {
    @State private var account = AccountModel()

    var body: some Scene {
        WindowGroup {
            AccountView(account: account)
                .tint(SidekickStyle.accent)
        }
    }
}
