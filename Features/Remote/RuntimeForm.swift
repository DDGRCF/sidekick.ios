import SwiftUI

struct RuntimeForm: View {
    let chat: RemoteChat
    let item: Fields
    @State private var selections: [String: Set<String>] = [:]
    @State private var custom: [String: String] = [:]
    @State private var feedback = ""

    private var questions: [Fields] { item.rows("questions") }
    private var id: String { item.string("request_id") }
    private var complete: Bool {
        !questions.isEmpty && questions.allSatisfy { question in
            let key = question.string("id")
            let count = (selections[key]?.count ?? 0) + (typed(key).isEmpty ? 0 : 1)
            return count > 0 && (question.flag("multi_select") || count == 1)
        }
    }

    private func typed(_ key: String) -> String {
        (custom[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        Section(item.string("title")) {
            Text(verbatim: item.string("detail")).font(.callout).textSelection(.enabled)
        }
        if item.number("kind") == 1 {
            let choices = item.rows("approval_options")
            TextField("反馈（可选）", text: $feedback, axis: .vertical)
            ForEach(choices.indices, id: \.self) { i in
                let option = choices[i]
                Section {
                    if !option.string("preview").isEmpty {
                        Text(verbatim: option.string("preview")).font(.footnote.monospaced()).textSelection(.enabled)
                    }
                    Text(option.string("description")).font(.footnote)
                    Button(option.string("label")) {
                        chat.reply(to: id, response: ["approval": ["decision": option.string("id"), "feedback": feedback]])
                    }.disabled(chat.busy).accessibilityIdentifier("approval-" + option.string("id"))
                }
            }
        } else if item.number("kind") == 2 {
            ForEach(questions.indices, id: \.self) { i in questionForm(questions[i]) }
            Button("提交回答") {
                let answers: [Fields] = questions.map { question in
                    let key = question.string("id")
                    return ["question_id": key, "selected_values": Array(selections[key] ?? []), "custom_text": typed(key)]
                }
                chat.reply(to: id, response: ["answers": ["items": answers]])
            }.disabled(!complete || chat.busy)
        }
        if item.flag("dismissible") {
            Button("取消此请求", role: .destructive) { chat.reply(to: id, response: ["cancel": Fields()]) }
                .disabled(chat.busy)
        }
    }

    private func questionForm(_ question: Fields) -> some View {
        let key = question.string("id")
        let options = question.rows("options")
        let multiple = question.flag("multi_select")
        return Section(question.string("header")) {
            Text(question.string("question"))
            ForEach(options.indices, id: \.self) { i in
                let option = options[i]
                let value = option.string("id")
                let chosen = selections[key]?.contains(value) == true
                Button {
                    if chosen { selections[key]?.remove(value) }
                    else if multiple { selections[key, default: []].insert(value) }
                    else { selections[key] = [value]; custom[key] = "" }
                } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(option.string("label"))
                            Text(option.string("description")).font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if chosen { Image(systemName: "checkmark") }
                    }
                }
            }
            if question.flag("allow_custom_answer") || options.isEmpty {
                TextField("自定义回答", text: Binding(get: { custom[key] ?? "" }, set: { newValue in
                    custom[key] = newValue
                    if !multiple && !typed(key).isEmpty { selections[key] = [] }
                }), axis: .vertical)
            }
        }
    }
}
