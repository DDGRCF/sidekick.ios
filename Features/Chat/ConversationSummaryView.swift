import SwiftUI

struct SummaryPreferences: View {
    @AppStorage("summary.automatic") private var automatic = false
    @AppStorage("summary.pauseLowPower") private var pauseLowPower = true

    var body: some View {
        Form {
            Section {
                if let reason = LocalSummaryEngine.unavailableReason {
                    Label("本机摘录", systemImage: "text.quote")
                    Text(reason + " 当前使用最近的有效请求和回复原文。")
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    Label("Apple 设备端模型", systemImage: "cpu")
                    Text("使用系统模型在本机生成中文标题和概要。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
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
                    Text(verbatim: store.title(key, fallback: original)).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Image(systemName: "chevron.down").font(.caption2).foregroundStyle(.secondary)
                }
                if let remote {
                    HStack(spacing: 5) {
                        Circle().fill(remote.connected ? Color.mint : Color.secondary).frame(width: 6, height: 6)
                        Text(verbatim: remote.entry.folder ?? remote.entry.tool)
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
            await store.refresh(key, messages: messages, mode: .automatic)
        }
        .sheet(isPresented: $presenting) {
            ConversationSummaryView(store: store, key: key, loaded: { remote?.timeline.messages ?? messages }) {
                remote?.timeline.messages ?? messages
            }
        }
    }
}

struct ConversationSummaryView: View {
    let store: SummaryStore
    let key: String
    let loaded: @MainActor () -> [ChatMessage]?
    let source: @MainActor () async throws -> [ChatMessage]
    @Environment(\.dismiss) private var dismiss
    @State private var reading = false
    @State private var failed = false
    @State private var refreshID = 0
    @State private var handledID = -1
    @State private var mode: SummaryStore.Mode = .full
    @Environment(\.scenePhase) private var scenePhase
    @State private var copiedAt: Int?
    private var copied: Bool { copiedAt != nil }

    private func checkClipboard() {
        if let copiedAt, copiedAt != UIPasteboard.general.changeCount { self.copiedAt = nil }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let report = store.records[key] {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(verbatim: report.title).font(.title2.bold()).accessibilityIdentifier("summaryTitle")
                            HStack(spacing: 6) {
                                Label(report.generated ? "Apple 设备端模型" : "本机摘录",
                                      systemImage: report.generated ? "cpu" : "text.quote")
                                Text("·")
                                Text(report.updated, style: .relative)
                            }
                            .font(.footnote).foregroundStyle(.secondary)
                            if store.progress[key] == nil && !reading { updates(report) }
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
                        HStack {
                            Label("端侧模型设置", systemImage: "cpu")
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption)
                        }.frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .foregroundStyle(SidekickStyle.accent)
                }
                .frame(maxWidth: SidekickStyle.readingWidth, alignment: .leading)
                .padding(22)
            }
            .navigationTitle("对话概要").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }.accessibilityIdentifier("closeSummary")
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    if let record = store.records[key] {
                        Button(copied ? "已复制" : "复制概要", systemImage: copied ? "checkmark" : "doc.on.doc") {
                            UIPasteboard.general.string = record.markdown
                            copiedAt = UIPasteboard.general.changeCount
                        }
                        .accessibilityIdentifier("copySummary")
                    }
                    if store.progress[key] != nil {
                        Button("停止生成", systemImage: "stop.fill") { store.cancel(key) }
                    } else {
                        Button("刷新标题和概要", systemImage: "arrow.clockwise") { refresh(.full) }
                            .accessibilityIdentifier("refreshSummary").disabled(reading)
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIPasteboard.changedNotification)) { _ in
                checkClipboard()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { checkClipboard() }
            }
            .onChange(of: store.records[key]?.updated) { _, _ in copiedAt = nil }
            .task(id: refreshID) {
                guard handledID != refreshID else { return }
                handledID = refreshID
                store.load(key)
                guard refreshID > 0 || store.records[key] == nil else { return }
                reading = true
                failed = false
                defer { reading = false }
                do {
                    let messages = try await source()
                    guard !Task.isCancelled else { return }
                    await store.refresh(key, messages: messages, mode: mode)
                } catch { failed = true }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(SidekickStyle.paper)
        .presentationDragIndicator(.visible)
    }

    private func refresh(_ requested: SummaryStore.Mode) {
        mode = requested
        refreshID += 1
        copiedAt = nil
    }

    @ViewBuilder private func updates(_ report: ConversationSummary) -> some View {
        let pending = loaded().map { report.pendingCount(in: $0) }
        if pending != 0 {
            HStack {
                if let pending {
                    Text("另有 \(pending) 条已加载的新消息")
                } else {
                    Text("已读取本机缓存")
                }
                Spacer()
                Button("增量更新") { refresh(.incremental) }
                    .fontWeight(.semibold).frame(minHeight: 44)
                    .accessibilityIdentifier("incrementSummary")
            }
            .font(.footnote)
            .padding(.horizontal, 12)
            .background(SidekickStyle.prompt, in: .rect(cornerRadius: 12))
        }
    }

    @ViewBuilder private func section(_ name: String, _ text: String) -> some View {
        if !text.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(name).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                MessageProse(source: text, term: "")
            }
        }
    }
}
