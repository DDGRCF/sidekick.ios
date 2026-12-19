import SwiftUI

enum SidekickStyle {
    static let ink = Color(red: 0.20, green: 0.24, blue: 0.53)
    static let accent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.72, green: 0.78, blue: 1, alpha: 1)
            : UIColor(red: 0.20, green: 0.24, blue: 0.53, alpha: 1)
    })
    static let paper = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.065, green: 0.071, blue: 0.085, alpha: 1)
            : UIColor(red: 0.99, green: 0.99, blue: 0.982, alpha: 1)
    })
    static let editor = Color(red: 0.105, green: 0.12, blue: 0.155)
    static let readingWidth: CGFloat = 680
}

struct TerminalMark: View {
    var size: CGFloat = 28

    var body: some View {
        Canvas { context, bounds in
            let unit = bounds.width / 32
            context.scaleBy(x: unit, y: unit)
            var prompt = Path()
            prompt.move(to: CGPoint(x: 7, y: 9))
            prompt.addLine(to: CGPoint(x: 14, y: 16))
            prompt.addLine(to: CGPoint(x: 7, y: 23))
            context.stroke(prompt, with: .color(.white), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            var cursor = Path()
            cursor.move(to: CGPoint(x: 16, y: 23))
            cursor.addLine(to: CGPoint(x: 25, y: 23))
            context.stroke(cursor, with: .color(Color(red: 0.61, green: 0.93, blue: 0.83)),
                           style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
        .frame(width: size, height: size)
        .background(SidekickStyle.ink, in: .rect(cornerRadius: size * 0.28))
        .accessibilityHidden(true)
    }
}
