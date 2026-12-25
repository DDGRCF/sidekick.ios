import SwiftUI
import Observation
import UIKit
import BotMotion

/// 单个会话的自定义像素头像配置，仅保存在本机。
struct AgentIdentity: Equatable, Sendable {
    var tool: String
    var portrait: Int
    var name: String
    var bio: String = ""

    init(tool: String, portrait: Int? = nil, name: String = "", bio: String = "") {
        self.tool = tool
        self.portrait = max(0, min(PixelStack.characters.count - 1, portrait ?? PixelStack.defaultSlot(for: tool)))
        self.name = name.isEmpty ? tool : name
        self.bio = bio
    }
}

/// 按 `(stationId, conversationId.ifEmpty { sessionId })` 严格按单个会话存储头像配置。
/// 未设置时 `getOrNull` 返回 `nil`，调用方保持原有 `AgentIcon` 与工具名称。
@MainActor @Observable
final class AgentIdentities {
    static let defaultsKey = "conversation-avatars"

    let stationId: String
    private var revision = 0
    private let defaults: UserDefaults

    init(stationId: String, defaults: UserDefaults = .standard) {
        self.stationId = stationId
        self.defaults = defaults
    }

    private func storageDict() -> [String: [String: Any]] {
        defaults.dictionary(forKey: Self.defaultsKey) as? [String: [String: Any]] ?? [:]
    }

    private func fullKey(_ sessionKey: String) -> String {
        "\(stationId)/\(sessionKey)"
    }

    func getOrNull(_ sessionKey: String, tool: String) -> AgentIdentity? {
        _ = revision
        let trimmed = sessionKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let record = storageDict()[fullKey(trimmed)],
              let slot = record["avatar"] as? Int,
              PixelStack.characters.indices.contains(slot) else { return nil }
        let name = (record["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? tool
        let bio = record["bio"] as? String ?? ""
        return AgentIdentity(tool: tool, portrait: slot, name: name, bio: bio)
    }

    func draftOrDefault(_ sessionKey: String, tool: String) -> AgentIdentity {
        getOrNull(sessionKey, tool: tool) ?? AgentIdentity(tool: tool, portrait: PixelStack.defaultSlot(for: tool), name: tool)
    }

    func save(_ sessionKey: String, _ item: AgentIdentity) {
        let trimmed = sessionKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var dict = storageDict()
        let cleanName = String(item.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24))
        dict[fullKey(trimmed)] = [
            "avatar": max(0, min(PixelStack.characters.count - 1, item.portrait)),
            "name": cleanName.isEmpty ? item.tool : cleanName,
            "bio": String(item.bio.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80)),
        ]
        defaults.set(dict, forKey: Self.defaultsKey)
        revision += 1
    }

    func clear(_ sessionKey: String) {
        let trimmed = sessionKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var dict = storageDict()
        dict.removeValue(forKey: fullKey(trimmed))
        defaults.set(dict, forKey: Self.defaultsKey)
        revision += 1
    }

