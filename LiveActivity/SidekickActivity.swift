import ActivityKit
import SwiftUI
import WidgetKit

@main
struct SidekickActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SessionAttributes.self) { context in
            HStack(spacing: 14) {
                Image(systemName: context.state.phase.icon).font(.title2)
                    .foregroundStyle(color(context.state.phase)).frame(width: 42, height: 42)
                    .background(.white.opacity(0.09), in: .rect(cornerRadius: 13))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Docklet · " + context.attributes.tool).font(.caption).foregroundStyle(.white.opacity(0.75))
                    Text(label(context)).font(.headline)
                }
                Spacer()
                trailing(context)
            }
            .padding().foregroundStyle(.white)
            .activityBackgroundTint(Color(red: 0.07, green: 0.08, blue: 0.14))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.attributes.tool, systemImage: context.state.phase.icon)
                        .foregroundStyle(color(context.state.phase))
                }
                DynamicIslandExpandedRegion(.trailing) { trailing(context) }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(label(context)).font(.headline)
                        Spacer()
                        Text("Docklet").font(.caption).foregroundStyle(.secondary)
                    }.padding(.horizontal, 8)
                }
            } compactLeading: {
                Image(systemName: context.state.phase.icon).foregroundStyle(color(context.state.phase))
            } compactTrailing: {
                if context.isStale { Image(systemName: "clock") }
                else if context.state.pending > 0 { Text(String(context.state.pending)).foregroundStyle(.orange) }
                else if context.state.phase == .working { ProgressView().controlSize(.mini) }
                else { Image(systemName: context.state.phase.icon) }
            } minimal: {
                Image(systemName: context.isStale ? "clock" : context.state.phase.icon)
                    .foregroundStyle(color(context.state.phase))
            }.keylineTint(color(context.state.phase))
        }
    }

    private func label(_ context: ActivityViewContext<SessionAttributes>) -> String {
        context.isStale ? NSLocalizedString("打开应用刷新状态", comment: "") : context.state.phase.label
    }

    private func color(_ phase: SessionSignal) -> Color {
        phase.pending ? .orange : phase == .failed ? .red : .mint
    }

    @ViewBuilder private func trailing(_ context: ActivityViewContext<SessionAttributes>) -> some View {
        if context.isStale { Image(systemName: "clock") }
        else if context.state.pending > 0 {
            Text(context.state.pending == 1 ? NSLocalizedString("1 项", comment: "") : String(format: NSLocalizedString("%lld 项", comment: ""), context.state.pending))
                .font(.headline.monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(.orange)
        } else if context.state.phase == .working {
            Text(context.state.since, style: .timer).monospacedDigit().multilineTextAlignment(.trailing)
                .frame(maxWidth: 90)
        }
    }
}
