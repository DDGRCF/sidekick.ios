import Foundation
import SQLite3

struct SavedThread: Identifiable, Codable, Hashable {
    let id: String
    let title: String
    let station: String
    let savedAt: Date
    let count: Int
    let tool: String?
}

/// A separate directory per device registration. Only a user action stores message contents.
@MainActor final class DeviceLibrary {
    private let directory: URL
    lazy var summaries = SummaryStore(library: self)
    private var invalidated = false
    private var database: OpaquePointer?

    init(directory: URL) { self.directory = directory }

    private func open() throws -> OpaquePointer {
        guard !invalidated else { throw Failure.unavailable }
        if let database { return database }
        let manager = FileManager.default
        var folder = directory
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        #if os(iOS)
        try manager.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: folder.path)
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try folder.setResourceValues(flags)
        #endif
        let file = folder.appendingPathComponent("sessions.sqlite")
        var handle: OpaquePointer?
        let status = sqlite3_open(file.path, &handle)
        guard status == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            throw Failure.unavailable
        }
        let schema = """
        PRAGMA secure_delete = ON;
        CREATE TABLE IF NOT EXISTS drafts (id BLOB PRIMARY KEY, body BLOB NOT NULL);
        CREATE TABLE IF NOT EXISTS summaries (id BLOB PRIMARY KEY, heading BLOB NOT NULL, body BLOB NOT NULL);
        CREATE TABLE IF NOT EXISTS downloads (
            station BLOB NOT NULL, media BLOB NOT NULL, body BLOB NOT NULL, PRIMARY KEY(station, media)
        );
        CREATE TABLE IF NOT EXISTS copies (id BLOB PRIMARY KEY, summary BLOB NOT NULL, body BLOB NOT NULL);
        """
        guard sqlite3_exec(handle, schema, nil, nil, nil) == SQLITE_OK else {
            sqlite3_close(handle)
            throw Failure.unavailable
        }
        database = handle
        return handle
    }

    private func run(_ sql: String, _ values: [Data] = []) throws -> [Data] {
        let db = try open()
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement
        else { throw Failure.unavailable }
        defer { sqlite3_finalize(statement) }
        for (index, value) in values.enumerated() {
            guard value.count <= 8 * 1024 * 1024 else { throw Failure.tooLarge }
            let status = value.withUnsafeBytes {
                sqlite3_bind_blob(statement, Int32(index + 1), $0.baseAddress, Int32($0.count),
                                  unsafeBitCast(-1, to: sqlite3_destructor_type.self))
            }
            guard status == SQLITE_OK else { throw Failure.unavailable }
        }
        var result: [Data] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW:
                guard let bytes = sqlite3_column_blob(statement, 0) else { throw Failure.unavailable }
                result.append(Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, 0))))
            case SQLITE_DONE: return result
            default: throw Failure.unavailable
            }
        }
    }

    func draft(_ id: String) throws -> String {
        let data = try run("SELECT body FROM drafts WHERE id = ?", [Data(id.utf8)])
        return data.first.map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    func saveDraft(_ value: String, id: String) throws {
        let key = Data(id.utf8)
        if value.isEmpty {
            _ = try run("DELETE FROM drafts WHERE id = ?", [key])
        } else {
            _ = try run("INSERT OR REPLACE INTO drafts VALUES (?, ?)", [key, Data(value.utf8)])
        }
    }

    private func transaction(_ action: () throws -> Void) throws {
        _ = try run("BEGIN IMMEDIATE")
        do {
            try action()
            _ = try run("COMMIT")
        } catch {
            _ = try? run("ROLLBACK")
            throw error
        }
    }

    func save(_ messages: [ChatMessage], id: String, title: String, station: String, tool: String? = nil) throws {
        let copy = SavedThread(id: id, title: title, station: station, savedAt: Date(), count: messages.count, tool: tool)
        let encoder = JSONEncoder()
        let values = [Data(id.utf8), try encoder.encode(copy), try encoder.encode(messages)]
        let key = "copy/" + id
        let previous = try summary(key)
        let compatible = previous.map { record in messages.contains { $0.id == record.anchor } } ?? false
        try transaction {
            _ = try run("INSERT OR REPLACE INTO copies VALUES (?, ?, ?)", values)
            if !compatible { _ = try run("DELETE FROM summaries WHERE id = ?", [Data(key.utf8)]) }
        }
        // An older snapshot can still be generating while this one is being saved.
        if compatible { summaries.cancel(key) }
        else { summaries.forget(key) }
    }

    func list() throws -> [SavedThread] {
        try run("SELECT summary FROM copies ORDER BY rowid DESC").map { try JSONDecoder().decode(SavedThread.self, from: $0) }
    }

    func messages(_ id: String) throws -> [ChatMessage] {
        guard let body = try run("SELECT body FROM copies WHERE id = ?", [Data(id.utf8)]).first else {
            throw Failure.unavailable
        }
        return try JSONDecoder().decode([ChatMessage].self, from: body)
    }

    func summaryTitles() throws -> [String: String] {
        var titles: [String: String] = [:]
        for row in try run("SELECT heading FROM summaries") {
            if let pair = try? JSONDecoder().decode([String: String].self, from: row) {
                titles.merge(pair) { _, new in new }
            }
        }
        return titles
    }

    func summary(_ id: String) throws -> ConversationSummary? {
        let row = try run("SELECT body FROM summaries WHERE id = ?", [Data(id.utf8)]).first
        return try row.map { try JSONDecoder().decode(ConversationSummary.self, from: $0) }
    }

    func saveSummary(_ result: ConversationSummary, id: String) throws {
        let encoder = JSONEncoder()
        _ = try run("INSERT OR REPLACE INTO summaries VALUES (?, ?, ?)",
                    [Data(id.utf8), encoder.encode([id: result.title]), encoder.encode(result)])
    }

    func delete(_ id: String) throws {
        let key = "copy/" + id
        try transaction {
            _ = try run("DELETE FROM summaries WHERE id = ?", [Data(key.utf8)])
            _ = try run("DELETE FROM copies WHERE id = ?", [Data(id.utf8)])
        }
        summaries.forget(key)
    }

    func downloads(station: String) throws -> [DownloadItem] {
        try run("SELECT body FROM downloads WHERE station = ? ORDER BY rowid DESC", [Data(station.utf8)])
            .map { try JSONDecoder().decode(DownloadItem.self, from: $0) }
    }

    func saveDownload(_ item: DownloadItem, station: String) throws {
        let key = Data(station.utf8)
        try transaction {
            _ = try run("INSERT OR REPLACE INTO downloads VALUES (?, ?, ?)",
                        [key, Data(item.id.utf8), JSONEncoder().encode(item)])
            _ = try run("""
                DELETE FROM downloads WHERE rowid IN (
                    SELECT rowid FROM downloads WHERE station = ? ORDER BY rowid DESC LIMIT -1 OFFSET 100
                )
                """, [key])
        }
    }

    func removeDownload(_ id: String, station: String) throws {
        _ = try run("DELETE FROM downloads WHERE station = ? AND media = ?", [Data(station.utf8), Data(id.utf8)])
    }

    func close() {
        if let database { sqlite3_close(database) }
        database = nil
    }

    func erase() throws {
        summaries.reset()
        close()
        if FileManager.default.fileExists(atPath: directory.path) {
            try FileManager.default.removeItem(at: directory)
        }
        invalidated = true
    }

    enum Failure: LocalizedError {
        case unavailable, tooLarge
        var errorDescription: String? {
            switch self {
            case .unavailable: NSLocalizedString("无法访问本机记录，请解锁设备后重试。", comment: "")
            case .tooLarge: NSLocalizedString("本次内容超过 8 MiB，未保存。", comment: "")
            }
        }
    }
}