    /// 供通知栏直接读取指定会话的已设置头像；未设置则返回 `nil`。
    nonisolated static func lookup(stationId: String, convId: String, sid: String, tool: String,
                                   defaults: UserDefaults = .standard) -> AgentIdentity? {
        let key = convId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? sid.trimmingCharacters(in: .whitespacesAndNewlines)
            : convId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty,
              let dict = defaults.dictionary(forKey: defaultsKey) as? [String: [String: Any]],
              let record = dict["\(stationId)/\(key)"],
              let slot = record["avatar"] as? Int,
              PixelStack.characters.indices.contains(slot) else { return nil }
        let name = (record["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? tool
        let bio = record["bio"] as? String ?? ""
        return AgentIdentity(tool: tool, portrait: slot, name: name, bio: bio)
    }
}

/// 将 `PixelStack` 的 96×96 ARGB 缓冲区转为锐利 `CGImage` / `UIImage`，并提供 192×192 圆形通知栏 PNG。
enum PixelImageRenderer {
    private static let colorSpace = CGColorSpaceCreateDeviceRGB()
    private static let bitmapInfo = CGBitmapInfo(
        rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
    )

    static func makeCGImage(from pixels: [UInt32], size: Int = PixelStack.resolution) -> CGImage? {
        let bytesPerRow = size * MemoryLayout<UInt32>.stride
        let data = pixels.withUnsafeBufferPointer { Data(buffer: $0) }
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(
            width: size, height: size,
            bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: bitmapInfo,
            provider: provider,
            decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )
    }

    static func color(from argb: UInt32) -> Color {
        Color(
            red: Double((argb >> 16) & 0xFF) / 255.0,
            green: Double((argb >> 8) & 0xFF) / 255.0,
            blue: Double(argb & 0xFF) / 255.0
        )
    }

    static func uiColor(from argb: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((argb >> 16) & 0xFF) / 255.0,
            green: CGFloat((argb >> 8) & 0xFF) / 255.0,
            blue: CGFloat(argb & 0xFF) / 255.0,
            alpha: 1.0
        )
    }

    /// 渲染 192×192（96×2 整数倍最近邻）圆形像素头像 PNG，供 `UNNotificationAttachment` 使用。
    static func notificationPNG(slot: Int, mood: String = "idle") -> Data? {
        let n = PixelStack.resolution
        var pixels = Array(repeating: UInt32(0), count: n * n)
        var mask = Array(repeating: false, count: n * n)
        let ch = PixelStack.character(slot: slot)
        let badge: String? = switch mood {
        case "done": "ok"
        case "approval": "approve"
        case "question": "ask"
        case "failed": "alert"
        case "working": "keys"
        default: nil
        }
        let pose = StackPose(yaw: 0, mood: mood, laptop: mood == "working", badge: badge)
        PixelStack.render(character: ch, pose: pose, out: &pixels, maskScratch: &mask)
        guard let cg = makeCGImage(from: pixels, size: n) else { return nil }
        let outSize = 192
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: outSize, height: outSize), format: format)
        let image = renderer.image { ctx in
            let rect = CGRect(x: 0, y: 0, width: outSize, height: outSize)
            ctx.cgContext.addEllipse(in: rect)
            ctx.cgContext.clip()
            uiColor(from: ch.bgArgb).setFill()
            ctx.cgContext.fill(rect)
            ctx.cgContext.interpolationQuality = .none
            ctx.cgContext.translateBy(x: 0, y: CGFloat(outSize))
            ctx.cgContext.scaleBy(x: 1, y: -1)
            ctx.cgContext.draw(cg, in: rect)
        }
        return image.pngData()
    }
}

@MainActor private enum PixelStillCache {
    static let cache = NSCache<NSNumber, UIImage>()

    static func image(slot: Int) -> UIImage? {
        let key = NSNumber(value: slot)
        if let hit = cache.object(forKey: key) { return hit }
        let n = PixelStack.resolution
        var pixels = Array(repeating: UInt32(0), count: n * n)
        var mask = Array(repeating: false, count: n * n)
        PixelStack.render(character: PixelStack.character(slot: slot), pose: StackPose(yaw: 0, mood: "idle"),
                          out: &pixels, maskScratch: &mask)
        guard let cg = PixelImageRenderer.makeCGImage(from: pixels, size: n) else { return nil }
        let img = UIImage(cgImage: cg)
        cache.setObject(img, forKey: key)
        return img
    }
}

/// 驱动单个会话头像实时互动：盯打字位置、大删惊讶、输入 @ 亮灯泡、点击 Q 弹粒子与三连戳晕眩、发送纸飞机、流式速率与入场转身。
@MainActor @Observable
final class AgentAvatarController {
    private static let burstPool = ["heart", "star", "note", "spark"]

