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
        if item.number("kind") == 1 {
            approval
        } else {
            Section {
                requestTitle
            }
        }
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
            Text(item.string("title").isEmpty ? "工作站请求" : item.string("title"))
                .font(.title2.weight(.semibold))
            if !detail.isEmpty {
                Text(verbatim: detail).font(.callout).lineSpacing(4).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var approval: some View {
        let choices = item.rows("approval_options")
        let previews = Set(choices.map { $0.string("preview") }.filter { !$0.isEmpty })
        let shared = previews.count == 1 ? previews.first : nil
        return VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 8) {
                Image(systemName: "hand.raised.fill").foregroundStyle(.orange)
                Text(verbatim: chat.entry.tool)
                Text(verbatim: (chat.entry.cwd as NSString).lastPathComponent)
                    .lineLimit(1).truncationMode(.middle)
            }.font(.footnote.monospaced()).foregroundStyle(.secondary)
            requestTitle
            if let shared { preview(shared) }
            TextField("补充反馈（可选）", text: $feedback, axis: .vertical)
                .font(.callout).lineLimit(1...5)
                .padding(.horizontal, 16).padding(.vertical, 14)
                .background(.primary.opacity(0.05), in: .rect(cornerRadius: 14))
            VStack(spacing: 12) {
                ForEach(choices.indices, id: \.self) { i in
                    let option = choices[i]
                    let decision = option.string("id")
                    if shared == nil && !option.string("preview").isEmpty {
                        preview(option.string("preview"))
                    }
                    if !option.string("description").isEmpty {
                        Text(verbatim: option.string("description")).font(.footnote).foregroundStyle(.secondary)
                    }
                    Button {
                        chat.reply(to: id, response: ["approval": ["decision": decision, "feedback": feedback]])
                    } label: {
                        Text(option.string("label").isEmpty ? decision : option.string("label"))
                            .font(.body.weight(.semibold))
                            .foregroundStyle(decision == "deny" ? Color.red : Color.primary)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(decision == "deny" ? Color.red.opacity(0.08) : SidekickStyle.prompt,
                                        in: .rect(cornerRadius: 14))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(chat.busy)
                    .accessibilityIdentifier("approval-" + decision)
                }
            }
        }
        .padding(.vertical, 4)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
    }

    private func preview(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.mint)
            Text(verbatim: text)
                .font(.callout.monospaced()).lineSpacing(4).foregroundStyle(.white)
                .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .background(SidekickStyle.editor, in: .rect(cornerRadius: 14))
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
