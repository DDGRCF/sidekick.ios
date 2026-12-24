import SwiftUI
import BotMotion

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

@MainActor private enum PixelSprites {
    static let images: [String: UIImage] = {
        let book = MotionBook.shared
        let palette = book.palette.compactMapValues { text -> UIColor? in
            guard let rgb = Int(text, radix: 16) else { return nil }
            return UIColor(red: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return book.sprites.mapValues { lines in
            let size = CGSize(width: CGFloat(lines.first?.count ?? 0), height: CGFloat(lines.count))
            return UIGraphicsImageRenderer(size: size, format: format).image { context in
                for (y, line) in lines.enumerated() {
                    for (x, pixel) in line.enumerated() {
                        guard let color = palette[String(pixel)] else { continue }
                        color.setFill()
                        context.fill(CGRect(x: CGFloat(x), y: CGFloat(y), width: 1, height: 1))
                    }
                }
            }
        }
    }()
}

private struct PixelBot: View {
    let frame: MotionFrame
    let size: CGFloat

    var body: some View {
        let unit = size / 32
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(Array(frame.layers.enumerated()), id: \.offset) { _, layer in
                if let image = PixelSprites.images[layer.sprite] {
                    Image(uiImage: image).renderingMode(.original).resizable().interpolation(.none)
                        .frame(width: image.size.width * unit, height: image.size.height * unit)
                        .offset(x: CGFloat(layer.x) * unit, y: CGFloat(layer.y) * unit)
                }
            }
        }.frame(width: size, height: size)
    }
}

struct RigPortrait: View {
    let person: RigIdentity
    let size: CGFloat
    var phase = "still"
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scene
    @State private var elapsed = 0

    var body: some View {
        let bunny = person.portrait == RigIdentity.riveBunny
        let freeze = reduced || scene != .active || bunny
        let sample = MotionBook.shared.sample(phase, elapsedMs: elapsed, reduced: freeze)
        Group {
            if bunny {
                let action = phase == "blink" ? phase : MotionBook.shared.action(phase)
                RiveBunny(action: reduced || scene != .active ? "still" : action)
            } else if person.portrait == 9 {
                PixelBot(frame: sample, size: size)
            } else if let picture = RigTiles.image(slot: person.portrait, pose: sample.pose) {
                Image(uiImage: picture).renderingMode(.original).resizable().scaleEffect(1.11)
            } else {
                Image(systemName: "person.crop.circle.fill").resizable().foregroundStyle(SidekickStyle.accent)
            }
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(sample.angle))
        .offset(x: size * CGFloat(sample.x) / 100, y: size * CGFloat(sample.y) / 100)
        .background(Color(red: 0.8, green: 0.925, blue: 0.906))
        .clipShape(Circle())
        .overlay(alignment: .bottomTrailing) {
            if let badge = sample.badge, let picture = PixelSprites.images[badge] {
                Image(uiImage: picture).renderingMode(.original).resizable().interpolation(.none).padding(1)
                    .frame(width: size * 0.37, height: size * 0.37)
                    .background(SidekickStyle.surface, in: Circle())
                    .offset(y: size * 0.37 * CGFloat(sample.y) / 40)
            }
        }
        .accessibilityHidden(true)
        .task(id: "\(phase)-\(freeze)") {
            elapsed = 0
            guard !freeze else { return }
            let start = ProcessInfo.processInfo.systemUptime
            while !MotionBook.shared.sample(phase, elapsedMs: elapsed).finished {
                do { try await Task.sleep(for: .milliseconds(phase == "idle" ? 110 : 60)) }
                catch { return }
                elapsed = Int((ProcessInfo.processInfo.systemUptime - start) * 1000)
            }
        }
    }
}

struct RigWelcome: View {
    let people: RigPeople
    let tools: [String]
    let edit: (RigIdentity) -> Void
    @State private var greeting = true
    var body: some View {
        let host = people["Rig"]
        VStack(spacing: 8) {
            Button { edit(host) } label: {
                RigPortrait(person: host, size: 86,
                            phase: greeting && host.portrait == RigIdentity.riveBunny ? "wave" : "idle")
                    .task(id: host.portrait) {
                        greeting = host.portrait == RigIdentity.riveBunny
                        guard greeting else { return }
                        do { try await Task.sleep(for: .milliseconds(1250)) }
                        catch { return }
                        greeting = false
                    }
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
    private var actions: [String] {
        (profile.portrait == RigIdentity.riveBunny ? ["blink"] : []) + MotionBook.shared.actions
    }

    private func avatarLabel(_ index: Int) -> String {
        switch index {
        case RigIdentity.riveBunny: NSLocalizedString("rig.rive", comment: "")
        case 9: NSLocalizedString("rig.pixel", comment: "")
        default: String(format: NSLocalizedString("rig.avatar", comment: ""), index + 1)
        }
    }

    @State private var preview = "idle"
    @State private var play = 0
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    RigPortrait(person: profile, size: 82, phase: preview).id(play)
                    Menu {
                        ForEach(actions, id: \.self) { action in
                            Button { preview = action; play += 1 } label: {
                                Text(LocalizedStringKey("rig." + action))
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text("rig.motion")
                            Text(LocalizedStringKey("rig." + preview))
                            Image(systemName: "chevron.down")
                        }.font(.subheadline).frame(minHeight: 44)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach([RigIdentity.riveBunny, 0, 9, 1, 2, 3, 4, 5, 6, 7, 8], id: \.self) { i in
                                Button {
                                    if i != RigIdentity.riveBunny && preview == "blink" { preview = "idle" }
                                    profile.portrait = i
                                    play += 1
                                } label: {
                                    RigPortrait(person: choice(i), size: 50)
                                        .overlay(alignment: .bottomTrailing) {
                                            if profile.portrait == i {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .foregroundStyle(.white, SidekickStyle.action)
                                            }
                                        }
                                }
                                .accessibilityLabel(Text(verbatim: avatarLabel(i)))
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
                    Button("rig.reset") { profile = RigIdentity(profile.tool); preview = "idle" }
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
