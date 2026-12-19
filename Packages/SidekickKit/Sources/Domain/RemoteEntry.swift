import Foundation

struct RemoteEntry: Identifiable, Hashable {
    let sessionID, conversation, tool, cwd, title, preview: String
    let backend, relation, activity: Int
    let resumable: Bool
    let parent, liveID: String
    var id: String { sessionID.isEmpty ? "history/\(tool)/\(conversation)" : "live/" + sessionID }
    var terminal: Bool { backend == 1 || backend == 2 }
    var label: String { title.isEmpty ? (cwd as NSString).lastPathComponent : title }

    init(_ row: Fields, history: Bool = false) {
        liveID = history ? row.string("session_id") : row.string("id")
        sessionID = history ? "" : liveID
        conversation = row.object("conversation").string("id")
        resumable = row.object("conversation").flag("resumable")
        tool = row.string("tool")
        cwd = row.string("cwd")
        title = row.string("title")
        preview = row.string(history ? "preview" : "last_reply_preview")
        backend = row.number("backend")
        relation = row.number("relation")
        activity = row.number("activity")
        parent = row.string("parent_id")
    }
}
