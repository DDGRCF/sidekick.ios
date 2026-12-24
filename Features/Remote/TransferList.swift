import SwiftUI
import UniformTypeIdentifiers

struct TransferList: View {
    let chat: RemoteChat
    let space: RemoteWorkspace
    private enum Scope { case attachments, downloads, uploads }
    @State private var scope = Scope.attachments
    @State private var query = ""
    @State private var downloads: [DownloadItem] = []
    @State private var failure: String?

    @State private var batch = DownloadBatch()
    @Binding var worker: Task<Void, Never>?
    @State private var selection: [DownloadItem] = []
    @State private var picking = false

    var body: some View {
        Picker("范围", selection: $scope) {
            Text("会话附件").tag(Scope.attachments)
            Text("下载记录").tag(Scope.downloads)
            Text("本次上传").tag(Scope.uploads)
        }.pickerStyle(.segmented)
            .disabled(worker != nil)
            .task { if worker == nil { load() } }
            .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { result in
                switch result {
                case .success(let folder):
                    worker = Task {
                        defer { worker = nil }
                        await batch.run(selection, chat: chat, folder: folder)
                        for item in batch.completed {
                            downloads.removeAll { $0.id == item.id }
                            downloads.insert(item, at: 0)
                        }
                        downloads = Array(downloads.prefix(100))
                    }
                case .failure(let error): chat.error = error.localizedDescription
                }
            }
        TextField("搜索文件名", text: $query)
            .disabled(worker != nil)
            .autocorrectionDisabled().accessibilityIdentifier("transferSearch")
        switch scope {
        case .attachments:
            let items = DownloadItem.attachments(in: chat.timeline.messages) { chat.timeline.attachments[$0]?.size ?? 0 }
            if let failure {
                Text(failure).foregroundStyle(.secondary)
                Button("重试读取下载记录") { load() }
            } else {
                batchActions(DownloadItem.pending(items, query: query, history: downloads))
            }
            files(items, footer: NSLocalizedString("批量下载只保存筛选结果中没有匹配记录的附件。关闭面板会停止后续下载，已保存的文件会保留。", comment: ""))
        case .downloads:
            if let failure {
                Text(failure).foregroundStyle(.secondary)
                Button("重试") { load() }
            } else {
                files(downloads, footer: space.account.library == nil ? NSLocalizedString("仅保留本次会话的记录。", comment: "") :
                    NSLocalizedString("此工作站最近 100 条下载记录。点按重新下载，左滑仅移除本机记录。", comment: ""))
            }
        case .uploads:
            let uploads = chat.transfers.filter { $0.uploading && matches($0.name) }
            Section {
                if uploads.isEmpty { empty }
                ForEach(uploads) { item in
                    Button {
                        chat.draft += (chat.draft.isEmpty ? "" : "\n") + "@" + item.reference + " "
                        chat.panel = nil
                    } label: {
                        Label(item.name, systemImage: "quote.opening").lineLimit(2).truncationMode(.middle)
                    }.disabled(chat.busy || !chat.canWrite)
                }
            } footer: { Text("点按将上传路径引用到草稿。离开会话后清除。") }
        }
    }

    @ViewBuilder private func batchActions(_ pending: [DownloadItem]) -> some View {
        if worker != nil {
            let count = batch.completed.count + batch.failed.count
            ProgressView(value: Double(count), total: Double(max(1, batch.total))) {
                Text(batch.current).lineLimit(1).truncationMode(.middle)
            } currentValueLabel: { Text("\(count) / \(batch.total)") }
            Button("取消下载", role: .cancel) { worker?.cancel() }
        } else {
            if batch.total > 0 {
                let summary = String(format: NSLocalizedString("已保存 %1$@ 个，失败 %2$@ 个", comment: ""), "\(batch.completed.count)", "\(batch.failed.count)")
                Text(batch.cancelled ? String(format: NSLocalizedString("已取消 · %@", comment: ""), summary) : summary)
                    .monospacedDigit()
                    .foregroundStyle(batch.failed.isEmpty ? (batch.cancelled ? .secondary : .primary) : .orange)
                if let issue = batch.issue { Text(issue).font(.footnote).foregroundStyle(.secondary) }
            }
            if !pending.isEmpty {
                Button(String(format: NSLocalizedString("批量下载（%1$@）", comment: ""), "\(pending.count)"), systemImage: "folder.badge.plus") {
                    selection = pending
                    picking = true
                }.disabled(!chat.connected || chat.busy).accessibilityIdentifier("batchDownload")
                let failed = Set(batch.failed.map(\.id))
                let retries = pending.filter { failed.contains($0.id) }
                if !retries.isEmpty {
                    Button(String(format: NSLocalizedString("重试失败项（%1$@）", comment: ""), "\(retries.count)")) {
                        selection = retries
                        picking = true
                    }.disabled(!chat.connected || chat.busy)
                }
            }
        }
    }

    private var empty: some View {
        Text(query.isEmpty ? NSLocalizedString("暂无文件", comment: "") : NSLocalizedString("没有匹配的文件", comment: "")).foregroundStyle(.secondary)
    }

    private func matches(_ name: String) -> Bool {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return term.isEmpty || name.localizedCaseInsensitiveContains(term)
    }

    private func files(_ items: [DownloadItem], footer: String) -> some View {
        let rows = items.filter { matches($0.name) }
        return Section {
            if rows.isEmpty { empty }
            ForEach(rows) { item in
                Button {
                    chat.panel = nil
                    chat.download(item.id, name: item.name, expected: item.hash, reload: scope == .downloads)
                } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(item.name).lineLimit(2).truncationMode(.middle)
                            if item.size > 0 {
                                Text(ByteCountFormatter.string(fromByteCount: Int64(item.size), countStyle: .file))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            if let date = item.downloadedAt {
                                Text(date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Image(systemName: scope == .downloads ? "arrow.clockwise" : "arrow.down.circle")
                    }
                }
                .accessibilityIdentifier("attachment-" + item.id)
                .disabled(chat.busy || !chat.connected || worker != nil)
                .swipeActions {
                    if scope == .downloads, let library = space.account.library {
                        Button("移除记录", role: .destructive) {
                            do {
                                try library.removeDownload(item.id, station: space.station.id)
                                downloads.removeAll { $0.id == item.id }
                            } catch { failure = error.localizedDescription }
                        }
                    }
                }
            }
        } footer: { Text(footer) }
    }

    private func load() {
        failure = nil
        do {
            if let library = space.account.library {
                downloads = try library.downloads(station: space.station.id)
            } else {
                var seen = Set<String>()
                downloads = chat.transfers.filter { !$0.uploading && seen.insert($0.reference).inserted }
                    .map { DownloadItem(id: $0.reference, name: $0.name, hash: $0.hash, size: $0.total) }
            }
        } catch { failure = error.localizedDescription }
    }
}
