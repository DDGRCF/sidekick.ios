import Foundation

@main struct RigContract {
    static func main() {
        let call: Fields = ["turn_id": "turn-123", "session_id": "s", "conversation_id": "c"]
        let target = RigSession(call)!
        precondition(RigSession([:]) == nil)
        precondition(!target.transferred(in: ["calls": [call]]))
        var independent = call
        independent["status"] = "independent"
        precondition(target.transferred(in: ["calls": [independent]]))
        independent["turn_id"] = "other"
        precondition(!target.transferred(in: ["calls": [independent]]))
        let other: Fields = ["id": "s", "conversation": ["id": "replaced"]]
        let live: Fields = ["id": "s", "conversation": ["id": "c"]]
        precondition(target.entry(in: ["sessions": [other]]) == nil)
        precondition(target.entry(in: ["sessions": [other, live]])?.conversation == "c")
        let tools = ["pi", "codex"]
        precondition(RigMention("请＠", tools: tools)?.choices == tools)
        precondition(RigMention("检查 @Co", tools: tools)?.choices == ["codex"])
        precondition(RigMention("me@pi", tools: tools) == nil)
        precondition(RigMention("@pi ", tools: tools) == nil)
        print("Rig contract OK")
    }
}
