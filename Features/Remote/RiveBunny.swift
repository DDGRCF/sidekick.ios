import SwiftUI
import RiveRuntime

private extension EnvironmentValues {
    @Entry var rigBunnyFile: RiveRuntime.File? = nil
}

/// 工作区内共享文件和渲染线程，每个可见的动态头像单独创建画板。
struct RigBunnyProvider: ViewModifier {
    @State private var file: RiveRuntime.File?
    @Environment(\.accessibilityReduceMotion) private var reduced

    func body(content: Content) -> some View {
        content.environment(\.rigBunnyFile, file)
            .task(id: reduced) {
                guard !reduced else { file = nil; return }
                do {
                    let worker = try await Worker()
                    let loaded = try await RiveRuntime.File(source: .local("rig_bunny", .main), worker: worker)
                    try Task.checkCancellation()
                    file = loaded
                } catch {
                    if !Task.isCancelled { file = nil }
                }
            }
    }
}

struct RiveBunny: View {
    let action: String
    @Environment(\.rigBunnyFile) private var file
    private static let still = Bundle.main.url(forResource: "rig_bunny_still", withExtension: "png")
        .flatMap { UIImage(contentsOfFile: $0.path) }

    var body: some View {
        ZStack {
            if let image = Self.still {
                Image(uiImage: image).renderingMode(.original).resizable()
            }
            if action != "still", let file {
                AsyncRiveUIViewRepresentable {
                    let board = try await file.createArtboard()
                    let machine = try await board.createStateMachine(action)
                    return try await Rive(file: file, artboard: board, stateMachine: machine)
                }
                .frameRate(.fps(30))
                .id(action)
                .allowsHitTesting(false)
            }
        }
    }
}
