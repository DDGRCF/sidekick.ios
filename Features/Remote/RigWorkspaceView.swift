import SwiftUI

/// Each workspace has its own coordinator. Changing the selection discards pending view updates.
struct RigWorkspaceView: View {
    let space: RemoteWorkspace
    let open: (RemoteEntry) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selection = ""

    var body: some View {
        NavigationStack {
            if let link = space.link, let first = space.folders.first {
                let cwd = space.folders.contains(selection) ? selection : first
                RigConversation(link: link, cwd: cwd, open: open)
                    .id(cwd)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("rig.close") { dismiss() }
                        }
                        ToolbarItem(placement: .principal) {
                            Menu {
                                ForEach(space.folders, id: \.self) { path in
                                    Button { selection = path } label: { Text(verbatim: path) }
                                }
                            } label: {
                                VStack(spacing: 1) {
                                    Text(verbatim: "Rig").font(.headline)
                                    Text(verbatim: URL(fileURLWithPath: cwd).lastPathComponent)
                                        .font(.caption).lineLimit(1)
                                }
                            }
                        }
                    }
            } else {
                Text("rig.error")
            }
        }
    }
}

private struct RigConversation: View {
    let link: any ChatChannel
    let cwd: String
    let open: (RemoteEntry) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scene
    @FocusState private var focused: Bool
    @State private var data: Fields = [:]
    @State private var draft = ""
    @State private var solo = false
    @State private var writing = false
    @State private var failure = false
    @State private var showMemory = false
    @State private var fact = ""
    @State private var showSuggestions = false
    @State private var questions: [String]?
    @State private var suggestError = false
    @State private var pending: Fields?
    @State private var clear = false
    @State private var revision = 0

    private var idle: Bool { data.string("phase") == "idle" && !writing }
    private var lines: [Fields] { data.rows("lines") }
    private var expanded: Bool { focused || !draft.isEmpty }
    private var valid: Bool {
        idle && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && draft.utf8.count <= 8192
    }
    private var memory: [String] { data["memories"] as? [String] ?? [] }

