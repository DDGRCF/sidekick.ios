import Foundation

@main struct LibraryContract {
    @MainActor static func main() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let first = DeviceLibrary(directory: root.appendingPathComponent("first"))
        let second = DeviceLibrary(directory: root.appendingPathComponent("second"))
        defer { first.close(); second.close(); try? FileManager.default.removeItem(at: root) }

        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let source = root.appendingPathComponent("文档 1.txt")
        try Data([1,2,3]).write(to: source)
        var copy: PreviewFile? = try PreviewFile.copy(from: source)
        let location = copy!.url
        try Data([4]).write(to: source)
        let staged = try Data(contentsOf: location)
        precondition(copy?.name == "文档 1.txt" && staged == Data([1,2,3]))
        copy = nil
        precondition(!FileManager.default.fileExists(atPath: location.path))
        do {
            _ = try PreviewFile(data: Data([1]), name: "..")
            fatalError("Allowed traversal")
        } catch PreviewFile.Failure.name {}
        for count in [0, PreviewFile.uploadLimit + 1] {
            do {
                _ = try PreviewFile(data: Data(count: count), name: "payload.png")
                fatalError("Bad preview size accepted")
            } catch PreviewFile.Failure.size {}
        }
        print("Staged attachment snapshot, cleanup and file bounds passed")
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
        let legacy = try first.list()
        precondition(legacy.count == 1 && legacy.first?.tool == nil)
        try first.save([message, message], id: key, title: "更新", station: "A", tool: "codex")
        let copies = try first.list()
        precondition(copies.first?.tool == "codex")
        precondition(copies.count == 1 && copies.first?.count == 2 && copies.first?.title == "更新")
        try first.delete(key)
        let afterDelete = try first.list()
        precondition(afterDelete.isEmpty)
        try first.saveDraft("", id: key)
        let cleared = try first.draft(key)
        precondition(cleared.isEmpty)
        let file = DownloadItem(id: "m", name: "图.png", hash: Data([1]), size: 123, downloadedAt: Date(timeIntervalSince1970: 1))
        try first.saveDownload(file, station: "B")
        for index in 0...100 {
            try first.saveDownload(DownloadItem(id: String(index), name: file.name, hash: file.hash, size: index), station: "A")
        }
        try first.saveDownload(DownloadItem(id: "1", name: "新文件", hash: Data([2]), size: 55), station: "A")
        first.close()
        let records = try first.downloads(station: "A")
        let isolated = try second.downloads(station: "A")
        precondition(isolated.isEmpty && records.count == 100 && records.first?.name == "新文件")
        precondition(records[1].id == "100" && records.last?.id == "2")
        try first.saveDownload(file, station: "A")
        try first.removeDownload(file.id, station: "A")
        let remaining = try first.downloads(station: "A")
        let untouched = try first.downloads(station: "B")
        precondition(remaining.count == 99 && !remaining.contains(file) && untouched == [file])
        try first.erase()
        precondition(!FileManager.default.fileExists(atPath: root.appendingPathComponent("first").path))
        do {
            try first.saveDraft("延迟写入", id: key)
            fatalError("An invalidated store was reopened")
        } catch DeviceLibrary.Failure.unavailable {}
        print("Offline library and isolated draft recovery passed")
    }
}
