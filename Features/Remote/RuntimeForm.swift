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
        let detail = item.string("detail")
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text(item.string("title").isEmpty ? "工作站请求" : item.string("title"))
                    .font(.headline)
                if !detail.isEmpty {
                    Text(verbatim: detail).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
            .padding(.vertical, 4)
        }
        if item.number("kind") == 1 {
            let choices = item.rows("approval_options")
            let previews = choices.map { $0.string("preview") }.filter { !$0.isEmpty }
            let common = Set(previews).count == 1 && previews.count == choices.count ? previews.first : nil
            if let common {
                Section { preview(common) }
            }
            Section {
                ForEach(choices.indices, id: \.self) { i in
                    let option = choices[i]
                    VStack(alignment: .leading, spacing: 4) {
                        if common == nil && !option.string("preview").isEmpty {
                            preview(option.string("preview"))
                        }
                        if !option.string("description").isEmpty {
                            Text(verbatim: option.string("description")).font(.footnote).foregroundStyle(.secondary)
                        }
                        Button {
                            chat.reply(to: id, response: ["approval": ["decision": option.string("id"), "feedback": feedback]])
                        } label: {
                            Text(option.string("label").isEmpty ? option.string("id") : option.string("label"))
                                .font(.body.weight(.medium))
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .disabled(chat.busy)
                        .accessibilityIdentifier("approval-" + option.string("id"))
                    }
                    .padding(.vertical, 2)
                    .listRowInsets(EdgeInsets(top: 2, leading: 18, bottom: 2, trailing: 18))
                }
            }
            Section {
                TextField("反馈（可选）", text: $feedback, axis: .vertical)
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

    private func preview(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.footnote.monospaced())
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(.primary.opacity(0.05), in: .rect(cornerRadius: 10))
            .padding(.top, 8)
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
