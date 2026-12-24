import SwiftUI

/// Each workspace has its own coordinator. Changing the selection discards pending view updates.
struct RigWorkspaceView: View {
    let space: RemoteWorkspace
    let open: (RemoteEntry) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selection = ""
    @State private var drafts: [String: String] = [:]
    @State private var policyByFolder: [String: String] = [:]
    @State private var skillByFolder: [String: String] = [:]
    @State private var soloByFolder: [String: Bool] = [:]

    var body: some View {
        NavigationStack {
            if let link = space.link, let first = space.folders.first {
                let cwd = space.folders.contains(selection) ? selection : first
                RigConversation(link: link, cwd: cwd, people: space.rigPeople, open: open, folders: space.folders, select: { selection = $0 },
                                draft: Binding(get: { drafts[cwd] ?? "" }, set: { drafts[cwd] = $0 }),
                                solo: Binding(get: { soloByFolder[cwd] ?? false }, set: { soloByFolder[cwd] = $0 }),
                                skill: Binding(get: { skillByFolder[cwd] ?? "" }, set: { skillByFolder[cwd] = $0 }),
                                policy: Binding(get: { policyByFolder[cwd] ?? "review" }, set: { policyByFolder[cwd] = $0 }))
                    .id(cwd)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("rig.close") { dismiss() }
                        }
                    }
            } else {
                Text("rig.error")
            }
        }
        .modifier(RigBunnyProvider())
    }
}