    var wake = 0
    private var lookX: Float = 0
    private var lookY: Float = 0
    private var lastTypeMs: Double = 0
    private var lastDeleteMs: Double = 0
    private var lastIdeaMs: Double = 0
    private var lastStreamMs: Double = 0
    private var streamRate: Float = 0
    private var tapStartMs: Double = 0
    private var tapTimes: [Double] = []
    private var burstKind = "heart"
    private var dizzy = false
    private var sendStartMs: Double = 0
    private var enterStartMs: Double = ProcessInfo.processInfo.systemUptime * 1000
    private var prevLookX: Float = 0
    private var earLag: Float = 0

    private var nowMs: Double { ProcessInfo.processInfo.systemUptime * 1000 }

    func onType(delta: Int, text: String, cursor: Int) {
        let now = nowMs
        lastTypeMs = now
        let ratio: Float = text.isEmpty ? 0.5 : min(1, max(0, Float(cursor) / Float(max(1, text.count))))
        lookX = (ratio - 0.5) * 2.0
        lookY = -0.8
        if delta <= -3 { lastDeleteMs = now }
        if text.hasSuffix("@") || text.hasSuffix("/") { lastIdeaMs = now }
        wake &+= 1
    }

    func onSend() {
        sendStartMs = nowMs
        lookX = 0
        lookY = 0
        wake &+= 1
    }

    func onStreamChunk(chars: Int) {
        guard chars > 0 else { return }
        let now = nowMs
        let dt = max(30, now - lastStreamMs)
        lastStreamMs = now
        let instant = min(1, max(0, Float(chars) / Float(dt) * 18.0))
        streamRate = streamRate * 0.55 + instant * 0.45
        wake &+= 1
    }

    @discardableResult
    func tap() -> Bool {
        let now = nowMs
        tapTimes.removeAll { now - $0 > 1100 }
        tapTimes.append(now)
        dizzy = tapTimes.count >= 3
        if !dizzy {
            burstKind = Self.burstPool[Int.random(in: 0..<Self.burstPool.count)]
        }
        tapStartMs = now
        wake &+= 1
        return dizzy
    }

    func hasActiveFx() -> Bool {
        let now = nowMs
        let tapDur: Double = dizzy ? 1200 : 780
        return (tapStartMs > 0 && now - tapStartMs < tapDur) ||
            (sendStartMs > 0 && now - sendStartMs < 860) ||
            (now - enterStartMs < 640) ||
            (now - lastTypeMs < 700)
    }

    func sample() -> StackInteraction {
        let now = nowMs
        let typeAge = now - lastTypeMs
        let typingEnergy: Float = lastTypeMs == 0 ? 0 : max(0, 1 - Float(typeAge) / 900)
        if typeAge > 700 {
            lookX *= 0.88
            lookY *= 0.88
        }
        let targetLag = max(-1, min(1, (lookX - prevLookX) * 2.8))
        earLag = earLag * 0.72 + targetLag * 0.28
        prevLookX = lookX

        let tapDur: Double = dizzy ? 1200 : 780
        let tapAge = now - tapStartMs
        let tapProgress: Float = (tapStartMs > 0 && tapAge < tapDur) ? max(0.01, min(1, Float(tapAge / tapDur))) : 0
        if tapStartMs > 0 && tapAge >= tapDur {
            tapStartMs = 0
            dizzy = false
        }

        let sendAge = now - sendStartMs
        let sendProgress: Float = (sendStartMs > 0 && sendAge < 860) ? max(0.01, min(1, Float(sendAge / 860))) : 0
        if sendStartMs > 0 && sendAge >= 860 { sendStartMs = 0 }

        let streamAge = now - lastStreamMs
        if streamAge > 400 { streamRate *= 0.85 }

        let enterAge = now - enterStartMs
        let enterProgress: Float = enterAge < 640 ? max(0, min(1, Float(enterAge / 640))) : 1

        let hour = Calendar.current.component(.hour, from: Date())
        let sleepy = (0...4).contains(hour)

        return StackInteraction(
            lookX: lookX,
            lookY: lookY,
            typingEnergy: typingEnergy,
            surprised: lastDeleteMs > 0 && now - lastDeleteMs < 520,
            triggerIdea: lastIdeaMs > 0 && now - lastIdeaMs < 1100,
            tapProgress: tapProgress,
            burstKind: burstKind,
            dizzy: dizzy && tapProgress > 0,
            sendProgress: sendProgress,
            streamRate: streamRate,
            earLag: earLag,
            enterProgress: enterProgress,
            sleepy: sleepy
        )
    }
}

