import SwiftUI
import PhotosUI
import QuickLook
import UniformTypeIdentifiers

struct AttachmentSelection: Identifiable {
    let id = UUID()
    var files: [URL] = []
    var photos: [PhotosPickerItem] = []
}

struct AttachmentReview: View {
    let chat: RemoteChat
    let selection: AttachmentSelection
    @Environment(\.dismiss) private var dismiss
    @State private var files: [PreviewFile] = []
    @State private var errors: [String] = []
    @State private var preview: URL?
    @State private var loading = true
    @State private var started = false
    @State private var uploading = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(files) { item in
                        HStack(spacing: 8) {
                            Button {
                                preview = item.url
                            } label: {
                                AttachmentLabel(name: item.name, size: item.size, thumbnail: nil)
                            }.buttonStyle(.plain)
                            Button("移除", systemImage: "xmark.circle.fill") {
                                files.removeAll { $0.id == item.id }
                            }
                            .labelStyle(.iconOnly).buttonStyle(.borderless).foregroundStyle(.secondary)
                            .frame(width: 44, height: 44).accessibilityLabel(String(format: NSLocalizedString("移除 %@", comment: ""), item.name))
                        }.disabled(uploading)
                    }
                    if loading { ProgressView("正在准备预览…") }
                    if files.isEmpty && !loading { Text("没有待上传的附件").foregroundStyle(.secondary) }
                } footer: {
                    Text("点文件名查看预览。确认后上传到工作区并把路径插入草稿，仍需点发送。")
                }
                ForEach(errors.indices, id: \.self) { i in
                    Text(verbatim: errors[i]).font(.footnote).foregroundStyle(.red)
                }
                if uploading, let progress = chat.progress {
                    Section {
                        ProgressView(value: Double(progress.completed), total: Double(max(progress.total, 1))) {
                            Text(verbatim: progress.name)
                        }
                        Button("取消上传") { chat.cancelTransfer() }
                            .disabled(progress.committing || progress.cancelled)
                    }
                }
                Button(String(format: NSLocalizedString("上传并引用（%1$@）", comment: ""), "\(files.count)")) { upload() }
                    .disabled(loading || files.isEmpty || chat.busy || !chat.canWrite || uploading)
            }
            .navigationTitle("确认附件")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }.disabled(uploading)
                }
            }
            .quickLookPreview($preview)
            .task { await prepare() }
        }
        .interactiveDismissDisabled(uploading)
    }

    private func prepare() async {
        guard !started else { return }
        started = true
        defer { loading = false }
        for url in selection.files {
            guard !Task.isCancelled else { return }
            do {
                let copy = try await Task.detached(priority: .userInitiated) { try PreviewFile.copy(from: url) }.value
                if !Task.isCancelled { files.append(copy) }
            } catch { errors.append(url.lastPathComponent + " · " + error.localizedDescription) }
        }
        for (index, photo) in selection.photos.enumerated() {
            guard !Task.isCancelled else { return }
            let name = "Photo-\(index + 1)." + (photo.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg")
            do {
                guard let data = try await photo.loadTransferable(type: Data.self) else { throw LinkError.invalid }
                let copy = try await Task.detached(priority: .userInitiated) { try PreviewFile(data: data, name: name) }.value
                if !Task.isCancelled { files.append(copy) }
            } catch { errors.append(name + " · " + error.localizedDescription) }
        }
    }

    private func upload() {
        guard chat.canWrite, !chat.busy, !uploading else { return }
        chat.perform {
            uploading = true
            defer { uploading = false; chat.progress = nil }
            while let file = files.first {
                chat.progress = FileTransfer(name: file.name, uploading: true)
                do {
                    let data = try await Task.detached(priority: .userInitiated) { try Data(contentsOf: file.url) }.value
                    try await chat.transfer(data, name: file.name)
                    files.removeFirst()
                } catch is CancellationError { return }
                catch {
                    errors.append(file.name + " · " + error.localizedDescription)
                    return
                }
            }
            dismiss()
        }
    }
}

struct AttachmentLabel: View {
    let name: String
    let size: Int
    let thumbnail: Data?

    private var icon: String {
        let type = UTType(filenameExtension: (name as NSString).pathExtension) ?? .data
        if type.conforms(to: .image) { return "photo" }
        if type.conforms(to: .movie) { return "film" }
        if type.conforms(to: .audio) { return "waveform" }
        if type.conforms(to: .pdf) { return "doc.richtext" }
        return "doc"
    }

    var body: some View {
        HStack(spacing: 12) {
            if let thumbnail, let image = UIImage(data: thumbnail) {
                Image(uiImage: image).resizable().scaledToFill().frame(width: 44, height: 44)
                    .clipShape(.rect(cornerRadius: 7))
            } else {
                Image(systemName: icon).font(.body).foregroundStyle(SidekickStyle.accent)
                    .frame(width: 32, height: 40)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: name).lineLimit(1).truncationMode(.middle)
                if size > 0 {
                    Text(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 44).contentShape(Rectangle())
    }
}
