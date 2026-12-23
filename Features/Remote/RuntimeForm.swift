import SwiftUI

struct RuntimeForm: View {
    let chat: RemoteChat
    let item: Fields
    @State private var selections: [String: Set<String>] = [:]
    @State private var custom: [String: String] = [:]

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
        Section { requestTitle }
        if item.number("kind") == 2 {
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

    private var requestTitle: some View {
        let detail = item.string("detail")
        return VStack(alignment: .leading, spacing: 8) {
            Text(item.string("title").isEmpty ? NSLocalizedString("工作站请求", comment: "") : item.string("title"))
                .font(.title2.weight(.semibold))
            if !detail.isEmpty {
                Text(verbatim: detail).font(.callout).lineSpacing(4).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
                            if !option.string("description").isEmpty {
                                Text(option.string("description")).font(.footnote).foregroundStyle(.secondary)
                            }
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
