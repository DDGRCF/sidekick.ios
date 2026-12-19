import Foundation
import CryptoKit
import UniformTypeIdentifiers

extension RemoteChat {
    func upload(_ url: URL) {
        perform {
            self.progress = FileTransfer(name: url.lastPathComponent, uploading: true)
            defer { self.progress = nil }
            let bytes = try await Task.detached(priority: .userInitiated) {
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let file = try FileHandle(forReadingFrom: url)
                defer { try? file.close() }
                let limit = 16 * 1024 * 1024
                guard let bytes = try file.read(upToCount: limit + 1), !bytes.isEmpty, bytes.count <= limit
                else { throw LinkError.limit }
                return bytes
            }.value
            try await self.transfer(bytes, name: url.lastPathComponent)
        }
    }

    func transfer(_ bytes: Data, name: String) async throws {
        guard canWrite, !bytes.isEmpty, bytes.count <= 16 * 1024 * 1024 else { throw LinkError.limit }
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
                guard reply.bytes("sha256_plain") == digest, relative.hasPrefix(".sidekick/attachments/"),
                      !relative.contains("/../") else { throw LinkError.invalid }
                recordTransfer(relative, hash: digest)
                draft += (draft.isEmpty ? "" : "\n") + "@" + relative + " "
            }
        }
    }

    func download(_ id: String, name: String, expected: Data) {
        perform {
            self.progress = FileTransfer(name: name, uploading: false)
            defer { self.progress = nil }
            let channel = self.link
            var bytes = Data()
            var hash = expected
            var total = 0
            while true {
                guard self.connected && self.link === channel else { throw LinkError.offline }
                let reply = try await channel.call("get_media",
                    ["media_id": id, "offset": String(bytes.count), "limit": 1024 * 1024], "media")
                try self.checkTransfer()
                if bytes.isEmpty {
                    total = reply.number("total_size")
                    if hash.isEmpty { hash = reply.bytes("sha256_plain") ?? Data() }
                }
                guard total <= 48 * 1024 * 1024 else { throw LinkError.limit }
                guard reply.string("media_id") == id, total == reply.number("total_size"),
                      let chunk = reply.bytes("data"), !chunk.isEmpty, bytes.count + chunk.count <= total,
                      reply.number("next_offset") == bytes.count + chunk.count else { throw LinkError.invalid }
                bytes.append(chunk)
                self.progress?.total = total
                self.progress?.completed = bytes.count
                if reply.flag("eof") { break }
            }
            guard bytes.count == total, Data(SHA256.hash(data: bytes)) == hash, self.connected
            else { throw LinkError.invalid }
            let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            let filename = (name as NSString).lastPathComponent
            guard !["", ".", "..", "/"].contains(filename) else { throw LinkError.invalid }
            let file = folder.appendingPathComponent(filename)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try bytes.write(to: file, options: [.atomic, .completeFileProtection])
            self.recordTransfer(id, hash: hash)
            self.preview = file
        }
    }
}
