import SwiftUI

/// Ambient motion is confined to the track. There is no animation timer offscreen.
struct ReasoningTrack: View {
    let intensity: Double
    let dragging: Bool
    let stops: Int
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var visible = false

    var body: some View {
        let still = reduceMotion || phase != .active || !visible
        TimelineView(.animation(minimumInterval: dragging ? 1.0 / 60 : 1.0 / 30, paused: still)) { frame in
            let seconds = still ? 0 : frame.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                draw(in: &context, size: size, time: seconds, still: still)
            }
        }
        .onScrollVisibilityChange(threshold: 0.01) { visible = $0 }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, time: Double, still: Bool) {
        let w = Double(size.width)
        let h = Double(size.height)
        let x = h / 2 + (w - h) * intensity
        let track = Path(CGRect(origin: .zero, size: size))
        let dark = scheme == .dark
        let base = Gradient(colors: dark ? [
            Color(red: 0.09, green: 0.22, blue: 0.34),
            Color(red: 0.18, green: 0.32, blue: 0.54),
            Color(red: 0.26, green: 0.25, blue: 0.60),
            SidekickStyle.ink
        ] : [
            Color(red: 0.51, green: 0.72, blue: 1),
            Color(red: 0.48, green: 0.56, blue: 0.98),
            Color(red: 0.40, green: 0.33, blue: 0.86),
            SidekickStyle.ink
        ])
        context.fill(track, with: .linearGradient(base, startPoint: .zero, endPoint: CGPoint(x: w, y: h * 0.3)))
        let drift = sin(time * 0.65)
        Self.glow(&context, x: w * (0.26 + 0.14 * drift), y: h * 0.27,
                  radius: w * 0.34, color: dark ? .mint.opacity(0.26) : .white.opacity(0.36))
        Self.glow(&context, x: w * (0.69 + 0.12 * cos(time * 0.51)), y: h * 1.1,
                  radius: w * 0.28, color: .purple.opacity(0.18 + intensity * 0.21))
        Self.glow(&context, x: x, y: h * 0.5, radius: h * 1.4,
                  color: .mint.opacity(dragging && !still ? 0.50 : 0.16))

        let light = dark ? Color(red: 0.61, green: 0.99, blue: 0.87) : .white
        let speed = 0.035
        let count = max(12, min(36, Int(w / 16)))
        for i in 0..<count {
            let seed = Double(i)
            let u = (seed * 0.618034 + time * speed).truncatingRemainder(dividingBy: 1)
            let px = u * w
            let py = h * (0.50 + 0.13 * sin(seed * 4.7 + time * 0.9) + 0.07 * cos(seed * 2.1 - time))
            let pulse = 0.5 + 0.5 * sin(seed * 13.41 + time * 1.8)
            let edge = min(1, min(u, 1 - u) * 12)
            let alpha = (0.21 + 0.55 * pulse) * edge * (px < x ? 1.0 : 0.46)
            let r = 0.65 + 0.95 * pulse
            Self.glow(&context, x: px, y: py, radius: 4 * r, color: light.opacity(alpha * 0.49))
            let dot = CGRect(x: px - r, y: py - r, width: r * 2, height: r * 2)
            context.fill(Path(ellipseIn: dot), with: .color(light.opacity(alpha)))
        }
        if stops > 1 && stops <= 12 {
            for index in 0..<stops {
                let markX = h / 2 + (w - h) * Double(index) / Double(stops - 1)
                let tick = CGRect(x: markX - 1, y: h * 0.77, width: 2, height: 5)
                context.fill(Path(roundedRect: tick, cornerRadius: 1), with: .color(.white.opacity(0.68)))
            }
        }
    }

    private static func glow(_ context: inout GraphicsContext, x: Double, y: Double, radius: Double, color: Color) {
        let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
        let gradient = Gradient(colors: [color, color.opacity(0)])
        context.fill(Path(ellipseIn: rect), with: .radialGradient(gradient,
                     center: CGPoint(x: x, y: y), startRadius: 0, endRadius: radius))
    }
}
