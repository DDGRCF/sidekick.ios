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
    private var palette: ReasoningPalette { ReasoningPalette(scheme: scheme, scale: scale, level: displayed) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text("思考强度").font(.subheadline.weight(.semibold)).fixedSize()
                Spacer(minLength: 4)
                badge
            }
            .accessibilityHidden(scale.levels.count > 1)
            if scale.levels.count > 1 {
                slider
                ViewThatFits(in: .horizontal) {
                    labels
                    ScrollView(.horizontal) { labels }.scrollIndicators(.hidden)
                }
            } else if let only = scale.levels.first, only != selected {
                Button("切换至" + ReasoningScale.label(only)) { select(only) }.disabled(locked)
            }
        }
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 6)
        .background(SidekickStyle.surface, in: .rect(cornerRadius: 18))
        .onChange(of: displayed) { _, _ in if drag != nil { feedback += 1 } }
        .sensoryFeedback(.selection, trigger: feedback)
    }

    private var badge: some View {
        let style = palette
        return HStack(spacing: 6) {
            Circle().fill(style.accent).frame(width: 6, height: 6)
            Text(verbatim: displayed.isEmpty ? "未指定" : displayed)
                .font(.system(.footnote, design: .monospaced, weight: .semibold))
                .lineLimit(1).truncationMode(.middle)
        }
        .foregroundStyle(style.accent)
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(style.accent.opacity(style.off ? 0.08 : (style.dark ? 0.14 : 0.11)), in: Capsule())
        .overlay { Capsule().strokeBorder(style.accent.opacity(style.off ? 0.24 : 0.42), lineWidth: 0.75) }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: displayed)
    }

    private var slider: some View {
        GeometryReader { geometry in
            ReasoningTrack(position: position, dragging: drag != nil, stops: scale.levels.count, palette: palette)
                .frame(width: geometry.size.width, height: geometry.size.height)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .updating($drag) { value, state, _ in
                        guard !locked else { return }
                        state = fraction(value, width: geometry.size.width)
                    }
                    .onEnded { value in
                        select(scale.value(at: fraction(value, width: geometry.size.width)))
                    })
        }
        .frame(height: 48)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("思考强度")
        .accessibilityValue(ReasoningScale.label(displayed))
        .accessibilityIdentifier("reasoningSlider")
        .accessibilityAdjustableAction { direction in
            select(scale.adjacent(to: selected, step: direction == .increment ? 1 : -1))
        }
        .disabled(locked)
    }

    private var labels: some View {
        HStack(spacing: 0) {
            ForEach(scale.levels, id: \.self) { level in
                let active = level == displayed
                let align: Alignment = level == scale.levels.first ? .leading : (level == scale.levels.last ? .trailing : .center)
                Button {
                    if level != selected { feedback += 1 }
                    select(level)
                } label: {
                    Text(verbatim: level)
                        .font(.system(.caption, design: .monospaced, weight: active ? .semibold : .medium))
                        .foregroundStyle(active ? palette.accent : Color.secondary)
                        .fixedSize()
                        .padding(.horizontal, 2)
                        .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44, alignment: align)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).disabled(locked)
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityIdentifier("reasoning-" + level)
            }
        }
    }

    private func fraction(_ value: DragGesture.Value, width: CGFloat) -> Double {
        scale.dragPosition(selected: selected, start: Double(value.startLocation.x),
                           location: Double(value.location.x), width: Double(width))
    }

    private func select(_ value: String?) {
        guard let value, !locked, selected != value else { return }
        commit(value)
    }
}
