import Foundation

@main
struct ChatContract {
    static func main() {
        let prompt = ChatMessage(id: "q", role: .user, blocks: [.text("找一下 Swift 代码")])
        let answer = ChatMessage(id: "a", role: .assistant, blocks: [
            .text("Swift 示例"), .code(filename: "Test.swift", source: "let x = 42"), .text("下文")
        ])
        let messages = [prompt, answer]
        precondition(ChatMessage.results(in: messages, query: " swift ") == ["a", "q"])
        precondition(ChatMessage.results(in: messages, query: "test.swift") == ["a"])
        precondition(ChatMessage.results(in: messages, query: "42") == ["a"])
        precondition(ChatMessage.results(in: messages, query: " \n").isEmpty)
        precondition(ChatMessage.results(in: messages, query: "missing").isEmpty)
        precondition(prompt.quoting(in: "已有草稿") == "> 找一下 Swift 代码\n\n已有草稿")
        precondition(answer.quoting(in: "").contains("> Test.swift\n> ```\n> let x = 42\n> ```"))
        precondition(ComposerToken("/di")?.inserting("/diff") == "/diff ")
        precondition(ComposerToken("查看 @src/m")?.inserting("src/main.rs") == "查看 @src/main.rs ")
        for draft in ["", "user@example.com", "正文 /tmp", "/usr/bin", "已选 @README.md "] {
            precondition(ComposerToken(draft) == nil)
        }
        let formatted = ProseSection.parse("# 结论\n\n- [x] 完成\n> 摘要\n> 第二行\n1. 检查\n\nA | B\n:---|---:\nC\\|D | E")
        precondition(formatted == [.heading(1, "结论"), .task(true, "完成"), .quote("摘要\n第二行"),
                                   .listItem("1.", "检查"), .table([["A","B"],["C|D","E"]])])
        precondition(ProseSection.parse("x | y\n非表格") == [.paragraph("x | y\n非表格")])
        let scale = ReasoningScale(levels: ["low", "medium", "high"])
        precondition(scale.value(at: -1) == "low" && scale.value(at: 1.5) == "high")
        precondition(scale.value(at: 0.49) == "medium" && scale.value(at: 0.75) == "high")
        precondition(scale.adjacent(to: "medium", step: 1) == "high" && scale.adjacent(to: "low", step: -1) == nil)
        precondition(scale.position(of: "medium") == 0.5 && scale.position(of: "custom") == nil)
        precondition(ReasoningScale(levels: []).value(at: 0.5) == nil)
        precondition(ReasoningScale(levels: ["auto"]).value(at: 1) == "auto")
        precondition(ReasoningScale.label("vendor") == "vendor")
        precondition(scale.dragPosition(selected: "medium", start: 171, location: 171, width: 328) == 0.5)
        precondition(scale.dragPosition(selected: "medium", start: 171, location: 317, width: 328) == 1)
        precondition(scale.dragPosition(selected: "medium", start: 0, location: 0, width: 328) == 0)
        precondition(scale.dragPosition(selected: "low", start: 164, location: 164, width: 328) == 0.5)
        let extended = ReasoningScale(levels: ["off", "low", "medium", "high"])
        precondition(extended.colorPosition(of: "off") == nil && extended.colorPosition(of: "low") == 0)
        precondition(extended.colorPosition(of: "medium") == 0.5 && extended.colorPosition(of: "high") == 1)
        precondition(ReasoningScale(levels: ["off", "auto"]).colorPosition(of: "auto") == 0.5)
        let options = SessionOptions(config: [
            "model": "a", "available_thinking_levels": ["medium"], "context_usage": ["percent": -1],
            "available_models": [["id": "a", "thinking_levels": ["low","high","high"]] as Fields],
            "quota": ["plan": "basic", "updated_unix_ms": "123"]])
        precondition(options.contextPercent == nil && options.levels == ["low", "high"])
        precondition(options.selected(options.models[0]))
        var switched = options.config
        switched["model"] = "b"
        precondition(SessionOptions(config: switched).levels == ["medium"])
        precondition(options.quota(cached: ["updated_unix_ms": "120"]).string("plan") == "basic")
        precondition(options.quota(cached: ["updated_unix_ms": "124", "plan": "pro"]).string("plan") == "pro")
        let catalog = SessionOptions(config: ["model": "current", "available_models": [
            ["id": "current", "name": "X-Fast"], ["id": "fast-2"], ["id": "pro", "provider": "Fast Lab"],
            ["id": "fast"], ["id": "stale", "current": true] as Fields]])
        precondition(catalog.matchingModels(" FAST ").map { $0.string("id") } == ["fast", "fast-2", "pro", "current"])
        precondition(catalog.matchingModels("").first?.string("id") == "current")
        precondition(catalog.matchingModels("missing").isEmpty && !catalog.selected(catalog.models[4]))
        precondition(catalog.modelTitle == "X-Fast" && catalog.modelID == "current")
        let flagged: Fields = ["id": "opaque", "name": " Gemini Pro ", "current": true, "thinking_levels": ["low", "high"]]
        let indirect = SessionOptions(config: ["available_models": [flagged, ["id": "fallback"]]])
        precondition(indirect.modelTitle == "Gemini Pro" && indirect.modelID == "opaque")
        precondition(indirect.selected(flagged) && indirect.levels == ["low", "high"])
        let ambiguous = SessionOptions(config: ["available_models": [flagged, ["id": "second", "current": true] as Fields]])
        precondition(ambiguous.modelID.isEmpty && ambiguous.modelTitle == "选择模型" && !ambiguous.selected(flagged))
        let explicit = SessionOptions(config: ["model": "native", "available_models": [flagged]])
        precondition(explicit.modelTitle == "native" && !explicit.selected(flagged))
        let mixed: Fields = ["windows": [
            ["label": "Gemini 5h", "used_percent": 88, "resets_at_unix_sec": "111"] as Fields,
            ["label": "Claude/GPT 5h", "used_percent": 25, "resets_at_unix_sec": "222"],
            ["label": "Claude/GPT 7d", "used_percent": 40, "resets_at_unix_sec": "333"]]]
        precondition(QuotaWindow.current(mixed, model: "gemini-pro").map(\.used) == [88])
        precondition(QuotaWindow.current(mixed, model: "GPT-5").map(\.used) == [25, 40])
        precondition(QuotaWindow.current(mixed, model: "claude").last?.reset?.timeIntervalSince1970 == 333)
        precondition(QuotaWindow.current(mixed, model: indirect.modelID, name: indirect.modelTitle).map(\.used) == [88])
        precondition(QuotaWindow.current(mixed, model: "unknown").isEmpty)
        let reordered: Fields = ["windows": Array(mixed.rows("windows").reversed())]
        precondition(QuotaWindow.windows(reordered).map(\.used) == [88, 40, 25])
        let windows = QuotaWindow.windows(["windows": [["label":"5h", "resets_at_unix_sec":"1200"] as Fields,
            ["used_percent":-1], ["used_percent": 110], ["used_percent":100, "window_minutes":"60"] as Fields]])
        precondition(windows.count == 2 && windows[0].used == 0 && windows[0].reset?.timeIntervalSince1970 == 1200)
        precondition(windows[1].used == 100 && windows[1].reset == nil)
        precondition(SessionOptions(config: ["context_usage": ["percent": 0]]).contextPercent == 0)
        precondition(InlineMedia.image.automaticLimit(size: 6291456) != nil)
        precondition(InlineMedia.image.automaticLimit(size: 6291457) == nil)
        precondition(InlineMedia.video.automaticLimit(size: 1048577) == nil)
        precondition(InlineMedia.markdown.automaticLimit(size: 0) == nil)
        precondition(InlineMedia.pdf.automaticLimit(size: 524289) == nil)
        precondition(InlineMedia.file.automaticLimit(size: 100) == nil)
        precondition(InlineMedia(name: "chart.svg", mime: "image/svg+xml", kind: 1) == .svg)
        var received = Timeline()
        let media: Fields = ["media_id": "one", "filename": "图.png", "size_bytes": "128", "thumbnail": "AQID"]
        received.merge([["seq": 1, "id": "file", "role": 2, "parts": [["media": media]]]], conversation: "a")
        precondition(received.attachments["one"]?.size == 128 && received.attachments["one"]?.thumbnail == Data([1,2,3]))
        precondition(received.messages.first?.markdown == "图.png")
        var image = media
        image["path"] = "/work/图.png"
        let body: Fields = ["text": ["text": "前文\n![图](file:///work/图.png)\n后文\n![图](图.png)\n[普通](图.png)"]]
        received.merge([["seq": 2, "id": "img", "role": 2, "parts": [body, ["media": image]]]], conversation: "a")
        let blocks = received.displayBlocks(for: received.messages[1])
        precondition(blocks.map(\.markdown) == ["前文","图.png","后文\n[普通](图.png)"])
        precondition(received.messages[1].markdown.contains("![图]"))
        let second: Fields = ["media_id": "two", "filename": "图.png", "size_bytes": "16", "sha256_plain": "AQID"]
        received.merge([["seq": 3, "id": "another", "role": 2, "parts": [["media": second]]]], conversation: "a")
        let mediaCatalog = DownloadItem.attachments(in: received.messages) { received.attachments[$0]?.size ?? 0 }
        precondition(mediaCatalog.map(\.id) == ["two", "one"] && mediaCatalog[0].hash == Data([1,2,3]))
        precondition(mediaCatalog[0].size == 16 && mediaCatalog[1].size == 128)
        received.reset()
        precondition(received.attachments.isEmpty)
        var timeline = Timeline()
        let live: Fields = ["seq": "10", "id": "m10", "role": 2, "conversation_id": "a",
                            "parts": [["text": ["text": "新回复\n~~~swift\nlet value = 7\n~~~"]]]]
        let earlier: Fields = ["seq": "9", "id": "m9", "role": 1, "conversation_id": "a",
                               "parts": [["text": ["text": "提问"]]]]
        var stale = live
        stale["parts"] = [["text": ["text": "旧回复"]]]
        var unrelated = earlier
        unrelated["seq"] = "8"
        unrelated["conversation_id"] = "b"
        timeline.merge([live], conversation: "a")
        timeline.merge([stale, unrelated, earlier], conversation: "a", more: true)
        precondition(timeline.hasMore && timeline.messages.map(\.id) == ["9/m9", "10/m10"])
        precondition(timeline.messages.last?.preview == "新回复")
        precondition(timeline.earliest?.string("message_id") == "m9")
        precondition(ChatMessage.results(in: timeline.messages, query: "value") == ["10/m10"])
        precondition(timeline.accept(event: 2))
        precondition(!timeline.accept(event: 2) && !timeline.accept(event: 1))
        timeline.updateDraft(["turn_id": "t1", "revision": "8", "text": "新"])
        timeline.updateDraft(["turn_id": "t1", "revision": "7", "text": "旧"])
        precondition(timeline.streaming.string("text") == "新")
        timeline.updateDraft(["turn_id": "t2", "revision": "1", "text": "下一轮"])
        precondition(timeline.streaming.string("text") == "下一轮")
        timeline.reset()
        precondition(timeline.earliest == nil && timeline.messages.isEmpty && timeline.lastEvent == 2)
        print("Chat search, quotation and timeline passed")
    }
}
