import SwiftUI

struct SessionEntryRow: View {
    let entry: RemoteEntry
    let title: String
    var source: String?
    var activity = 0
    var selected = false
    var relatedCount = 0
    var openRelated: (() -> Void)?
    var openSummary: (() -> Void)?
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .headline) private var titleHeight: CGFloat = 21
    @ScaledMetric(relativeTo: .subheadline) private var detailHeight: CGFloat = 18

    var body: some View {
        let detail = entry.historyDetail(title: title, source: source)
        let time = entry.sessionID.isEmpty ? entry.historyTime() : ""
        HStack(spacing: 8) {
            Button(action: open) {
                HStack(spacing: 10) {
                    AgentIcon(tool: entry.tool).frame(width: 24)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 5) {
                            Text(verbatim: title).font(.headline)
                            if entry.terminal || entry.sourceKey != nil {
                                Image(systemName: symbol).font(.caption).foregroundStyle(.secondary)
                                    .accessibilityLabel(entry.terminal ? NSLocalizedString("终端", comment: "") : entry.relation == 1 ? NSLocalizedString("子任务", comment: "") : NSLocalizedString("分支", comment: ""))
                            }
                            SessionActivityMark(activity: activity)
                        }
                        .frame(minHeight: titleHeight)
                        HStack(spacing: 4) {
                            if entry.sessionID.isEmpty {
                                if detail.folder { Image(systemName: "folder").font(.footnote).accessibilityHidden(true) }
                                Text(verbatim: detail.text)
                            } else {
                                Text(verbatim: liveDetail).truncationMode(.middle)
                            }
                        }
                        .font(.subheadline).foregroundStyle(.secondary)
                        .frame(minHeight: detailHeight)
                    }
                    .lineLimit(textSize.isAccessibilitySize ? 2 : 1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if relatedCount == 0 && !time.isEmpty { metadata(time) }
                }
                .frame(minHeight: 48).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(Text(verbatim: entry.sessionID.isEmpty ? entry.tool : ""))
            .accessibilityIdentifier("open-" + entry.id)
            if relatedCount > 0, let openRelated {
                Button(action: openRelated) { metadata(time) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(format: NSLocalizedString("查看 %1$@ 条关联会话", comment: ""), "\(relatedCount)"))
                    .accessibilityValue(Text(verbatim: time))
                    .accessibilityIdentifier("related-" + entry.id)
            } else if let openSummary {
                Button(action: openSummary) {
                    Image(systemName: "text.alignleft").font(.body.weight(.medium)).foregroundStyle(.secondary)
                        .frame(width: 48, height: 48).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("查看对话概要")
                .accessibilityIdentifier("summary-" + entry.id)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 9)
        .background(selected ? SidekickStyle.surface : Color.clear, in: .rect(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(selected ? SidekickStyle.rule : .clear) }
    }

    private var liveDetail: String {
        let folder = entry.folder ?? ""
        let description = folder.isEmpty || folder == title ? entry.displayPreview : folder
        let detail = [entry.tool, description].filter { !$0.isEmpty && $0 != title }.joined(separator: " · ")
        return detail.isEmpty ? NSLocalizedString("暂无消息预览", comment: "") : detail
    }

    private var symbol: String {
        if entry.terminal { return "terminal" }
        return switch entry.relation {
        case 1: "list.bullet.indent"
        case 2: "arrow.triangle.branch"
        default: "text.bubble"
        }
    }

    private func metadata(_ time: String) -> some View {
        VStack(alignment: .trailing, spacing: 4) {
            Text(verbatim: time).foregroundStyle(.secondary).frame(minHeight: titleHeight)
            HStack(spacing: 4) {
                if relatedCount > 0 {
                    Image(systemName: "square.3.layers.3d").font(.footnote)
                    Text(verbatim: String(relatedCount))
                }
            }
            .foregroundStyle(SidekickStyle.accent)
            .frame(minHeight: detailHeight)
        }
        .font(.caption.weight(.medium)).monospacedDigit().lineLimit(1)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(minWidth: 48, minHeight: 48, alignment: .trailing)
        .fixedSize(horizontal: true, vertical: false).contentShape(Rectangle())
    }
}

private struct SessionActivityMark: View {
    let activity: Int

    var body: some View {
        Group {
            switch activity {
            case 2: ProgressView().controlSize(.mini).accessibilityLabel("生成中")
            case 3: Image(systemName: "hand.raised.fill").foregroundStyle(.orange).accessibilityLabel("待审批")
            case 4: Image(systemName: "questionmark.bubble.fill").foregroundStyle(SidekickStyle.accent).accessibilityLabel("待回答")
            case 5: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.red).accessibilityLabel("会话异常")
            default: EmptyView()
            }
        }
        .font(.caption).fixedSize()
    }
}