/// 实时 96×96 高清像素头像组件，支持减少动态效果与后台暂停。
struct AgentAvatar: View {
    let identity: AgentIdentity
    let size: CGFloat
    var phase: String = "still"
    var yawOverride: Float? = nil
    var controller: AgentAvatarController? = nil

    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scene
    @State private var elapsedMs = 0
    @State private var frameImage: UIImage?

    var body: some View {
        let character = PixelStack.character(slot: identity.portrait)
        let action = PixelStack.resolveAction(phase)
        let staticMode = (reduced || scene != .active || action == "still") && yawOverride == nil && controller == nil
        let shown = staticMode ? (PixelStillCache.image(slot: identity.portrait) ?? frameImage) : frameImage
        Group {
            if let shown {
                Image(uiImage: shown)
                    .renderingMode(.original)
                    .resizable()
                    .interpolation(.none)
            } else {
                Color.clear
            }
        }
        .frame(width: size, height: size)
        .background(PixelImageRenderer.color(from: character.bgArgb))
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Color(red: 0.13, green: 0.14, blue: 0.31).opacity(0.14), lineWidth: 0.75))
        .accessibilityHidden(true)
        .task(id: "\(identity.portrait)-\(action)-\(yawOverride ?? 999)-\(staticMode)-\(controller?.wake ?? 0)") {
            guard !staticMode else { return }
            let n = PixelStack.resolution
            var pixels = Array(repeating: UInt32(0), count: n * n)
            var mask = Array(repeating: false, count: n * n)
            let offset = PixelStack.phaseOffsetMs(seed: identity.tool)
            let start = ProcessInfo.processInfo.systemUptime
            while !Task.isCancelled {
                elapsedMs = Int((ProcessInfo.processInfo.systemUptime - start) * 1000)
                let inter = controller?.sample() ?? StackInteraction()
                var pose = PixelStack.pose(action, elapsedMs: elapsedMs, reduced: reduced, phaseOffsetMs: offset, interaction: inter)
                if let yawOverride { pose.yaw = yawOverride }
                PixelStack.render(character: character, pose: pose, out: &pixels, maskScratch: &mask)
                if let cg = PixelImageRenderer.makeCGImage(from: pixels, size: n) {
                    frameImage = UIImage(cgImage: cg)
                }
                if yawOverride != nil && controller?.hasActiveFx() != true { break }
                let interval: Int = controller?.hasActiveFx() == true ? 36 : (action == "working" || action == "dance" ? 42 : 66)
                do { try await Task.sleep(for: .milliseconds(interval)) }
                catch { break }
            }
        }
    }
}

/// 仅在该会话已设置自定义像素头像时显示 `AgentAvatar`，否则保留原有 `AgentIcon`。
struct AgentIconOrAvatar: View {
    let tool: String
    let identity: AgentIdentity?
    var iconSize: CGFloat = 22
    var avatarSize: CGFloat = 26
    var phase: String = "idle"

    var body: some View {
        if let identity {
            AgentAvatar(identity: identity, size: avatarSize, phase: phase)
        } else {
            AgentIcon(tool: tool, size: iconSize)
        }
    }
}

func avatarCharacterLabel(_ id: String) -> String {
    NSLocalizedString("avatar.\(id)", comment: "")
}

