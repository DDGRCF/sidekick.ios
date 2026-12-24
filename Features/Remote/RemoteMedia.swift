import Foundation
import Observation
import CryptoKit
import UniformTypeIdentifiers

extension RemoteChat {
    func transfer(_ bytes: Data, name: String) async throws {
        guard canWrite, !bytes.isEmpty, bytes.count <= PreviewFile.uploadLimit else { throw LinkError.limit }
        try checkTransfer()
        progress?.total = bytes.count
        let type = UTType(filenameExtension: (name as NSString).pathExtension) ?? .data
        let kind = type.conforms(to: .image) ? 1 : type.conforms(to: .movie) ? 2 : type.conforms(to: .audio) ? 3 : 0
        let uploadID = UUID().uuidString
        let digest = Data(SHA256.hash(data: bytes))
        let channel = link
        var offset = 0
        while offset < bytes.count {
            guard canWrite, link === channel else { throw LinkError.offline }
            try checkTransfer()
            let end = min(offset + 1024 * 1024, bytes.count)
            let last = end == bytes.count
            var body: Fields = ["session_id": entry.sessionID, "upload_id": uploadID, "filename": name,
                "mime_type": type.preferredMIMEType ?? "application/octet-stream", "kind": kind,
                "total_size": String(bytes.count), "data": bytes[offset..<end].base64EncodedString(),
                "offset": String(offset), "eof": last]
            if last { body["sha256_plain"] = digest.base64EncodedString() }
            progress?.committing = last
            let reply = try await channel.call("upload_media", body, "upload_media_resp")
            try checkTransfer()
            progress?.completed = end
            guard reply.string("upload_id") == uploadID, reply.number("next_offset") == end,
                  reply.flag("committed") == last else { throw LinkError.invalid }
            offset = end
            if last {
                let relative = reply.string("rel_path")
                guard reply.bytes("sha256_plain") == digest, relative.hasPrefix(".docklet/attachments/"),
                      !relative.split(separator: "/").contains(".."),
                      !relative.contains(where: { $0.isNewline }) else { throw LinkError.invalid }
                recordTransfer(relative, hash: digest)
                draft += (draft.isEmpty ? "" : "\n") + "@" + relative + " "
            }
        }
    }

    /// Visible messages may read small attachments independently of composer actions.
    func readMedia(_ id: String, expected: Data, limit: Int, manual: Bool = false, reload: Bool = false) async throws -> MediaPayload {
        guard !id.isEmpty, limit > 0 else { throw LinkError.invalid }
        let channel = link
        while readingMedia.contains(id) || readingMedia.count >= 3 {
            if manual { try checkTransfer() }
            try await Task.sleep(for: .milliseconds(60))
        }
        try Task.checkCancellation()
        guard connected && link === channel else { throw LinkError.offline }
        if !reload, let cached = mediaCache.object(forKey: id as NSString), cached.data.count <= limit,
           expected.isEmpty || cached.hash == expected { return cached }
        readingMedia.insert(id)
        defer { readingMedia.remove(id) }
        var bytes = Data()
        var hash = expected
        var total = 0
        var mime = ""
        while true {
            try Task.checkCancellation()
            if manual { try checkTransfer() }
            guard connected && link === channel else { throw LinkError.offline }
            let length = min(1024 * 1024, limit - bytes.count)
            guard length > 0 else { throw LinkError.invalid }
            let reply = try await channel.call("get_media",
                ["media_id": id, "offset": String(bytes.count), "limit": length], "media")
            try Task.checkCancellation()
            guard connected && link === channel else { throw LinkError.offline }
            if manual { try checkTransfer() }
            if bytes.isEmpty {
                mime = reply.string("mime_type")
                total = reply.number("total_size")
                if hash.isEmpty { hash = reply.bytes("sha256_plain") ?? Data() }
            }
            guard total <= limit else { throw LinkError.limit }
            guard total > 0, reply.string("media_id") == id, total == reply.number("total_size"),
                  let chunk = reply.bytes("data"), !chunk.isEmpty, chunk.count <= length,
                  bytes.count + chunk.count <= total,
                  reply.number("next_offset") == bytes.count + chunk.count else { throw LinkError.invalid }
            bytes.append(chunk)
            if manual {
                progress?.total = total
                progress?.completed = bytes.count
            }
            if reply.flag("eof") { break }
        }
        guard bytes.count == total, Data(SHA256.hash(data: bytes)) == hash else { throw LinkError.invalid }
        let original = MediaPayload(bytes, hash: hash, mime: mime)
        if bytes.count <= 6 * 1024 * 1024 { mediaCache.setObject(original, forKey: id as NSString, cost: bytes.count) }
        return original
    }