    var body: some View {
        VStack(spacing: 6) {
            transcript
            if failure || !data.string("notice").isEmpty {
                HStack {
                    Text(LocalizedStringKey(failure ? "rig.error" : "rig.model"))
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("rig.retry") { perform("state") }
                }
            } else if !idle {
                HStack {
                    ProgressView().controlSize(.small)
                    Text(status(data.string("phase"))).font(.footnote)
                }
            }
            recommendations
            composer
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .frame(maxWidth: SidekickStyle.readingWidth).frame(maxWidth: .infinity)
        .background(SidekickStyle.paper)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("rig.memory", systemImage: "brain") { showMemory = true }
                    Button("rig.new", systemImage: "square.and.pencil") { clear = true }.disabled(!idle)
                } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityLabel("rig.actions")
            }
        }
        .sheet(isPresented: $showMemory) { memoryView }
        .confirmationDialog("rig.confirm", isPresented: Binding(
            get: { pending != nil }, set: { if !$0 { pending = nil } }),
            titleVisibility: .visible, presenting: pending) { call in
            Button("rig.promote") { perform("promote", call: call) }
            Button("rig.cancel", role: .cancel) {}
        }
        .confirmationDialog("rig.clear", isPresented: $clear, titleVisibility: .visible) {
            Button("rig.new", role: .destructive) { perform("clear") }
        }
        .task(id: "\(revision)-\(scene == .active)-\(writing)") {
            guard scene == .active, !writing else { return }
            await follow()
        }
        .task(id: "\(showSuggestions)-\(data.string("turn_id"))-\(idle)") {
            guard showSuggestions, idle else { return }
            await suggest()
        }
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if lines.isEmpty {
                        Text("rig.intro").foregroundStyle(.secondary).padding(.vertical, 16)
                    }
                    ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                        let mine = line.string("role") == "user"
                        let turn = line.string("turn_id")
                        if line.string("role") == "memory_candidate" {
                            HStack {
                                Image(systemName: "brain").foregroundStyle(SidekickStyle.accent)
                                VStack(alignment: .leading) {
                                    Text("rig.candidate").font(.caption).foregroundStyle(.secondary)
                                    Text(verbatim: line.string("text")).font(.subheadline)
                                }
                                Spacer()
                                Button("rig.save") { perform("remember", text: line.string("text")) }
                                    .disabled(!idle)
                            }
                        } else if line.string("role") == "assistant" {
                            MessageProse(source: line.string("text"), term: "")
                        } else if line.string("role") == "transfer" {
                            HStack {
                                Text(verbatim: line.string("text").components(separatedBy: " · ").first ?? "")
                                Text("rig.independent")
                            }.font(.caption).foregroundStyle(.secondary)
                        } else {
                            Text(verbatim: line.string("text"))
                                .textSelection(.enabled)
                                .padding(mine ? 12 : 0)
                                .background(mine ? SidekickStyle.accent.opacity(0.1) : Color.clear, in: .rect(cornerRadius: 17))
                                .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
                        }
                        if line.string("role") == "assistant",
                           !lines.prefix(index).contains(where: { $0.string("turn_id") == turn && $0.string("role") == "assistant" }) {
                            let calls = data.rows("calls").filter { $0.string("turn_id") == turn }
                            if !calls.isEmpty {
                                RigCalls(calls: calls, writing: writing, action: handleCall)
                                    .id(turn)
                            }
                        }
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }.padding(.top, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: "\(lines.count)-\(data.string("phase"))-\(data.rows("calls").count)") { _, _ in
                proxy.scrollTo("bottom", anchor: .bottom)
            }
        }
    }

    @ViewBuilder private var recommendations: some View {
        if !solo, let mention = RigMention(draft, tools: data["tools"] as? [String] ?? []) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(mention.choices, id: \.self) { name in
                        Button {
                            draft = mention.prefix + "@" + name + " "
                            focused = true
                        } label: { Text(verbatim: name) }
                    }
                }.buttonStyle(.bordered)
            }
        } else if showSuggestions {
            if suggestError { Text("rig.error").font(.caption) }
            else if let questions {
                if questions.isEmpty { Text("rig.empty").font(.caption) }
                ForEach(questions, id: \.self) { question in
                    Button { perform("send", text: question) } label: {
                        Text(verbatim: question).font(.footnote).lineLimit(2)
                            .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                    }.disabled(!idle)
                }
            } else { ProgressView().controlSize(.small) }
        }
    }

    private var composer: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                if !expanded { bolt }
                TextField(LocalizedStringKey(solo ? "rig.send" : "rig.hint"), text: $draft, axis: .vertical)
                    .focused($focused).lineLimit(1...(expanded ? 6 : 1)).autocorrectionDisabled()
                    .padding(.horizontal, expanded ? 12 : 0)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture { focused = true }
                    .onChange(of: draft) { _, _ in showSuggestions = false }
                if !expanded { send }
            }
            if expanded {
                HStack {
                    bolt
                    Button { solo.toggle() } label: {
                        Label(LocalizedStringKey(solo ? "rig.solo" : "rig.auto"), systemImage: "arrow.triangle.branch")
                            .font(.footnote.weight(.medium))
                    }
                    Spacer()
                    send
                }
            }
        }.padding(8).modifier(ComposerSurface(focused: focused))
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: expanded)
    }

    private var bolt: some View {
        Button {
            questions = nil
            suggestError = false
            showSuggestions.toggle()
        } label: {
            Image(systemName: showSuggestions ? "chevron.down" : "bolt")
                .frame(width: 40, height: 44)
        }.accessibilityLabel("rig.suggest").disabled(!idle && !showSuggestions)
    }

    private var send: some View {
        ComposerSendButton(ready: valid) { perform("send", text: draft) }
    }

    private var memoryView: some View {
        NavigationStack {
            List {
                Text("rig.memory_note").font(.footnote).foregroundStyle(.secondary)
                TextField("rig.fact", text: $fact, axis: .vertical)
                Button("rig.save") { perform("remember", text: fact) }
                    .disabled(!idle || fact.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || fact.utf8.count > 768)
                if failure { Text("rig.error").foregroundStyle(.red) }
                ForEach(memory, id: \.self) { value in
                    HStack {
                        Text(verbatim: value)
                        Spacer()
                        Button("rig.forget", role: .destructive) { perform("forget", text: value) }.disabled(!idle)
                    }
                }
            }
            .navigationTitle("rig.memory")
            .toolbar { Button("rig.close") { showMemory = false } }
        }
    }

    private func handleCall(_ action: String, _ call: Fields) {
        if action == "promote" { pending = call }
        else { perform(action, call: call) }
    }

    private func perform(_ action: String, text: String = "", call: Fields = [:]) {
        guard !writing else { return }
        writing = true
        failure = false
        showSuggestions = false
        revision += 1
        let request: Fields = ["cwd": cwd, "action": action, "text": text, "mode": solo ? "solo" : "auto",
            "turn_id": action == "send" ? UUID().uuidString : call.string("turn_id"),
            "session_id": call.string("session_id"), "conversation_id": call.string("conversation_id")]
        Task { @MainActor in
            defer { writing = false }
            do {
                if action != "open" {
                    data = try await link.call("rig", request, "rig_resp")
                    if action == "send", draft == text { draft = ""; focused = false }
                    if action == "remember", fact == text { fact = "" }
                }
                if action == "open" || action == "promote" {
                    guard let target = RigSession(call),
                          action == "open" || target.transferred(in: data) else { throw LinkError.invalid }
                    let rows = try await link.call("list_sessions", [:], "sessions")
                    guard let entry = target.entry(in: rows) else { throw LinkError.invalid }
                    open(entry)
                }
            } catch { failure = true }
        }
    }

    private func follow() async {
        let stamp = revision
        do {
            repeat {
                let snapshot = try await link.call("rig", ["action": "state", "cwd": cwd], "rig_resp")
                guard !Task.isCancelled, revision == stamp else { return }
                data = snapshot
                if idle { return }
                try await Task.sleep(for: .milliseconds(1100))
            } while !Task.isCancelled
        } catch { if !Task.isCancelled && revision == stamp { failure = true } }
    }

    private func suggest() async {
        do {
            let turn = data.string("turn_id")
            let reply = try await link.call("rig", ["action": "suggest", "cwd": cwd, "turn_id": turn, "text": locale.identifier], "rig_resp")
            guard !Task.isCancelled, showSuggestions, data.string("turn_id") == turn else { return }
            questions = reply["suggestions"] as? [String] ?? []
        } catch { if !Task.isCancelled { suggestError = true } }
    }
}

