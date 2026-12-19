import SwiftUI

@main
struct SidekickApp: App {
    var body: some Scene {
        WindowGroup {
            WorkspaceView()
                .tint(SidekickStyle.accent)
        }
    }
}
