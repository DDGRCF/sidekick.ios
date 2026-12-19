struct DemoSession: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let prompt: String
    let answer: String
    let filename: String
    let code: String
    let note: String

    var draftKey: String { "demo.draft." + id }

    static let examples: [DemoSession] = [
        DemoSession(
            id: "layout", symbol: "rectangle.split.2x1", title: "适配 iPad 分屏",
            prompt: "切换会话或缩小窗口后，怎么保留还没写完的草稿？",
            answer: "把草稿跟会话绑定。窗口宽度变化时，SwiftUI 可以重建输入框，再从同一个键读回文字。",
            filename: "DraftField.swift",
            code: """
            struct DraftField: View {
                @AppStorage("demo.draft.layout")
                private var draft = ""

                var body: some View {
                    TextField("草稿", text: $draft)
                }
            }
            """,
            note: "这里用固定键演示。实际使用时，把 layout 换成当前会话的 ID，就能为每段对话保留独立草稿。"
        ),
        DemoSession(
            id: "recovery", symbol: "arrow.triangle.2.circlepath", title: "断线恢复",
            prompt: "刚发完消息就断网了，重连后要再发一次吗？",
            answer: "先核对工作站的记录。请求可能已经执行，只是确认消息没有到达设备。",
            filename: "Recovery.swift",
            code: """
            enum Delivery {
                case confirmed
                case awaitingReview
            }
            """,
            note: "确认前保留原文，标记为待核对。自动重发可能导致同一条命令执行两次。"
        ),
        DemoSession(
            id: "history", symbol: "clock.arrow.circlepath", title: "会话历史分页",
            prompt: "几千条消息的会话，怎么让首屏更快出现？",
            answer: "先展示最近一页。用户向上滚动时，以最早一条消息的序号为游标，继续加载更早的记录。",
            filename: "History.sql",
            code: """
            SELECT seq, body FROM messages
            WHERE conversation_id = ?
              AND seq < ?
            ORDER BY seq DESC
            LIMIT 50;
            """,
            note: "显示前按时间正序排列。插入旧消息时保留原来的滚动锚点，避免阅读位置跳动。"
        ),
        DemoSession(
            id: "review", symbol: "arrow.triangle.branch", title: "检查工作区改动",
            prompt: "提交前，怎么确认哪些文件已经暂存？",
            answer: "先看工作区概览，再逐行检查暂存区。下面的命令只读取当前仓库。",
            filename: "Terminal",
            code: """
            git status --short
            git diff --cached --stat
            git diff --cached
            """,
            note: "如果还想看未暂存的改动，使用 git diff。"
        ),
        DemoSession(
            id: "theme", symbol: "circle.lefthalf.filled", title: "深色模式下的正文",
            prompt: "怎么让正文在不同外观下都容易阅读？",
            answer: "用系统语义色区分正文和辅助信息。它们会跟随系统外观和对比度设置变化。",
            filename: "Message.swift",
            code: """
            Text(message)
                .foregroundStyle(.primary)
                .lineSpacing(4)
                .textSelection(.enabled)
            """,
            note: "给次要信息留出间距，避免用过浅的灰色来区分层次。"
        )
    ]
}

extension DemoSession {
    var messages: [ChatMessage] {
        [
            ChatMessage(id: id + ".prompt", role: .user, blocks: [.text(prompt)]),
            ChatMessage(id: id + ".reply", role: .assistant, blocks: [
                .text(answer), .code(filename: filename, source: code), .text(note)
            ])
        ]
    }
}
