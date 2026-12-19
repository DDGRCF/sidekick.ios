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
        print("Chat search and quotation passed")
    }
}
