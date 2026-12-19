import SwiftUI

/// The same five stops and off state as Android's RuntimeControls.
struct ReasoningPalette {
    let colors: [Color]
    let accent: Color
    let off: Bool
    let dark: Bool

    init(scheme: ColorScheme, scale: ReasoningScale, level: String) {
        dark = scheme == .dark
        let stops = dark ? [0x5EEAD4, 0x38BDF8, 0x4F8BFF, 0xFDBA74, 0xFB7185]
                         : [0x0D9488, 0x0284C7, 0x2563EB, 0xEA580C, 0xE11D48]
        let spectrum = stops.map { Self.rgb($0) }
        colors = spectrum
        if let fraction = scale.colorPosition(of: level) {
            let position = fraction * Double(spectrum.count - 1)
            let lower = min(Int(position), spectrum.count - 2)
            accent = spectrum[lower].mix(with: spectrum[lower + 1], by: position - Double(lower))
            off = false
        } else {
            accent = Self.rgb(0x64748B)
            off = true
        }
    }

    private static func rgb(_ hex: Int) -> Color {
        Color(red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

struct ReasoningTrack: View {
    let position: Double?
    let dragging: Bool
    let stops: Int
    let palette: ReasoningPalette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var visible = false

    var body: some View {
        GeometryReader { geometry in
            let inset = CGFloat(ReasoningScale.inset)
            let travel = max(1, geometry.size.width - 2 * inset)
            let x = inset + travel * CGFloat(position ?? 0)
            let center = geometry.size.height / 2
            let enabled = !palette.off && position != nil
            ZStack(alignment: .topLeading) {
                groove(width: travel + CGFloat(ReasoningScale.thumbWidth), fill: enabled ? x - 10 : 0)
                    .position(x: geometry.size.width / 2, y: center)
                ForEach(0..<stops, id: \.self) { index in
                    let tick = inset + travel * CGFloat(index) / CGFloat(max(1, stops - 1))
                    Circle()
                        .fill(enabled && tick < x ? Color.white.opacity(0.55) : Color.primary.opacity(0.25))
                        .frame(width: 3.2, height: 3.2)
                        .opacity(position != nil && abs(tick - x) < 11.5 ? 0 : 1)
                        .position(x: tick, y: center)
                }
                if position != nil {
                    thumb.position(x: x, y: center)
                }
            }
            .animation(reduceMotion || dragging ? nil : .spring(response: 0.27, dampingFraction: 0.78), value: position)
            .animation(reduceMotion ? nil : .spring(response: 0.2, dampingFraction: 0.82), value: dragging)
        }
        .onScrollVisibilityChange(threshold: 0.01) { visible = $0 }
    }

    private func groove(width: CGFloat, fill: CGFloat) -> some View {
        let still = reduceMotion || phase != .active || !visible || fill <= 0
        let height: CGFloat = dragging && !reduceMotion ? 12 : 10
        return Capsule()
            .fill(Color.primary.opacity(palette.dark ? 0.08 : 0.07))
            .overlay(alignment: .leading) {
                LinearGradient(colors: palette.colors, startPoint: .leading, endPoint: .trailing)
                    .overlay {
                        if !still {
                            TimelineView(.animation(minimumInterval: 1.0 / 30)) { frame in
                                let elapsed = frame.date.timeIntervalSinceReferenceDate
                                let progress = elapsed.truncatingRemainder(dividingBy: 4.4) / 4.4
                                LinearGradient(colors: [.clear, .white.opacity(palette.dark ? 0.16 : 0.22), .clear],
                                               startPoint: .leading, endPoint: .trailing)
                                    .frame(width: width * 0.52)
                                    .position(x: width * CGFloat(1.9 * progress - 0.45), y: height / 2)
                            }
                        }
                    }
                    .mask(alignment: .leading) { Rectangle().frame(width: fill) }
            }
            .clipShape(Capsule())
            .overlay { Capsule().strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.5) }
            .frame(width: width, height: height)
    }

    private var thumb: some View {
        Capsule()
            .fill(palette.dark ? Color(red: 0.945, green: 0.961, blue: 0.976) : .white)
            .overlay {
                Capsule().stroke(palette.accent.opacity(palette.off ? 0.45 : 0.9), lineWidth: dragging ? 1.8 : 1.4)
            }
            .frame(width: CGFloat(ReasoningScale.thumbWidth), height: 18)
            .shadow(color: .black.opacity(palette.dark ? 0.36 : 0.14), radius: 1, y: dragging ? 3 : 1.5)
            .shadow(color: palette.accent.opacity(palette.off ? 0 : 0.24), radius: dragging ? 9 : 5)
            .scaleEffect(dragging && !reduceMotion ? 1.12 : 1)
    }
}
