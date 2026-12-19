import SwiftUI

struct SummaryPreferences: View {
    @AppStorage("summary.automatic") private var automatic = false
    @AppStorage("summary.pauseLowPower") private var pauseLowPower = true

    var body: some View {
        Form {
            Section {
                Label(LocalSummaryEngine.available ? "Apple 设备端模型" : "本机摘录",
                      systemImage: LocalSummaryEngine.available ? "cpu" : "text.quote")
                Text(LocalSummaryEngine.available
                     ? "系统模型在本机生成中文标题和概要，无需额外下载应用模型。"
                     : "系统模型暂不可用。将直接摘取最近的有效请求和回复。")
                    .font(.footnote).foregroundStyle(.secondary)
            } header: { Text("本机处理") }
            Section {
                Toggle("自动更新标题和概要", isOn: $automatic)
                Toggle("低电量模式下暂停", isOn: $pauseLowPower).disabled(!automatic)
            } footer: {
                Text("只整理当前对话。回复完成后自动更新，结果保存在此设备上。点对话标题可查看和刷新。")
            }
        }
        .navigationTitle("端侧模型").navigationBarTitleDisplayMode(.inline)
    }
}

struct ConversationHeading: View {
    let store: SummaryStore
    let key: String
    let original: String
    let remote: RemoteChat?
    let messages: [ChatMessage]
    @State private var presenting = false
    @AppStorage("summary.automatic") private var automatic = false
    @AppStorage("summary.pauseLowPower") private var pauseLowPower = true
    @Environment(\.scenePhase) private var phase
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    private var ready: Bool {
        automatic && phase == .active && !(pauseLowPower && lowPower) &&
        remote?.running != true && remote?.loading != true && !messages.isEmpty
    }

    var body: some View {
        Button { presenting = true } label: {
            VStack(spacing: 2) {
                HStack(spacing: 4) {
                    Text(verbatim: store.titles[key] ?? original).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Image(systemName: "chevron.down").font(.caption2).foregroundStyle(.secondary)
                }
                if let remote {
                    HStack(spacing: 5) {
                        Circle().fill(remote.connected ? Color.mint : Color.secondary).frame(width: 6, height: 6)
                        Text(verbatim: (remote.entry.cwd as NSString).lastPathComponent)
                            .lineLimit(1).truncationMode(.middle)
                    }.font(.caption.monospaced()).foregroundStyle(.secondary)
                }
            }.frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityIdentifier("conversationSummary")
        .accessibilityHint("查看本机对话概要")
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name.NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .task(id: "\(key)/\(ready)/\(remote?.timeline.revision ?? 0)") {
            guard ready else { return }
            do { try await Task.sleep(for: .milliseconds(700)) } catch { return }
            await store.refresh(key, messages: messages, automatic: true)
        }
        .sheet(isPresented: $presenting) {
            ConversationSummaryView(store: store, key: key) { remote?.timeline.messages ?? messages }
        }
    }
}

struct ConversationSummaryView: View {
    let store: SummaryStore
    let key: String
    let source: @MainActor () async throws -> [ChatMessage]
    @Environment(\.dismiss) private var dismiss
    @State private var reading = false
    @State private var failed = false
    @State private var refreshID = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let report = store.records[key] {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(verbatim: report.title).font(.title2.bold()).accessibilityIdentifier("summaryTitle")
                            Text((report.generated ? "Apple 设备端模型" : "本机摘录") + " · " + report.updated.formatted())
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        section(report.generated ? "已完成进展" : "最近请求", report.progress)
                        section(report.generated ? "当前状态" : "最近回复", report.status)
                        if !report.files.isEmpty { section("提及文件", report.files.joined(separator: "\n")) }
                    }
                    if let partial = store.progress[key] {
                        HStack { ProgressView(); Text("正在整理本次对话").font(.subheadline) }
                        Text(verbatim: partial).foregroundStyle(.secondary)
                    } else if reading {
                        ProgressView("正在读取对话…")
                    }
                    if failed { Text("无法读取这段对话，已保留原有记录。").foregroundStyle(.secondary) }
                    if let error = store.errors[key] { Text(error).foregroundStyle(.secondary) }
                    Divider()
                    NavigationLink { SummaryPreferences() } label: {
                        Label("端侧模型设置", systemImage: "cpu")
                    }
                    Text("标题和概要一起更新。仅处理当前对话最近的文字，不上传到其他模型服务。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .frame(maxWidth: SidekickStyle.readingWidth, alignment: .leading)
                .padding(22)
            }
            .navigationTitle("对话概要").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }.accessibilityIdentifier("closeSummary")
                }
                ToolbarItem(placement: .primaryAction) {
                    if store.progress[key] != nil {
                        Button("停止生成", systemImage: "stop.fill") { store.cancel(key) }
                    } else {
                        Button("刷新标题和概要", systemImage: "arrow.clockwise") { refreshID += 1 }
                            .accessibilityIdentifier("refreshSummary").disabled(reading)
                    }
                }
            }
            .task(id: refreshID) {
                store.load(key)
                guard refreshID > 0 || store.records[key] == nil else { return }
                reading = true
                failed = false
                defer { reading = false }
                do {
                    let messages = try await source()
                    guard !Task.isCancelled else { return }
                    await store.refresh(key, messages: messages)
                } catch { failed = true }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder private func section(_ name: String, _ text: String) -> some View {
        if !text.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(name).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Text(verbatim: text).lineSpacing(5).textSelection(.enabled)
            }
        }
    }
}
