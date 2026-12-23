import Foundation

/// Owns a private, immutable copy so the uploaded contents match what was reviewed.
final class PreviewFile: Identifiable, Sendable {
    static let uploadLimit = 16 * 1024 * 1024
    let id = UUID()
    let url: URL
    let size: Int
    var name: String { url.lastPathComponent }

    init(data: Data, name: String) throws {
        let filename = (name as NSString).lastPathComponent
        guard !["", ".", "..", "/"].contains(filename), !filename.contains("\0") else { throw Failure.name }
        guard !data.isEmpty && data.count <= Self.uploadLimit else { throw Failure.size }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(id.uuidString, isDirectory: true)
        url = folder.appendingPathComponent(filename)
        size = data.count
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        do {
            #if os(iOS)
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            #else
            try data.write(to: url, options: .atomic)
            #endif
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    static func copy(from source: URL) throws -> PreviewFile {
        #if os(iOS)
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        #endif
        let file = try FileHandle(forReadingFrom: source)
        defer { try? file.close() }
        guard let data = try file.read(upToCount: uploadLimit + 1) else { throw Failure.size }
        return try PreviewFile(data: data, name: source.lastPathComponent)
    }

    deinit { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

    enum Failure: LocalizedError {
        case name, size
        var errorDescription: String? {
            switch self {
            case .name: NSLocalizedString("文件名无效。", comment: "")
            case .size: NSLocalizedString("文件为空或超过 16 MiB。", comment: "")
            }
        }
    }
}