    static func downloadName(_ name: String, mime: String) throws -> String {
        var filename = (name as NSString).lastPathComponent
        guard !["", ".", "..", "/"].contains(filename), !filename.contains("\0") else { throw LinkError.invalid }
        if (filename as NSString).pathExtension.isEmpty,
           let suffix = UTType(mimeType: mime)?.preferredFilenameExtension {
            filename += "." + suffix
        }
        return filename
    }

    func download(_ id: String, name: String, expected: Data, reload: Bool = false) {
        perform {
            self.progress = FileTransfer(name: name, uploading: false)
            defer { self.progress = nil }
            let original = try await self.readMedia(id, expected: expected, limit: 48 * 1024 * 1024, manual: true, reload: reload)
            let bytes = original.data
            let hash = original.hash
            let mime = original.mime
            let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            let filename = try Self.downloadName(name, mime: mime)
            let file = folder.appendingPathComponent(filename)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            do {
                #if os(iOS)
                try bytes.write(to: file, options: [.atomic, .completeFileProtection])
                #else
                try bytes.write(to: file, options: .atomic)
                #endif
            } catch {
                try? FileManager.default.removeItem(at: folder)
                throw error
            }
            self.clearPreview()
            self.progress?.total = bytes.count
            if let save = self.saveDownload {
                do {
                    try save(DownloadItem(id: id, name: filename, hash: hash, size: bytes.count, downloadedAt: Date()))
                } catch { self.error = String(format: NSLocalizedString("下载成功，未能保存记录。%@", comment: ""), error.localizedDescription) }
            } else {
                self.recordTransfer(id, hash: hash)
            }
            self.preview = file
        }
    }
}

@MainActor @Observable
final class DownloadBatch {
    private(set) var current = ""
    private(set) var completed: [DownloadItem] = []
    private(set) var failed: [DownloadItem] = []
    private(set) var issue: String?
    private(set) var cancelled = false
    private(set) var total = 0

    func run(_ items: [DownloadItem], chat: RemoteChat, folder: URL) async {
        guard current.isEmpty else { return }
        completed = []
        failed = []
        issue = nil
        cancelled = false
        total = items.count
        let channel = chat.link
        #if os(iOS)
        let access = folder.startAccessingSecurityScopedResource()
        defer { if access { folder.stopAccessingSecurityScopedResource() } }
        #endif
        defer { current = "" }
        for item in items {
            guard !Task.isCancelled, chat.connected, chat.link === channel else { cancelled = true; break }
            current = item.name
            do {
                let limit = 48 * 1024 * 1024
                guard item.size <= limit else { throw LinkError.limit }
                let payload = try await chat.readMedia(item.id, expected: item.hash, limit: limit)
                try Task.checkCancellation()
                let name = try RemoteChat.downloadName(item.name, mime: payload.mime)
                let saved = try await Self.write(payload.data, name: name, folder: folder)
                let record = DownloadItem(id: item.id, name: saved, hash: payload.hash,
                                          size: payload.data.count, downloadedAt: Date())
                completed.append(record)
                do { try chat.saveDownload?(record) }
                catch { issue = String(format: NSLocalizedString("文件已保存，下载记录写入失败。%@", comment: ""), error.localizedDescription) }
            } catch {
                if Task.isCancelled || !chat.connected || chat.link !== channel { cancelled = true; break }
                failed.append(item)
                issue = item.name + " · " + error.localizedDescription
            }
        }
    }

    private nonisolated static func write(_ bytes: Data, name: String, folder: URL) async throws -> String {
        let ext = (name as NSString).pathExtension
        let base = (name as NSString).deletingPathExtension
        for index in 1...1000 {
            try Task.checkCancellation()
            let candidate = index == 1 ? name : base + " (\(index))" + (ext.isEmpty ? "" : "." + ext)
            do {
                try bytes.write(to: folder.appendingPathComponent(candidate), options: .withoutOverwriting)
                return candidate
            } catch CocoaError.fileWriteFileExists { continue }
        }
        throw CocoaError(.fileWriteFileExists)
    }
}
