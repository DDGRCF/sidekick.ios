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
        case .system: NSLocalizedString("跟随系统", comment: "")
        case .light: NSLocalizedString("浅色", comment: "")
        case .dark: NSLocalizedString("深色", comment: "")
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
