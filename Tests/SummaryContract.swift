import Foundation

@main struct SummaryContract {
    @MainActor static func main() async throws {
        func row(_ id: Int, _ role: ChatMessage.Role, _ text: String) -> ChatMessage {
            ChatMessage(id: "\(id)/turn", role: role, blocks: [.text(text)])
        }
        let question = row(1, .user, "优化分屏下的会话布局")
        let answer = ChatMessage(id: "2/answer", role: .assistant, blocks: [
            .text("窗口缩小时显示正文。"), .detail(title: "思考", content: "私有内容"),
            .code(filename: "Layout.swift", source: "源码不应进入输入")])
        let pair = [question, answer]
        let noise = [row(3, .user, "好的！"), row(4, .user, "继续"), row(5, .user, "DEBUG log"),
                     row(6, .tool, "工具数据"), row(7, .assistant, "已完成")]
        let more = pair + noise + [row(8, .user, "增加深色模式"), row(9, .assistant, "已支持深色模式")]
        precondition(SummaryInput.prepare([question], prior: nil, automatic: true) == nil)
        let input = SummaryInput.prepare(pair, prior: nil, automatic: true)!
        precondition(input.files == ["Layout.swift"] && !input.prompt.contains("私有") && !input.prompt.contains("源码"))
        let generated = try input.mlxResult("""
            <think>不应保存的推理</think>
            ```json
            {"title":"会话布局优化","progress":"窗口缩小时显示正文","status":"等待验收"}
            ```
            """, model: .small)
        precondition(generated.title == "会话布局优化" && generated.engine == "MLX · Qwen3 0.6B")
        precondition(!generated.text.contains("推理") && generated.files == ["Layout.swift"])
        for raw in ["未完成", #"<think>{"title":"误用","progress":"推理","status":"错误"}"#,
                    #"{"title":"会话布局","progress":"","status":"未完成"}"#] {
            do {
                _ = try input.mlxResult(raw, model: .medium)
                fatalError("Invalid report accepted")
            } catch MLXIssue.invalid {}
        }
        let prior = input.result(title: "无关内容", progress: "已调整布局", status: "待验收")
        precondition(prior.title == question.preview && prior.generated)
        precondition(SummaryInput.prepare(pair + noise, prior: prior, automatic: true) == nil)
        let delta = SummaryInput.prepare(more, prior: prior, automatic: true)!
        precondition(delta.incremental && delta.prompt.contains("已调整布局") && !delta.prompt.contains("工具数据"))
        precondition(delta.request == "增加深色模式" && delta.files == ["Layout.swift"])
        precondition(prior.pendingCount(in: more) == 7 && prior.pendingCount(in: pair) == 0)
        precondition(prior.markdown.contains("### 已完成进展") && prior.markdown.contains("Layout.swift"))
        let partial = SummaryInput.prepare([question], prior: nil, automatic: false)!.result()
        let finished = SummaryInput.prepare(pair, prior: partial, automatic: true)
        precondition(finished?.reply == answer.preview && finished?.incremental == true)
        let paste = row(12, .user, """
            @.sidekick/attachments/file.png
            /tmp/private/app/Debug.swift
            2026-12-18 12:00:00 INFO launched
            继续处理！
            请检查 Settings.swift
            """)
        let filtered = SummaryInput.prepare([paste], prior: nil, automatic: false)!
        precondition(filtered.request == "请检查 Settings.swift" && filtered.files == ["Settings.swift"])
        let sample = [row(1, .user, "iPad 分屏后，怎么让正在读的对话留在前台？"),
                      row(2, .assistant, "**分屏**\n- [x] 保留选中项\n- [ ] 验证草稿")]
        let excerpt = SummaryInput.prepare(sample, prior: nil, automatic: false)!.result()
        precondition(excerpt.title == "iPad 分屏" && excerpt.status.contains("\n- [x]"))
        let repeated = String(repeating: "请检查适配 iPad 和 iPhone 的分栏模式，并验证 Conversation.swift 中的行为。", count: 50)
        let clipped = SummaryInput.prepare([row(1, .user, repeated)], prior: nil, automatic: false)!
        precondition(clipped.request.count == 420 && clipped.files == ["Conversation.swift"])
        let long = (1...250).map { row($0, .assistant, String(repeating: "长输出", count: 300)) }
        let latest = long + [row(251, .user, "标题应保留新问题"), row(252, .assistant, "最新回复")]
        let compact = SummaryInput.prepare(latest, prior: nil, automatic: true)!
        precondition(compact.prompt.count <= 1800 && compact.prompt.contains("新问题") && compact.prompt.contains("最新回复"))

        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let library = DeviceLibrary(directory: root)
        defer { try? library.erase() }
        var calls = 0
        var gate: CheckedContinuation<Void, Never>?
        let store = SummaryStore(library: library) { batch, part in
            calls += 1
            part("正在生成")
            if calls == 1 { await withCheckedContinuation { gate = $0 } }
            return batch.result(title: batch.request, progress: batch.reply, status: "待验收")
        }
        let a = Task { await store.refresh("one", messages: pair, mode: .automatic) }
        while gate == nil { await Task.yield() }
        precondition(store.progress["one"] == "正在生成")
        let b = Task { await store.refresh("one", messages: pair) }
        let c = Task { await store.refresh("one", messages: more, mode: .automatic) }
        await Task.yield()
        gate?.resume()
        await a.value
        await b.value
        await c.value
        precondition(calls == 2 && store.records["one"]?.covered == 9 && store.titles["one"] == "增加深色模式")
        await store.refresh("one", messages: more, mode: .automatic)
        precondition(calls == 2)
        await store.refresh("one", messages: more)
        precondition(calls == 3)
        library.close()
        let reopened = SummaryStore(library: library)
        precondition(reopened.titles["one"] == "增加深色模式" && reopened.records.isEmpty)
        precondition(reopened.title("one", fallback: "原始标题") == "增加深色模式")
        precondition(reopened.title("another", fallback: "原始标题") == "原始标题")
        try library.saveSummary(generated, id: "mlx")
        reopened.load("mlx")
        precondition(reopened.records["mlx"]?.engine == generated.engine)
        let invalidModel = SummaryStore(library: library) { _, _ in throw MLXIssue.invalid }
        await invalidModel.refresh("mlx", messages: pair)
        precondition(invalidModel.errors["mlx"] == MLXIssue.invalid.localizedDescription)
        precondition(invalidModel.records["mlx"]?.title == generated.title)
        let blank = ConversationSummary(title: " \n", progress: "", status: "", files: [], covered: 0,
                                        anchor: "", updated: Date(), generated: false, awaitingReply: nil)
        try library.saveSummary(blank, id: "blank")
        reopened.load("blank")
        precondition(reopened.title("blank", fallback: "原始标题") == "原始标题")
        reopened.load("one")
        precondition(reopened.records["one"]?.status == "待验收" && reopened.records["two"] == nil)
        let moreTurns = more + [row(10, .user, "添加设置入口"), row(11, .assistant, "已添加")]
        let incremental = SummaryStore(library: library) { batch, _ in
            precondition(batch.incremental && batch.prompt.contains("增加深色模式"))
            return batch.result(title: batch.request, progress: batch.reply)
        }
        await incremental.refresh("one", messages: moreTurns, mode: .incremental)
        precondition(incremental.titles["one"] == "添加设置入口")
        let failing = SummaryStore(library: library) { _, _ in throw DeviceLibrary.Failure.unavailable }
        await failing.refresh("one", messages: moreTurns)
        precondition(failing.errors["one"] != nil && failing.records["one"]?.covered == 11)
        try library.save(pair, id: "id", title: "分屏", station: "样例")
        await library.summaries.refresh("copy/id", messages: pair)
        precondition(library.summaries.records["copy/id"]?.generated == false)
        try library.save(more, id: "id", title: "分屏与深色", station: "样例")
        let retained = try library.summary("copy/id")
        precondition(retained?.anchor == answer.id && library.summaries.records["copy/id"]?.anchor == answer.id)
        let replacement = Array(more.suffix(2))
        try library.save(replacement, id: "id", title: "深色", station: "样例")
        let removed = try library.summary("copy/id")
        precondition(removed == nil && library.summaries.titles["copy/id"] == nil)
        await library.summaries.refresh("copy/id", messages: replacement)
        precondition(library.summaries.records["copy/id"]?.anchor == replacement.last?.id)
        try library.delete("id")
        let deleted = try library.summary("copy/id")
        precondition(deleted == nil && library.summaries.titles["copy/id"] == nil)
        var parked: CheckedContinuation<Void, Never>?
        var attempts = 0
        let retry = SummaryStore { batch, _ in
            attempts += 1
            if attempts == 1 {
                await withCheckedContinuation { parked = $0 }
                throw DeviceLibrary.Failure.unavailable
            }
            return batch.result()
        }
        let failed = Task { await retry.refresh("other", messages: pair) }
        while parked == nil { await Task.yield() }
        let newAnswer = Task { await retry.refresh("other", messages: more, mode: .automatic) }
        await Task.yield()
        parked?.resume()
        await failed.value
        await newAnswer.value
        precondition(retry.records["other"]?.covered == 9 && attempts == 2)
        parked = nil
        let cancelled = SummaryStore(library: library) { batch, _ in
            await withCheckedContinuation { parked = $0 }
            return batch.result()
        }
        let pending = Task { await cancelled.refresh("two", messages: pair) }
        while parked == nil { await Task.yield() }
        cancelled.cancel("two")
        parked?.resume()
        await pending.value
        let stale = try library.summary("two")
        precondition(stale == nil && cancelled.progress.isEmpty)
        print("Single conversation title, summary, incremental updates, concurrent runs and SQLite recovery passed")
    }
}
