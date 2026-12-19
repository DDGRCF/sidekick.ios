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

    private var position: Double? { drag ?? scale.position(of: selected) }
    private var displayed: String { drag.flatMap { scale.value(at: $0) } ?? selected }
    private var label: String { ReasoningScale.label(displayed) }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Text("推理强度").font(.subheadline.weight(.medium))
                Spacer(minLength: 4)
                Text(verbatim: label).font(.subheadline.weight(.semibold))
                    .foregroundStyle(SidekickStyle.accent)
                    .lineLimit(1).truncationMode(.middle)
                    .contentTransition(.opacity)
            }
            .padding(.horizontal, 12)
            .accessibilityHidden(scale.levels.count > 1)
            if scale.levels.count > 1 {
                slider
            } else if let only = scale.levels.first, only != selected {
                Button("切换至" + ReasoningScale.label(only)) { select(only) }.disabled(locked)
            }
        }
        .padding(.vertical, 4)
        .onChange(of: displayed) { _, _ in if drag != nil { feedback += 1 } }
        .sensoryFeedback(.selection, trigger: feedback)
    }

    private var slider: some View {
        GeometryReader { geometry in
            let radius = geometry.size.height / 2
            let travel = max(1, geometry.size.width - 2 * radius)
            let center = radius + travel * CGFloat(position ?? 0)
            ZStack(alignment: .leading) {
                ReasoningTrack(intensity: position ?? 0.5, dragging: drag != nil, stops: scale.levels.count)
                    .overlay {
                        if !reduceMotion {
                            Circle().fill(Color.white.opacity(drag == nil ? 0 : 0.38))
                                .frame(width: radius * 1.6, height: radius * 1.6)
                                .blur(radius: 10)
                                .position(x: center, y: radius)
                                .animation(.easeOut(duration: 0.22), value: center)
                                .animation(.easeOut(duration: 0.16), value: drag != nil)
                        }
                    }
                    .clipShape(Capsule())
                if position != nil {
                    Circle().fill(scheme == .dark ? Color(red: 0.88, green: 0.94, blue: 1) : .white)
                        .overlay { TerminalMark(size: radius * 1.1, bare: true) }
                        .frame(width: radius * 1.68, height: radius * 1.68)
                        .shadow(color: .black.opacity(0.14), radius: 4, y: 2)
                        .scaleEffect(drag != nil && !reduceMotion ? 1.04 : 1)
                        .position(x: center, y: radius)
                        .animation(reduceMotion || drag != nil ? nil : .easeOut(duration: 0.16), value: center)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .contentShape(Capsule())
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .updating($drag) { value, state, _ in
                    guard !locked else { return }
                    state = fraction(value, size: geometry.size)
                }
                .onEnded { value in
                    select(scale.value(at: fraction(value, size: geometry.size)))
                })
        }
        .frame(height: 56)
        .padding(8)
        .background(SidekickStyle.surface, in: Capsule())
        .shadow(color: .black.opacity(scheme == .dark ? 0.15 : 0.065), radius: 6, y: 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("推理强度")
        .accessibilityValue(label)
        .accessibilityIdentifier("reasoningSlider")
        .accessibilityAdjustableAction { direction in
            select(scale.adjacent(to: selected, step: direction == .increment ? 1 : -1))
        }
        .disabled(locked)
    }

    private func fraction(_ value: DragGesture.Value, size: CGSize) -> Double {
        scale.dragPosition(selected: selected, start: Double(value.startLocation.x),
                           location: Double(value.location.x), width: Double(size.width), height: Double(size.height))
    }

    private func select(_ value: String?) {
        guard let value, !locked, selected != value else { return }
        commit(value)
    }
}
