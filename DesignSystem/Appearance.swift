import SwiftUI

enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }

    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    var title: String {
        switch self {
        case .system: "跟随系统"
        case .light: "浅色"
        case .dark: "深色"
        }
    }
}

struct AppearancePicker: View {
    @AppStorage("appearance") private var selection = AppAppearance.system

    var body: some View {
        Picker("外观", selection: $selection) {
            ForEach(AppAppearance.allCases) { option in
                Text(option.title).tag(option)
            }
        }
    }
}
