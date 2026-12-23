import SwiftUI

struct AgentPreferences: View {
    let chat: RemoteChat
    @State private var saved: Fields?
    @State private var clear = false

    var body: some View {
        Section {
            if let saved {
                if !saved.string("model").isEmpty {
                    LabeledContent("默认模型", value: saved.string("model"))
                    if !saved.string("thinking_level").isEmpty {
                        LabeledContent("推理强度", value: saved.string("thinking_level"))
                    }
                    Button("清除默认设置", role: .destructive) { clear = true }
                }
                Button("将当前选择设为默认") {
                    chat.perform {
                        let value = try await chat.link.call("set_agent_default", [
                            "tool": chat.entry.tool, "model": chat.options.modelID,
                            "thinking_level": chat.config.string("thinking_level")
                        ], "agent_default_resp")
                        self.saved = value.object("default")
                    }
                }
            }
        } header: {
            if saved != nil { Text(String(format: NSLocalizedString("工作站 · %1$@ 的新会话", comment: ""), "\(chat.entry.tool)")) }
        }
        .disabled(chat.busy)
        .task {
            let result = try? await chat.link.call("get_agent_default", ["tool": chat.entry.tool], "agent_default_resp")
            saved = result?.object("default")
        }
        .confirmationDialog("清除工作站上此工具的默认模型与推理强度？", isPresented: $clear, titleVisibility: .visible) {
            Button("清除", role: .destructive) {
                chat.perform {
                    _ = try await chat.link.call("clear_agent_default", ["tool": chat.entry.tool])
                    saved = [:]
                }
            }
        }
    }
}
