import SwiftUI

enum SidekickStyle {
    static let ink = Color(red: 0.24, green: 0.26, blue: 0.76)
    static let accent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.7, green: 0.73, blue: 1, alpha: 1)
            : UIColor(red: 0.24, green: 0.26, blue: 0.76, alpha: 1)
    })
    static let readingWidth: CGFloat = 680
}

struct TerminalMark: View {
    var body: some View {
        Image(systemName: "terminal")
            .font(.system(size: 15, weight: .bold, design: .monospaced))
            .foregroundStyle(.white)
            .frame(width: 32, height: 32)
            .background(SidekickStyle.ink, in: .rect(cornerRadius: 10))
            .accessibilityHidden(true)
    }
}
