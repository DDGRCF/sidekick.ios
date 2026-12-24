import Foundation

@main struct RigContract {
    @MainActor static func main() {
        let call: Fields = ["turn_id": "turn-123", "session_id": "s", "conversation_id": "c"]
        let target = RigSession(call)!
        let reply: Fields = ["turn_id": "turn-123", "role": "assistant"]
        let prompt: Fields = ["turn_id": "turn-123", "role": "user"]
        let rows = RigTranscriptRow.rows(in: ["lines": [prompt, reply, reply], "calls": [call]])
        precondition(rows.map { $0.calls.count } == [0, 1, 0])
        precondition(Set(rows.map { $0.id }).count == 3)
        precondition(RigTranscriptRow.rows(in: ["lines": [reply]]).first?.id == rows[1].id)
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
        precondition(people["Rig"].portrait == RigIdentity.riveBunny)
        var host = people["Rig"]
        host.portrait = 0
        people.save(host)
        var coder = people["codex"]
        coder.portrait = RigIdentity.riveBunny
        people.save(coder)
        var pi = people["pi"]
        pi.name = " 小禾 "
        pi.portrait = 9
        people.save(pi)
        let restored = RigPeople(station: "test-a", defaults: defaults)
        precondition(restored["pi"].name == "小禾" && restored["pi"].portrait == 9)
        precondition(restored["codex"].name == "Codex")
        precondition(restored["Rig"].portrait == 0 && restored["codex"].portrait == RigIdentity.riveBunny)
        precondition(RigPeople(station: "test-b", defaults: defaults)["pi"].name == "Pi")
        let alias = RigMention("@小", tools: tools, alias: { restored[$0].name })
        precondition(alias?.choices == ["pi"])
        print("Rig contract OK")
    }
}
