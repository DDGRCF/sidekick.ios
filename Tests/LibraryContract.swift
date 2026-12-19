import Foundation

@main struct LibraryContract {
    @MainActor static func main() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let first = DeviceLibrary(directory: root.appendingPathComponent("first"))
        let second = DeviceLibrary(directory: root.appendingPathComponent("second"))
        defer { first.close(); second.close(); try? FileManager.default.removeItem(at: root) }

        let message = ChatMessage(id: "abc", role: .assistant, blocks: [
            .text("你好"), .code(filename: "Demo.swift", source: "var x = 1"),
            .detail(title: "工具", content: "完成"), .media(id: "m", name: "icon.png", hash: Data([1]))
        ])
        let key = "station-A/session-b"
        try first.saveDraft("草稿\n第二行", id: key)
        try first.save([message], id: key, title: "测试", station: "A")
        first.close()
        let restored = try first.draft(key)
        let unrelated = try second.draft(key)
        let otherStation = try first.draft("station-B/session-b")
        let recovered = try first.messages(key)
        precondition(restored == "草稿\n第二行" && unrelated.isEmpty && otherStation.isEmpty)
        precondition(recovered.first?.markdown == message.markdown)
        try first.save([message, message], id: key, title: "更新", station: "A")
        let copies = try first.list()
        precondition(copies.count == 1 && copies.first?.count == 2 && copies.first?.title == "更新")
        try first.delete(key)
        let afterDelete = try first.list()
        precondition(afterDelete.isEmpty)
        try first.saveDraft("", id: key)
        let cleared = try first.draft(key)
        precondition(cleared.isEmpty)
        try first.erase()
        precondition(!FileManager.default.fileExists(atPath: root.appendingPathComponent("first").path))
        do {
            try first.saveDraft("延迟写入", id: key)
            fatalError("An invalidated store was reopened")
        } catch DeviceLibrary.Failure.unavailable {}
        print("Offline library and isolated draft recovery passed")
    }
}