private func status(_ code: String) -> LocalizedStringKey {
    let key = ["starting", "working", "summarizing", "question", "approval", "timeout", "closed",
               "failed", "stopped", "independent", "finished", "done"].contains(code) ? code : "thinking"
    return LocalizedStringKey("rig." + key)
}

private struct RigCalls: View {
    let calls: [Fields]
    let writing: Bool
    let action: (String, Fields) -> Void
    @State private var expanded = true

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            ForEach(Array(calls.enumerated()), id: \.offset) { _, call in
                let phase = call.string("status")
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        AgentIcon(tool: call.string("tool"), size: 22)
                        Text(verbatim: call.string("tool")).font(.subheadline.bold())
                        Spacer()
                        Text(status(phase)).font(.caption).foregroundStyle(SidekickStyle.accent)
                    }
                    Text(verbatim: call.string("instruction")).font(.subheadline)
                    if !call.string("preview").isEmpty {
                        Text(verbatim: call.string("preview")).font(.footnote).foregroundStyle(.secondary)
                    }
                    if !call.string("conversation_id").isEmpty, phase != "closed" {
                        HStack {
                            Button("rig.open") { action("open", call) }
                            if phase != "independent" {
                                Button("rig.promote") { action("promote", call) }
                                if ["starting", "working", "approval", "question"].contains(phase) {
                                    Button("rig.interrupt") { action("interrupt", call) }
                                }
                            }
                        }.font(.footnote).disabled(writing)
                    }
                }.padding(12).background(SidekickStyle.sidebar, in: .rect(cornerRadius: 14))
            }
        } label: {
            HStack {
                Label("rig.agent", systemImage: "arrow.triangle.branch")
                Text(verbatim: String(calls.count))
            }.font(.footnote.weight(.semibold))
        }
    }
}
