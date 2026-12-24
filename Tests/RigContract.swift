import Foundation

@main struct RigContract {
    @MainActor static func main() {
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
        let suite = "test.rig." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let people = RigPeople(station: "test-a", defaults: defaults)
        var pi = people["pi"]
        pi.name = " 小禾 "
        pi.portrait = 5
        people.save(pi)
        let restored = RigPeople(station: "test-a", defaults: defaults)
        precondition(restored["pi"].name == "小禾" && restored["pi"].portrait == 5)
        precondition(restored["codex"].name == "Codex")
        precondition(RigPeople(station: "test-b", defaults: defaults)["pi"].name == "Pi")
        let alias = RigMention("@小", tools: tools, alias: { restored[$0].name })
        precondition(alias?.choices == ["pi"])
        precondition(RigIdentity.pose("idle", beat: 32) == 1)
        precondition(RigIdentity.pose("working", beat: 0) == 2)
        precondition(RigIdentity.pose("approval", beat: 0) == 0)
        precondition(RigIdentity.pose("done", beat: 0) == 1)
        print("Rig contract OK")
    }
}