/// 单会话像素头像编辑面板：360° 拖动旋转、点击爆粒子/三连戳晕眩、24 个动作预览、9 大物种选择与恢复默认。
struct AgentAvatarEditor: View {
    let store: AgentIdentities
    let sessionKey: String
    let tool: String
    @State private var draft: AgentIdentity
    @State private var hasCustom: Bool
    @State private var preview = "wave"
    @State private var dragYaw: Float = 0
    @State private var dragging = false
    @State private var startYaw: Float = 0
    @State private var controller = AgentAvatarController()
    @Environment(\.dismiss) private var dismiss

    init(store: AgentIdentities, sessionKey: String, tool: String) {
        self.store = store
        self.sessionKey = sessionKey
        self.tool = tool
        let existing = store.getOrNull(sessionKey, tool: tool)
        _draft = State(initialValue: existing ?? AgentIdentity(tool: tool, portrait: PixelStack.defaultSlot(for: tool), name: tool))
        _hasCustom = State(initialValue: existing != nil)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    AgentAvatar(
                        identity: draft,
                        size: 112,
                        phase: preview,
                        yawOverride: dragging ? dragYaw : (dragYaw == 0 ? nil : dragYaw),
                        controller: controller
                    )
                    .contentShape(Circle())
                    .onTapGesture {
                        let dizzy = controller.tap()
                        if dizzy { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
                        else { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
                    }
                    .gesture(
                        DragGesture(minimumDistance: 6)
                            .onChanged { value in
                                if !dragging { dragging = true; startYaw = dragYaw }
                                dragYaw = startYaw + Float(value.translation.width) * 0.028
                            }
                            .onEnded { _ in dragging = false }
                    )
                    Text("avatar.drag_hint").font(.caption).foregroundStyle(.secondary)
                    Menu {
                        ForEach(PixelStack.actions, id: \.self) { action in
                            Button {
                                preview = action
                                dragYaw = 0
                            } label: {
                                Text(LocalizedStringKey("avatar.\(action)"))
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text("avatar.motion")
                            Text(LocalizedStringKey("avatar.\(preview)"))
                            Image(systemName: "chevron.down")
                        }.font(.subheadline).frame(minHeight: 40)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(PixelStack.characters.indices), id: \.self) { idx in
                                let ch = PixelStack.character(slot: idx)
                                Button {
                                    draft.portrait = idx
                                    dragYaw = 0
                                    controller.tap()
                                } label: {
                                    VStack(spacing: 4) {
                                        AgentAvatar(identity: AgentIdentity(tool: tool, portrait: idx, name: draft.name),
                                                    size: 52, phase: draft.portrait == idx ? "wave" : "still")
                                            .overlay(alignment: .bottomTrailing) {
                                                if draft.portrait == idx {
                                                    Image(systemName: "checkmark.circle.fill")
                                                        .foregroundStyle(.white, SidekickStyle.action)
                                                }
                                            }
                                        Text(verbatim: avatarCharacterLabel(ch.id))
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(.primary)
                                    }
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(draft.portrait == idx ? .isSelected : [])
                            }
                        }.padding(.vertical, 6)
                    }
                    TextField("avatar.nickname", text: $draft.name)
                        .onChange(of: draft.name) { _, value in draft.name = String(value.prefix(24)) }
                    TextField("avatar.bio", text: $draft.bio)
                        .onChange(of: draft.bio) { _, value in draft.bio = String(value.prefix(80)) }
                    Text("avatar.local").font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                    Button("avatar.apply") {
                        store.save(sessionKey, draft)
                        dismiss()
                    }
                    .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    if hasCustom {
                        Button("avatar.reset", role: .destructive) {
                            store.clear(sessionKey)
                            dismiss()
                        }
                    }
                }
                .textFieldStyle(.roundedBorder)
                .padding(20)
            }
            .navigationTitle("avatar.sheet_title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("avatar.cancel") { dismiss() } }
            }
        }
        .presentationDetents([.height(600), .large])
        .presentationDragIndicator(.visible)
    }
}
