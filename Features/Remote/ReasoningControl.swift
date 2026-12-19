import SwiftUI

struct ReasoningControl: View {
    let scale: ReasoningScale
    let selected: String
    let locked: Bool
    let commit: (String) -> Void
    @GestureState private var drag: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var feedback = 0

    private var dark: Bool { scheme == .dark }
    private var position: Double? { drag ?? scale.position(of: selected) }
    private var displayed: String { drag.flatMap { scale.value(at: $0) } ?? selected }
    private var label: String { ReasoningScale.label(displayed) }
    private var accent: Color { dark ? Color(red: 0.65, green: 0.75, blue: 1) : .indigo }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("推理强度").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 9) {
                        Text(verbatim: label)
                            .font(.title.bold()).lineLimit(1).minimumScaleFactor(0.6)
                            .contentTransition(.opacity)
                        if !displayed.isEmpty && label != displayed {
                            Text(verbatim: displayed.uppercased())
                                .font(.system(.caption, design: .monospaced, weight: .medium))
                                .tracking(1.2).foregroundStyle(accent)
                        }
                    }
                }
                Spacer(minLength: 0)
                if let i = scale.levels.firstIndex(of: displayed), (2...9).contains(scale.levels.count) {
                    HStack(alignment: .bottom, spacing: 3) {
                        ForEach(scale.levels.indices, id: \.self) { index in
                            Capsule().fill(index <= i ? accent : Color.secondary.opacity(0.22))
                                .frame(width: 4, height: 7 + 18 * CGFloat(index + 1) / CGFloat(scale.levels.count))
                        }
                    }.accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 20).padding(.top, 18)

            ReasoningWave(intensity: position ?? 0.4).frame(height: 88)
            if !scale.levels.isEmpty {
                slider
                    .padding(.horizontal, 22)
                    .padding(.bottom, 16)
            } else {
                Text("当前工具未提供其他档位").font(.footnote).foregroundStyle(.secondary)
                    .padding(.horizontal, 20).padding(.bottom, 18)
            }
        }
        .background {
            LinearGradient(colors: dark
                           ? [Color(red: 0.085, green: 0.108, blue: 0.19), Color(red: 0.12, green: 0.10, blue: 0.21), Color(red: 0.08, green: 0.08, blue: 0.12)]
                           : [Color(red: 0.95, green: 0.98, blue: 1), Color(red: 0.93, green: 0.93, blue: 1), .white],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .clipShape(.rect(cornerRadius: 24))
        .overlay { RoundedRectangle(cornerRadius: 24).strokeBorder(accent.opacity(0.22), lineWidth: 1) }
        .onChange(of: displayed) { _, _ in if drag != nil { feedback += 1 } }
        .sensoryFeedback(.selection, trigger: feedback)
    }

    private var slider: some View {
        GeometryReader { geo in
            let travel: CGFloat = max(1, geo.size.width - 30)
            let x: CGFloat = 15 + travel * CGFloat(position ?? 0)
            ZStack(alignment: .topLeading) {
                Capsule().fill(Color.secondary.opacity(0.23))
                    .frame(width: travel, height: 5).offset(x: 15, y: 20)
                if position != nil {
                    Capsule().fill(LinearGradient(colors: [.cyan, .blue, .indigo, .purple],
                        startPoint: .leading, endPoint: .trailing))
                        .frame(width: travel, height: 5)
                        .mask(alignment: .leading) { Rectangle().frame(width: max(0, x - 15)) }
                        .offset(x: 15, y: 20)
                }
                ForEach(scale.levels.indices, id: \.self) { index in
                    let level = scale.levels[index]
                    let center = 15 + travel * CGFloat(scale.position(of: level) ?? 0)
                    Circle().fill(dark ? .white : Color.indigo).frame(width: 7, height: 7)
                        .position(x: center, y: 22.5)
                    if scale.levels.count <= 5 || index == 0 || index == scale.levels.count - 1 {
                        Text(verbatim: ReasoningScale.label(level))
                            .font(.caption.weight(displayed == level ? .semibold : .regular))
                            .foregroundStyle(displayed == level ? Color.primary : Color.secondary)
                            .lineLimit(1).minimumScaleFactor(0.65)
                            .frame(width: min(68, travel / CGFloat(max(1, min(scale.levels.count, 5))) + 6))
                            .position(x: center, y: 53)
                    }
                }
                if position != nil {
                    Circle().fill(.white)
                        .overlay { Circle().fill(LinearGradient(colors: [.cyan, .indigo], startPoint: .top, endPoint: .bottom)).padding(7) }
                        .shadow(color: .indigo.opacity(0.55), radius: 7, y: 2)
                        .frame(width: 28, height: 28)
                        .scaleEffect(drag != nil && !reduceMotion ? 1.13 : 1)
                        .position(x: x, y: 22.5)
                }
            }
            .frame(width: geo.size.width, height: 68, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .updating($drag) { value, state, _ in
                    guard !locked else { return }
                    state = min(1, max(0, Double((value.location.x - 15) / travel)))
                }
                .onEnded { value in
                    select(scale.value(at: Double((value.location.x - 15) / travel)))
                })
        }
        .frame(height: 68)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("推理强度")
        .accessibilityValue(label)
        .accessibilityIdentifier("reasoningSlider")
        .accessibilityAdjustableAction { direction in
            select(scale.adjacent(to: selected, step: direction == .increment ? 1 : -1))
        }
        .disabled(locked)
    }

    private func select(_ value: String?) {
        guard let value, !locked, selected != value else { return }
        commit(value)
    }
}
