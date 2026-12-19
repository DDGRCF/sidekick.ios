import Foundation

@MainActor private final class MediaChannel: ChatChannel {
    var event: ((Fields) -> Void)?
    var chunks = 0
    var reads = 0
    var reject = true
    var sent: String?
    var saved = Data()
    var digest = ""

    func call(_ kind: String, _ body: Fields, _ response: String) async throws -> Fields {
        switch kind {
        case "subscribe", "get_session_config": return [:]
        case "upload_media":
            guard !reject else { throw LinkError.rejected("不支持该文件") }
            precondition(body.number("offset") == saved.count)
            saved.append(body.bytes("data")!)
            chunks += 1
            digest = body.string("sha256_plain")
            return ["upload_id": body.string("upload_id"), "next_offset": String(saved.count),
                    "committed": body.flag("eof"), "rel_path": ".sidekick/attachments/test.png",
                    "sha256_plain": digest]
        case "get_media":
            reads += 1
            let offset = body.number("offset")
            let end = min(saved.count, offset + body.number("limit"))
            return ["media_id": "m", "mime_type": "image/png", "total_size": String(saved.count),
                    "data": saved[offset..<end].base64EncodedString(), "next_offset": String(end),
                    "eof": end == saved.count, "sha256_plain": digest]
        case "input": sent = body.string("text"); return [:]
        default: fatalError(kind)
        }
    }
}

@main struct MediaContract {
    @MainActor static func main() async throws {
        let channel = MediaChannel()
        let chat = RemoteChat(entry: RemoteEntry(["id": "s", "tool": "test", "backend": 3]), link: channel)
        await chat.load(channel)
        chat.draft = "看这张图"
        let data = Data(repeating: 42, count: 1024 * 1024 + 1)
        chat.progress = FileTransfer(name: "test.png", uploading: true)
        do {
            try await chat.transfer(data, name: "test.png")
            fatalError("Rejected upload succeeded")
        } catch LinkError.rejected(_) {}
        chat.cancelTransfer()
        do {
            try await chat.transfer(data, name: "test.png")
            fatalError("Cancelled upload succeeded")
        } catch is CancellationError {}
        precondition(chat.draft == "看这张图" && chat.transfers.isEmpty && channel.sent == nil)
        channel.reject = false
        chat.progress = FileTransfer(name: "test.png", uploading: true)
        try await chat.transfer(data, name: "test.png")
        chat.progress = nil
        precondition(channel.chunks == 2 && channel.saved == data && channel.sent == nil)
        precondition(chat.draft == "看这张图\n@.sidekick/attachments/test.png ")
        let original = chat.draft
        chat.send()
        while chat.busy { await Task.yield() }
        precondition(channel.sent == original && chat.draft.isEmpty)
        chat.download("m", name: "test.png", expected: Data([0]))
        while chat.busy { await Task.yield() }
        precondition(chat.error != nil && chat.preview == nil)
        do {
            _ = try await chat.readMedia("m", expected: Data(), limit: 512 * 1024)
            fatalError("Automatic preview exceeded budget")
        } catch LinkError.limit {}
        let inline = try await chat.readMedia("m", expected: Data(), limit: 6 * 1024 * 1024)
        precondition(inline.data == data && chat.preview == nil && !chat.busy && chat.progress == nil)
        let before = channel.reads
        chat.download("m", name: "test", expected: Data())
        while chat.busy { await Task.yield() }
        guard let url = chat.preview else { fatalError("Preview unavailable") }
        precondition(channel.reads == before)
        let received = try Data(contentsOf: url)
        precondition(url.lastPathComponent == "test.png" && received == data)
        chat.clearPreview()
        precondition(!FileManager.default.fileExists(atPath: url.path))
        print("Media rejection, cancellation, chunked upload, explicit send and checked preview passed")
    }
}
