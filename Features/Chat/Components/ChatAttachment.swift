import SwiftUI
import ImageIO
import QuickLookThumbnailing

struct ChatAttachment: View {
    let chat: RemoteChat?
    let id: String
    let name: String
    let hash: Data
    @Environment(\.scenePhase) private var scene
    @State private var visible = false
    @State private var loading = false
    @State private var failed = false
    @State private var cover: UIImage?
    @State private var excerpt: String?

    private var info: Timeline.Attachment? { chat?.timeline.attachments[id] }
    private var active: Bool { visible && scene == .active && chat?.connected == true }
    private var format: InlineMedia { info?.format ?? .file }

    var body: some View {
        Button { chat?.download(id, name: name, expected: hash) } label: {
            VStack(alignment: .leading, spacing: 6) {
                if let cover {
                    Image(uiImage: cover).resizable().scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: format == .image ? 360 : 208)
                        .clipShape(.rect(cornerRadius: 10))
                        .overlay {
                            if format == .video {
                                Image(systemName: "play.fill").padding(12).background(.regularMaterial, in: Circle())
                            }
                        }
                } else if let excerpt {
                    Group {
                        if format == .markdown {
                            MessageProse(source: excerpt, term: "").allowsHitTesting(false)
                        } else {
                            Text(verbatim: excerpt).font(.footnote.monospaced()).lineLimit(8)
                        }
                    }
                    .multilineTextAlignment(.leading).padding(12)
                    .frame(maxWidth: .infinity, maxHeight: 208, alignment: .topLeading)
                    .background(.primary.opacity(0.045), in: .rect(cornerRadius: 10))
                    .clipShape(.rect(cornerRadius: 10))
                }
                HStack(spacing: 8) {
                    AttachmentLabel(name: name, size: info?.size ?? 0, thumbnail: nil)
                    if loading { ProgressView().controlSize(.small) }
                    else if chat != nil {
                        Image(systemName: cover != nil || excerpt != nil ? "arrow.up.left.and.arrow.down.right" : "arrow.down.circle")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                if failed && cover == nil {
                    Text("预览未载入，点按打开原件").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(chat == nil ? NSLocalizedString("离线副本不包含附件", comment: "") : NSLocalizedString("打开原件", comment: ""))
        .accessibilityIdentifier(cover == nil && excerpt == nil ? "attachment" : "inlinePreview")
        .disabled(id.isEmpty || chat?.busy != false || chat?.connected != true)
        .onScrollVisibilityChange(threshold: format == .video ? 0.1 : 0.05) { visible = $0 }
        .task(id: active) {
            guard active else {
                loading = false
                cover = nil
                excerpt = nil
                return
            }
            await loadPreview()
        }
    }

    private func loadPreview() async {
        guard let chat, let info, !id.isEmpty else { return }
        failed = false
        do {
            if let hint = info.thumbnail {
                let image = await Self.image(hint)
                try Task.checkCancellation()
                cover = image
                if image != nil && format == .video { return }
            }
            guard let limit = format.automaticLimit(size: info.size) else { return }
            try await Task.sleep(for: .milliseconds(format == .video ? 240 : 160))
            loading = true
            defer { if !Task.isCancelled { loading = false } }
            let payload = try await chat.readMedia(id, expected: hash, limit: limit)
            try Task.checkCancellation()
            let image: UIImage?
            switch format {
            case .image: image = await Self.image(payload.data)
            case .pdf, .video: image = try await documentCover(payload.data)
            case .html, .svg:
                guard let source = String(data: payload.data, encoding: .utf8) else { throw LinkError.invalid }
                image = try await WebDocumentCover.render(source)
            case .markdown, .text:
                let text = String(decoding: payload.data.prefix(2048), as: UTF8.self)
                guard !text.contains("\0") else { throw LinkError.invalid }
                excerpt = String(text.split(separator: "\n", omittingEmptySubsequences: false).prefix(8).joined(separator: "\n").prefix(640))
                return
            case .file: return
            }
            try Task.checkCancellation()
            guard let image else { throw LinkError.invalid }
            cover = image
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }

    private static func image(_ data: Data) async -> UIImage? {
        let result = await Task.detached(priority: .utility) { () -> CGImage? in
            guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                            kCGImageSourceCreateThumbnailWithTransform: true,
                                            kCGImageSourceShouldCacheImmediately: true,
                                            kCGImageSourceThumbnailMaxPixelSize: 1200]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        }.value
        return result.map { UIImage(cgImage: $0) }
    }

    private func documentCover(_ data: Data) async throws -> UIImage {
        let file = try PreviewFile(data: data, name: name)
        defer { withExtendedLifetime(file) {} }
        let request = QLThumbnailGenerator.Request(fileAt: file.url, size: CGSize(width: 960, height: 640),
                                                   scale: 1, representationTypes: .thumbnail)
        let thumbnail = try await QLThumbnailGenerator.shared.generateBestRepresentation(for: request)
        return thumbnail.uiImage
    }
}
