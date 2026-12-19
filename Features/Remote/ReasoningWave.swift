import SwiftUI

/// Two intersecting surfaces. Only the selected level controls their amplitude.
struct ReasoningWave: View {
    var intensity: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let still = reduceMotion || phase != .active
        let dark = scheme == .dark
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: still)) { frame in
            let t = still ? 0.8 : frame.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 120 * .pi)
            Canvas { context, size in
                let width = Double(size.width)
                let height = Double(size.height)
                let colors: [Color] = dark
                    ? [Color(red: 0.16, green: 0.54, blue: 1), .cyan, Color(red: 0.51, green: 0.47, blue: 1),
                       Color(red: 0.96, green: 0.58, blue: 1), .indigo]
                    : [.blue, Color(red: 0, green: 0.61, blue: 0.86), .indigo, .purple, .pink]
                let shade = GraphicsContext.Shading.linearGradient(Gradient(colors: colors),
                    startPoint: .zero, endPoint: CGPoint(x: width, y: 0))
                let strength = 0.44 + 0.56 * intensity
                for band in 0..<2 {
                    let shift = Double(band) * 2.7
                    let base = 0.4 * sin(t * 0.4 + shift)
                    var lines = Array(repeating: Path(), count: 21)
                    for column in 0...100 {
                        let u = Double(column) / 100
                        let envelope = 0.48 + 0.52 * sin(u * .pi)
                        let theta = 7.4 * u + base + shift
                        let center = 0.50 + 0.25 * strength * sin(theta - 0.95)
                        let radius = (0.09 + 0.10 * intensity) * cos(theta * 1.13 + 0.6 * sin(t * 0.5))
                        let twist = 0.095 * sin(12 * u - t * 0.3 + shift)
                        for i in lines.indices {
                            let v = Double(i - 10) / 10
                            let y = center + envelope * (radius * v + twist * (1 - v * v))
                            let point = CGPoint(x: width * u, y: height * y)
                            if column == 0 { lines[i].move(to: point) } else { lines[i].addLine(to: point) }
                        }
                    }
                    context.opacity = 1
                    let middle = lines[10]
                    context.drawLayer { glow in
                        glow.addFilter(.blur(radius: 12))
                        glow.opacity = dark ? 0.44 : 0.26
                        glow.stroke(middle, with: shade, lineWidth: 14)
                    }
                    for i in lines.indices {
                        let rim = i == 0 || i == 20
                        context.opacity = rim ? 0.98 : (dark ? 0.50 : 0.36)
                        context.stroke(lines[i], with: shade, lineWidth: rim ? 1.25 : 0.65)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
