import CryptoKit
import Foundation

private final class ModelProgress: NSObject, URLSessionDownloadDelegate {
    let limit: Int64
    let report: @Sendable (Int64) -> Void

    init(limit: Int64, report: @escaping @Sendable (Int64) -> Void) {
        self.limit = limit
        self.report = report
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {}

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        if totalBytesWritten > limit { downloadTask.cancel() }
        else { report(totalBytesWritten) }
    }
}

enum MLXFiles {
    static var root: URL { URL.applicationSupportDirectory.appending(path: "SidekickModels", directoryHint: .isDirectory) }
    static func directory(_ model: MLXChoice) -> URL { root.appending(path: model.revision, directoryHint: .isDirectory) }

    static func installed(_ model: MLXChoice) -> Bool {
        model.assets.allSatisfy { asset in
            let url = directory(model).appendingPathComponent(asset.name)
            return (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) == Int(asset.bytes)
        }
    }

    private static func validate(_ url: URL, asset: MLXChoice.Asset) throws {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        guard try file.seekToEnd() == UInt64(asset.bytes) else { throw MLXIssue.unavailable }
        try file.seek(toOffset: 0)
        var hash = SHA256()
        while let bytes = try file.read(upToCount: 1024 * 1024), !bytes.isEmpty {
            try Task.checkCancellation()
            hash.update(data: bytes)
        }
        guard hash.finalize().map({ String(format: "%02x", $0) }).joined() == asset.digest else {
            throw MLXIssue.unavailable
        }
    }

    static func install(_ model: MLXChoice, progress: @escaping @Sendable (Int64) -> Void) async throws {
        let manager = FileManager.default
        var folder = root
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        var settings = URLResourceValues()
        settings.isExcludedFromBackup = true
        try folder.setResourceValues(settings)
        let destination = directory(model)
        let staging = root.appending(path: model.revision + ".partial", directoryHint: .isDirectory)
        try manager.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: staging) }
        let network = URLSession(configuration: .ephemeral)
        defer { network.invalidateAndCancel() }
        var completed: Int64 = 0
        for asset in model.assets {
            try Task.checkCancellation()
            let url = URL(string: "https://huggingface.co/mlx-community/" + model.id + "/resolve/" +
                          model.revision + "/" + asset.name)!
            let delegate = ModelProgress(limit: asset.bytes) { [completed] received in progress(completed + received) }
            let (file, response) = try await network.download(from: url, delegate: delegate)
            defer { try? manager.removeItem(at: file) }
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  http.url?.scheme == "https" else { throw URLError(.badServerResponse) }
            try validate(file, asset: asset)
            let target = staging.appendingPathComponent(asset.name)
            if manager.fileExists(atPath: target.path) { try manager.removeItem(at: target) }
            try manager.moveItem(at: file, to: target)
            completed += asset.bytes
            progress(completed)
        }
        try Task.checkCancellation()
        if manager.fileExists(atPath: destination.path) { try manager.removeItem(at: destination) }
        try manager.moveItem(at: staging, to: destination)
    }
}