private struct RigConversation: View {
    let link: any ChatChannel
    let cwd: String
    let people: RigPeople
    let open: (RemoteEntry) -> Void
    let folders: [String]
    let select: (String) -> Void
    @State private var editing: RigIdentity?
    private var host: RigIdentity { people["Rig"] }
    @State private var settled = false
    private var hostPhase: String {
        if failure || !data.string("notice").isEmpty { return "still" }
        if data.string("phase") == "working", !data.rows("calls").contains(where: {
            $0.string("turn_id") == data.string("turn_id") && $0.string("status") != "starting"
        }) { return "dispatch" }
        if !idle { return data.string("phase") }
        if host.portrait == RigIdentity.riveBunny && settled { return "idle" }
        return lines.last?.string("role") == "assistant" ? "done" : "idle"
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scene
    @FocusState private var focused: Bool
    @State private var data: Fields = [:]
    @Binding var draft: String
    @State private var followsLatest = true
    @State private var scrolling = false
    @State private var scrollRequest = 0
    @State private var interrupt: Fields?
    @State private var sending = false
    @Binding var solo: Bool
    @Binding var skill: String
    @State private var pickingSkill = false
    @Binding var policy: String
    @State private var reviewID = ""
    private var running: Bool {
        !data.string("tool_policy").isEmpty && !["", "idle", "stopping"].contains(data.string("phase"))
    }
    private var canSteer: Bool {
        running && !writing && data.string("approval_id").isEmpty && draft.utf8.count <= 4096
    }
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
    private var expanded: Bool { focused || !draft.isEmpty || !skill.isEmpty }
    private var valid: Bool {
        (idle || canSteer) && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && draft.utf8.count <= 8192
    }
    private var memory: [String] { data["memories"] as? [String] ?? [] }

    var body: some View {
        VStack(spacing: 6) {
            transcript
            if !failure && data.string("notice") == "stopped" {
                Text("rig.turn_stopped").font(.footnote).foregroundStyle(.secondary)
            } else if failure || !data.string("notice").isEmpty {
                HStack {
                    Text(LocalizedStringKey(failure ? "rig.error" : "rig.model"))
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("rig.retry") { perform("state") }
                }
            }
            if running { controls }
            recommendations
            composer
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .frame(maxWidth: SidekickStyle.readingWidth).frame(maxWidth: .infinity)
        .background(SidekickStyle.paper)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(data.string("turn_id"))-\(idle)") {
            settled = false
            guard idle else { return }
            do {
                try await Task.sleep(for: .milliseconds(1250))
                settled = true
            } catch { return }
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                HStack(spacing: 7) {
                    Button { editing = host } label: {
                        RigPortrait(person: host, size: 34, phase: hostPhase)
                    }.accessibilityLabel("rig.edit")
                    Menu {
                        ForEach(folders, id: \.self) { path in
                            Button { select(path) } label: { Text(verbatim: path) }
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 5) {
                                Text(verbatim: host.name).font(.headline).lineLimit(1)
                                if !idle && !failure && !sending {
                                    ProgressView().controlSize(.mini)
                                    if !writing && !data.string("phase").isEmpty {
                                        Text(status(data.string("phase"))).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                            HStack(spacing: 3) {
                                Text(verbatim: URL(fileURLWithPath: cwd).lastPathComponent).lineLimit(1)
                                Image(systemName: "chevron.down").font(.caption2)
                            }.font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .disabled(writing)
            }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("rig.edit", systemImage: "person.crop.circle") { editing = host }
                    Button("rig.memory", systemImage: "brain") { showMemory = true }
                    Button("rig.new", systemImage: "square.and.pencil") { clear = true }.disabled(!idle)
                } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityLabel("rig.actions")
            }
        }
        .sheet(isPresented: $showMemory) { memoryView }
        .sheet(item: $editing) { profile in
            RigIdentityEditor(people: people, profile: profile)
        }
        .confirmationDialog("rig.confirm", isPresented: Binding(
            get: { pending != nil }, set: { if !$0 { pending = nil } }),
            titleVisibility: .visible, presenting: pending) { call in
            Button("rig.promote") { perform("promote", call: call) }
            Button("rig.cancel", role: .cancel) {}
        }
        .confirmationDialog("rig.interrupt_confirm", isPresented: Binding(
            get: { interrupt != nil }, set: { if !$0 { interrupt = nil } }),
            titleVisibility: .visible, presenting: interrupt) { call in
            Button("rig.interrupt", role: .destructive) { perform("interrupt", call: call) }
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
        let rows = RigTranscriptRow.rows(in: data)
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if rows.isEmpty && !data.string("phase").isEmpty {
                        RigWelcome(people: people, tools: data["tools"] as? [String] ?? []) { editing = $0 }
                    }
                    ForEach(rows) { row in
                        let line = row.line
                        let mine = line.string("role") == "user"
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
                            VStack(alignment: .leading, spacing: 7) {
                                Button { editing = host } label: {
                                    HStack(spacing: 7) {
                                        RigPortrait(person: host, size: 26)
                                        Text(verbatim: host.name).font(.subheadline.weight(.semibold))
                                    }
                                }.buttonStyle(.plain)
                                MessageProse(source: line.string("text"), term: "")
                                if !row.calls.isEmpty {
                                    RigCalls(calls: row.calls, people: people, edit: { editing = $0 },
                                             writing: writing, action: handleCall)
                                        .padding(.top, 5)
                                }
                            }
                        } else if ["tool", "tool_error"].contains(line.string("role")) {
                            RigToolTrace(tool: line.string("text"), unavailable: line.string("role") == "tool_error")
                        } else if line.string("role") == "transfer" {
                            HStack {
                                Text(verbatim: line.string("text").components(separatedBy: " · ").first ?? "")
                                Text("rig.independent")
                            }.font(.caption).foregroundStyle(.secondary)
                        } else {
                            Text(verbatim: line.string("text"))
                                .textSelection(.enabled)
                                .padding(.horizontal, mine ? 16 : 0).padding(.vertical, mine ? 11 : 0)
                                .background(mine ? SidekickStyle.prompt : Color.clear, in: .rect(cornerRadius: 21))
                                .padding(.leading, mine ? 40 : 0)
                                .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
                        }
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }.padding(.top, 14)
            }
            .defaultScrollAnchor(followsLatest ? .bottom : nil, for: .sizeChanges)
            .scrollDismissesKeyboard(.interactively)
            .onScrollPhaseChange { _, phase, context in
                scrolling = phase == .interacting || phase == .decelerating
                if scrolling || phase == .idle {
                    let g = context.geometry
                    followsLatest = g.contentSize.height - g.visibleRect.maxY < 24
                }
            }
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentSize.height - geometry.visibleRect.maxY < 24
            } action: { _, nearBottom in
                if scrolling || nearBottom { followsLatest = nearBottom }
            }
            .onChange(of: rows.last?.id) { _, _ in
                if followsLatest && !scrolling { proxy.scrollTo("bottom", anchor: .bottom) }
            }
            .onChange(of: scrollRequest) { _, _ in
                followsLatest = true
                proxy.scrollTo("bottom", anchor: .bottom)
            }
            .overlay(alignment: .bottom) {
                if !followsLatest && !rows.isEmpty {
                    Button("回到最新", systemImage: "arrow.down") {
                        followsLatest = true
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) {
                            proxy.scrollTo("bottom", anchor: .bottom)
                        }
                    }
                    .font(.footnote.weight(.medium))
                    .padding(.horizontal, 16).frame(minHeight: 44).glassEffect()
                    .padding(.bottom, 6).accessibilityIdentifier("jumpToLatest")
                }
            }
        }
    }

    @ViewBuilder private var recommendations: some View {
        if !showSuggestions, !solo, let mention = RigMention(draft, tools: data["tools"] as? [String] ?? [], alias: { people[$0].name }) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(mention.choices, id: \.self) { name in
                        Button {
                            draft = mention.prefix + "@" + name + " "
                            focused = true
                        } label: {
                            HStack(spacing: 6) {
                                RigPortrait(person: people[name], size: 22)
                                Text(verbatim: people[name].label)
                            }
                        }
                    }
                }.buttonStyle(.bordered)
            }
        } else if showSuggestions {
            Group {
                if suggestError { Text("rig.error").font(.footnote) }
                else if let questions {
                    if questions.isEmpty { Text("rig.empty").font(.footnote) }
                    else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(questions, id: \.self) { question in
                                    Button { perform("send", text: question) } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: "lightbulb").font(.system(size: 16))
                                            Text(verbatim: question.replacingOccurrences(of: "\n", with: " "))
                                                .font(.subheadline).lineLimit(1).fixedSize()
                                        }.padding(.horizontal, 10).padding(.vertical, 6)
                                            .overlay(Capsule().stroke(SidekickStyle.rule))
                                            .frame(minHeight: 44).contentShape(Rectangle())
                                    }.buttonStyle(.plain).disabled(!idle)
                                }
                            }.padding(.horizontal, 1)
                        }
                    }
                } else { ProgressView().controlSize(.small) }
            }.foregroundStyle(.secondary).frame(minHeight: 44)
        }
    }

    private var controls: some View {
        let token = data.string("approval_id")
        return HStack(spacing: 8) {
            if !data.string("active_tool").isEmpty {
                RigToolTrace(tool: data.string("active_tool"), unavailable: false)
            }
            Spacer()
            if !token.isEmpty {
                Button("rig.review_step") { reviewID = token }
            }
            Button("rig.stop_turn", role: .destructive) { perform("stop") }
        }.font(.footnote).disabled(writing)
        .sheet(isPresented: Binding(get: { !token.isEmpty && reviewID == token },
                                    set: { if !$0 { reviewID = "" } })) {
            VStack(alignment: .leading, spacing: 16) {
                RigToolTrace(tool: data.string("active_tool"), unavailable: false)
                Text("rig.approval_hint").font(.footnote).foregroundStyle(.secondary)
                ScrollView {
                    Text(verbatim: data.string("approval_preview")).font(.system(.footnote, design: .monospaced))
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack {
                    Button("rig.reject_once", role: .destructive) {
                        reviewID = ""
                        perform("reject", approval: token)
                    }
                    Spacer()
                    Button("rig.accept_once") {
                        reviewID = ""
                        perform("approve", approval: token)
                    }.buttonStyle(.borderedProminent)
                }.disabled(writing)
            }.padding().presentationDetents([.medium, .large])
        }
    }

    private var skillPicker: some View {
        let entries = data.rows("skills")
        return NavigationStack {
            List {
                Section {
                    Button { skill = ""; pickingSkill = false } label: {
                        HStack {
                            Text("rig.skill_auto")
                            Spacer()
                            if skill.isEmpty { Image(systemName: "checkmark") }
                        }
                    }
                    ForEach(entries.indices, id: \.self) { index in
                        let entry = entries[index]
                        let name = entry.string("name")
                        Button { skill = name; pickingSkill = false } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(verbatim: name).font(.body.weight(.medium))
                                    if !entry.string("description").isEmpty {
                                        Text(verbatim: entry.string("description")).font(.footnote)
                                            .foregroundStyle(.secondary).lineLimit(3)
                                    }
                                }
                                Spacer()
                                if skill == name { Image(systemName: "checkmark") }
                            }
                        }
                    }
                } header: { Text("rig.skill_note").textCase(nil) }
            }
            .navigationTitle("rig.skill")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("rig.close") { pickingSkill = false } }
        }.presentationDetents([.medium, .large])
    }

    private var composer: some View {
        ZStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 0) {
                TextField(LocalizedStringKey(running ? "rig.steer_hint" : (solo ? "rig.send" : "rig.hint")), text: $draft, axis: .vertical)
                    .focused($focused).lineLimit(1...(expanded ? 6 : 1)).autocorrectionDisabled()
                    .padding(.horizontal, expanded ? 12 : 48)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture { focused = true }
                    .onChange(of: draft) { _, _ in showSuggestions = false }
                if !running && !solo && !skill.isEmpty {
                    Button { skill = "" } label: {
                        HStack(spacing: 6) {
                            Text(verbatim: skill).lineLimit(1)
                            Image(systemName: "xmark").accessibilityLabel("rig.skill_clear")
                        }
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Color.accentColor.opacity(0.1), in: Capsule())
                    }.disabled(sending).padding(.horizontal, 12)
                }
                if expanded && !running {
                    ScrollView(.horizontal) {
                        HStack(spacing: 12) {
                            Button { solo.toggle(); skill = "" } label: {
                                Label(LocalizedStringKey(solo ? "rig.solo" : "rig.auto"), systemImage: "arrow.triangle.branch")
                            }
                            if !solo && !data.string("tool_policy").isEmpty {
                                if !data.rows("skills").isEmpty {
                                    Button { pickingSkill = true } label: {
                                        Image(systemName: "puzzlepiece.extension").font(.body)
                                            .frame(minWidth: 36, minHeight: 44)
                                    }.accessibilityLabel("rig.skill").disabled(sending)
                                }
                                Menu {
                                    Picker(selection: $policy) {
                                        Text("rig.policy_read").tag("read")
                                        Text("rig.policy_review").tag("review")
                                        Text("rig.policy_edit").tag("edit")
                                    } label: { EmptyView() }
                                } label: { Text(LocalizedStringKey("rig.policy_" + policy)) }
                            }
                        }.font(.footnote.weight(.medium)).frame(minHeight: 44)
                    }.scrollIndicators(.hidden).padding(.horizontal, 48)
                }
            }
            HStack { bolt; Spacer(); send }
        }.padding(8).modifier(ComposerSurface(focused: focused))
            .sheet(isPresented: $pickingSkill) { skillPicker }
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

    @ViewBuilder private var send: some View {
        if sending {
            ProgressView().controlSize(.small).frame(width: 44, height: 44).accessibilityLabel("rig.sending")
        } else {
            ComposerSendButton(ready: valid) { perform(idle ? "send" : "steer", text: draft) }
        }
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
        else if action == "interrupt" { interrupt = call }
        else { perform(action, call: call) }
    }

    private func perform(_ action: String, text: String = "", call: Fields = [:], approval: String = "") {
        guard !writing else { return }
        writing = true
        sending = action == "send" || action == "steer"
        failure = false
        showSuggestions = false
        revision += 1
        let request: Fields = ["cwd": cwd, "action": action, "text": text, "mode": solo ? "solo" : "auto",
            "approval_id": approval,
            "skill": action == "send" && !solo ? skill : "",
            "tool_policy": action == "send" && !data.string("tool_policy").isEmpty ? policy : "",
            "turn_id": action == "send" ? UUID().uuidString : (call.isEmpty ? data.string("turn_id") : call.string("turn_id")),
            "session_id": call.string("session_id"), "conversation_id": call.string("conversation_id")]
        if action == "send", policy == "edit" { policy = "review" }
        Task { @MainActor in
            defer { writing = false; sending = false }
            do {
                if action != "open" {
                    data = try await link.call("rig", request, "rig_resp")
                    if action == "send", skill == request.string("skill") { skill = "" }
                    if action == "send" || action == "steer" {
                        scrollRequest += 1
                        if draft == text { draft = ""; focused = false }
                    }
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
                if running { pickingSkill = false }
                if idle {
                    if !snapshot.rows("skills").contains(where: { $0.string("name") == skill }) { skill = "" }
                    return
                }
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

private struct RigToolTrace: View {
    let tool: String
    let unavailable: Bool

    var body: some View {
        let known = ["list_agents", "recall_memory", "reflect_memory", "read_conversation", "read_message", "list_artifacts", "read_artifact",
                     "list_dir", "find", "grep", "read", "write", "edit", "git_diff", "git_status", "shell", "list_skills", "read_skill", "parallel", "send_agent", "mcp_list", "mcp_call"]
        HStack(spacing: 7) {
            Image(systemName: unavailable ? "exclamationmark.circle" : "doc.text.magnifyingglass")
            Text(LocalizedStringKey("rig.tool." + (known.contains(tool) ? tool : "other")))
            if unavailable { Text("rig.tool.unavailable") }
        }
        .font(.footnote).foregroundStyle(unavailable ? SidekickStyle.approval : Color.secondary)
    }
}

private struct RigCalls: View {
    let calls: [Fields]
    let people: RigPeople
    let edit: (RigIdentity) -> Void
    let writing: Bool
    let action: (String, Fields) -> Void
    @State private var expanded = true
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(reduced ? nil : .easeInOut(duration: 0.2)) { expanded.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.triangle.branch").foregroundStyle(SidekickStyle.accent)
                    Text("rig.agent").fontWeight(.semibold)
                    Spacer()
                    Text(verbatim: String(format: NSLocalizedString("rig.progress", comment: ""),
                                          calls.filter { $0.string("status") == "done" }.count, calls.count))
                        .font(.caption).foregroundStyle(.secondary)
                    Image(systemName: "chevron.down").font(.caption).foregroundStyle(.secondary)
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                }
                .font(.subheadline).frame(minHeight: 46).contentShape(Rectangle())
            }.buttonStyle(.plain)
            if expanded {
                ForEach(Array(calls.enumerated()), id: \.offset) { _, call in
                    Divider()
                    member(call)
                }
            }
        }
        .padding(.horizontal, 14)
        .background(SidekickStyle.surface, in: .rect(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(SidekickStyle.rule))
    }

    private func member(_ call: Fields) -> some View {
        let phase = call.string("status")
        let person = people[call.string("tool")]
        let linked = RigSession(call) != nil && phase != "closed"
        return HStack(alignment: .top, spacing: 0) {
            Button { edit(person) } label: {
                RigPortrait(person: person, size: 34, phase: phase)
                    .frame(width: 44, height: 44, alignment: .topLeading).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("rig.edit")
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Button { edit(person) } label: {
                        Text(verbatim: person.label).font(.subheadline.weight(.semibold)).lineLimit(1)
                    }.buttonStyle(.plain)
                    Spacer(minLength: 4)
                    badge(phase)
                }
                if !person.bio.isEmpty {
                    Text(verbatim: person.bio).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Text(verbatim: call.string("instruction")).font(.subheadline)
                if !call.string("preview").isEmpty {
                    Text(verbatim: call.string("preview")).font(.footnote).foregroundStyle(.secondary)
                        .lineLimit(5).textSelection(.enabled)
                }
                if linked {
                    ViewThatFits(in: .horizontal) {
                        callActions(call, phase: phase)
                        ScrollView(.horizontal, showsIndicators: false) { callActions(call, phase: phase) }
                    }
                }
            }
        }.padding(.top, 12).padding(.bottom, linked ? 0 : 14)
    }

    private func callActions(_ call: Fields, phase: String) -> some View {
        HStack(spacing: 14) {
            Button { action("open", call) } label: {
                HStack(spacing: 3) {
                    Text("rig.open")
                    Image(systemName: "arrow.up.right").font(.caption2)
                }.frame(minHeight: 44).contentShape(Rectangle())
            }
            if phase != "independent" {
                Button { action("promote", call) } label: {
                    Text("rig.promote").frame(minHeight: 44).contentShape(Rectangle())
                }
                if ["starting", "working", "approval", "question"].contains(phase) {
                    Button { action("interrupt", call) } label: {
                        Image(systemName: "stop.circle").font(.body).foregroundStyle(.secondary)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }.accessibilityLabel("rig.interrupt")
                }
            }
        }.font(.footnote.weight(.medium)).fixedSize(horizontal: true, vertical: false).disabled(writing)
    }

    private static let completed = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor.systemMint : UIColor(red: 0.10, green: 0.43, blue: 0.30, alpha: 1)
    })

    private func badge(_ phase: String) -> some View {
        let tint: Color
        let symbol: String
        switch phase {
        case "done": (tint, symbol) = (Self.completed, "checkmark")
        case "approval", "question": (tint, symbol) = (SidekickStyle.approval, "questionmark.circle")
        case "failed", "timeout": (tint, symbol) = (.red, "exclamationmark.circle")
        case "starting", "working": (tint, symbol) = (SidekickStyle.accent, "clock")
        case "independent": (tint, symbol) = (SidekickStyle.accent, "arrow.up.right")
        default: (tint, symbol) = (.secondary, "info.circle")
        }
        return HStack(spacing: 3) {
            Image(systemName: symbol)
            Text(status(phase))
        }
        .font(.caption.weight(.medium)).foregroundStyle(tint)
        .padding(.horizontal, 7).padding(.vertical, 3)
        .background(tint.opacity(0.09), in: Capsule())
    }
}
