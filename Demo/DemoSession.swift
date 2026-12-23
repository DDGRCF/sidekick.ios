import Foundation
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
            id: "layout", symbol: "rectangle.split.2x1", title: NSLocalizedString("适配 iPad 分屏", comment: ""),
            prompt: NSLocalizedString("切换会话或缩小窗口后，怎么保留还没写完的草稿？", comment: ""),
            answer: NSLocalizedString("把草稿跟会话绑定。窗口宽度变化时，SwiftUI 可以重建输入框，再从同一个键读回文字。", comment: ""),
            filename: "DraftField.swift",
            code: """
            struct DraftField: View {
                @AppStorage("demo.draft.layout")
                private var draft = ""

                var body: some View {
                    TextField(NSLocalizedString("草稿", comment: ""), text: $draft)
                }
            }
            """,
            note: NSLocalizedString("这里用固定键演示。实际使用时，把 layout 换成当前会话的 ID，就能为每段对话保留独立草稿。", comment: "")
        ),
        DemoSession(
            id: "recovery", symbol: "arrow.triangle.2.circlepath", title: NSLocalizedString("断线恢复", comment: ""),
            prompt: NSLocalizedString("刚发完消息就断网了，重连后要再发一次吗？", comment: ""),
            answer: NSLocalizedString("先核对工作站的记录。请求可能已经执行，只是确认消息没有到达设备。", comment: ""),
            filename: "Recovery.swift",
            code: """
            enum Delivery {
                case confirmed
                case awaitingReview
            }
            """,
            note: NSLocalizedString("确认前保留原文，标记为待核对。自动重发可能导致同一条命令执行两次。", comment: "")
        ),
        DemoSession(
            id: "history", symbol: "clock.arrow.circlepath", title: NSLocalizedString("会话历史分页", comment: ""),
            prompt: NSLocalizedString("几千条消息的会话，怎么让首屏更快出现？", comment: ""),
            answer: NSLocalizedString("先展示最近一页。用户向上滚动时，以最早一条消息的序号为游标，继续加载更早的记录。", comment: ""),
            filename: "History.sql",
            code: """
            SELECT seq, body FROM messages
            WHERE conversation_id = ?
              AND seq < ?
            ORDER BY seq DESC
            LIMIT 50;
            """,
            note: NSLocalizedString("显示前按时间正序排列。插入旧消息时保留原来的滚动锚点，避免阅读位置跳动。", comment: "")
        ),
        DemoSession(
            id: "review", symbol: "arrow.triangle.branch", title: NSLocalizedString("检查工作区改动", comment: ""),
            prompt: NSLocalizedString("提交前，怎么确认哪些文件已经暂存？", comment: ""),
            answer: NSLocalizedString("先看工作区概览，再逐行检查暂存区。下面的命令只读取当前仓库。", comment: ""),
            filename: "Terminal",
            code: """
            git status --short
            git diff --cached --stat
            git diff --cached
            """,
            note: NSLocalizedString("如果还想看未暂存的改动，使用 git diff。", comment: "")
        ),
        DemoSession(
            id: "theme", symbol: "circle.lefthalf.filled", title: NSLocalizedString("深色模式下的正文", comment: ""),
            prompt: NSLocalizedString("怎么让正文在不同外观下都容易阅读？", comment: ""),
            answer: NSLocalizedString("用系统语义色区分正文和辅助信息。它们会跟随系统外观和对比度设置变化。", comment: ""),
            filename: "Message.swift",
            code: """
            Text(message)
                .foregroundStyle(.primary)
                .lineSpacing(4)
                .textSelection(.enabled)
            """,
            note: NSLocalizedString("给次要信息留出间距，避免用过浅的灰色来区分层次。", comment: "")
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
