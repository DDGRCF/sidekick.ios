import SwiftUI

/// 三种表情共用同一套九宫格。按需缓存各格，不在动画循环中重复解码。
@MainActor private enum RigTiles {
    static let cache = NSCache<NSNumber, UIImage>()

    static func image(slot: Int, pose: Int) -> UIImage? {
        let key = NSNumber(value: pose * 9 + slot)
        if let hit = cache.object(forKey: key) { return hit }
        let name = ["rig_idle", "rig_smile", "rig_work"][pose]
        guard let url = Bundle.main.url(forResource: name, withExtension: "jpg"),
              let sheet = UIImage(contentsOfFile: url.path)?.cgImage else { return nil }
        let w = CGFloat(sheet.width / 3)
        let h = CGFloat(sheet.height / 3)
        let box = CGRect(x: CGFloat(slot % 3) * w, y: CGFloat(slot / 3) * h, width: w, height: h)
        guard let tile = sheet.cropping(to: box.insetBy(dx: 4, dy: 4)) else { return nil }
        let image = UIImage(cgImage: tile)
        let thumb = image.preparingThumbnail(of: CGSize(width: 256, height: 256)) ?? image
        cache.setObject(thumb, forKey: key)
        return thumb
    }
}

struct RigPortrait: View {
    let person: RigIdentity
    let size: CGFloat
    var phase = "still"
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scene
    @State private var nod = false

    var body: some View {
        let looping = !reduced && scene == .active &&
            ["idle", "thinking", "working", "starting", "summarizing"].contains(phase)
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !looping)) { time in
            let seconds = looping ? time.date.timeIntervalSinceReferenceDate : 0
            let beat = Int(seconds / 0.11) % 40
            let pose = RigIdentity.pose(phase, beat: beat)
            let t = seconds * 2 * Double.pi / (phase == "idle" ? 3.9 : 1.9)
            let angle = sin(t) * (phase == "thinking" ? 7.0 : phase == "idle" ? 1.6 : 3.5)
            let dy = sin(t * (phase == "idle" ? 1.0 : 2.0)) * 0.024 + (nod ? 0.05 : 0)
            Group {
                if let picture = RigTiles.image(slot: person.portrait, pose: pose) {
                    Image(uiImage: picture).resizable().renderingMode(.original)
                } else {
                    Image(systemName: "person.crop.circle.fill").resizable().foregroundStyle(SidekickStyle.accent)
                }
            }
            .frame(width: size, height: size)
            .scaleEffect(1.11)
            .rotationEffect(.degrees(angle))
            .offset(y: size * CGFloat(dy))
            .clipShape(Circle())
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
        .task(id: phase) {
            nod = false
            guard !reduced, ["finished", "done"].contains(phase) else { return }
            withAnimation(.easeInOut(duration: 0.17)) { nod = true }
            try? await Task.sleep(for: .milliseconds(170))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(duration: 0.36, bounce: 0.25)) { nod = false }
        }
    }
}

struct RigWelcome: View {
    let people: RigPeople
    let tools: [String]
    let edit: (RigIdentity) -> Void
    var body: some View {
        let host = people["Rig"]
        VStack(spacing: 8) {
            Button { edit(host) } label: {
                RigPortrait(person: host, size: 86, phase: "idle")
                    .padding(9).background(SidekickStyle.accent.opacity(0.07), in: Circle())
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "pencil").font(.footnote.bold()).foregroundStyle(.white)
                            .frame(width: 26, height: 26).background(SidekickStyle.action, in: Circle())
                    }
            }.accessibilityLabel("rig.edit")
            Text(verbatim: host.name).font(.title2.bold())
            Text(verbatim: host.bio.isEmpty ? NSLocalizedString("rig.intro", comment: "") : host.bio)
                .multilineTextAlignment(.center).font(.subheadline).foregroundStyle(.secondary).padding(.horizontal, 20)
            if !tools.isEmpty {
                Text("rig.team").font(.caption.weight(.medium)).foregroundStyle(.secondary).padding(.top, 18)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(tools, id: \.self) { tool in
                            let member = people[tool]
                            Button { edit(member) } label: {
                                VStack(spacing: 5) {
                                    RigPortrait(person: member, size: 42)
                                    Text(verbatim: member.name).font(.caption.weight(.medium)).lineLimit(1)
                                }.frame(width: 72)
                            }
                        }
                    }.buttonStyle(.plain)
                }.defaultScrollAnchor(.center, for: .alignment)
            }
        }.frame(maxWidth: .infinity).padding(.top, 16)
    }
}

struct RigIdentityEditor: View {
    let people: RigPeople
    @State var profile: RigIdentity
    @State private var preview = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    RigPortrait(person: profile, size: 82, phase: preview ? "working" : "idle")
                    Button { preview.toggle() } label: {
                        Text(LocalizedStringKey(preview ? "rig.rest" : "rig.preview")).font(.subheadline)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(0..<9, id: \.self) { i in
                                Button { profile.portrait = i } label: {
                                    RigPortrait(person: choice(i), size: 50)
                                        .overlay(alignment: .bottomTrailing) {
                                            if profile.portrait == i {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .foregroundStyle(.white, SidekickStyle.action)
                                            }
                                        }
                                }
                                .accessibilityLabel(Text(verbatim: String(format: NSLocalizedString("rig.avatar", comment: ""), i + 1)))
                                .accessibilityAddTraits(profile.portrait == i ? .isSelected : [])
                            }
                        }.padding(.vertical, 6)
                    }
                    TextField("rig.nickname", text: $profile.name)
                        .onChange(of: profile.name) { _, value in profile.name = String(value.prefix(24)) }
                    TextField("rig.bio", text: $profile.bio)
                        .onChange(of: profile.bio) { _, value in profile.bio = String(value.prefix(80)) }
                    Text("rig.local").font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                    Button("rig.apply") { people.save(profile); dismiss() }
                        .disabled(profile.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .buttonStyle(.borderedProminent).controlSize(.large)
                    Button("rig.reset") { profile = RigIdentity(profile.tool); preview = false }
                }.textFieldStyle(.roundedBorder).padding(20)
            }
            .navigationTitle(Text("rig.edit") + Text(verbatim: " · " + profile.tool))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("rig.cancel") { dismiss() } }
            }
        }.presentationDetents([.height(560), .large]).presentationDragIndicator(.visible)
    }

    private func choice(_ i: Int) -> RigIdentity {
        var copy = profile
        copy.portrait = i
        return copy
    }
}
