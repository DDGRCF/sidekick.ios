import Foundation

public struct Layer: Sendable, Equatable {
    public let sprite: String
    public let x, y: Int

    init(_ sprite: String, _ x: Int, _ y: Int) {
        self.sprite = sprite
        self.x = x
        self.y = y
    }
}

/// 帧位移单位为头像边长的百分比，像素图层使用 32 × 32 逻辑画布。
public struct MotionFrame: Sendable, Equatable {
    public let pose: Int
    public let x, y, angle: Double
    public let left, right: Int
    public let badge: String?
    public let finished: Bool

    public var layers: [Layer] {
        let eyes = pose == 2 ? "focus" : pose == 0 ? "eyes" : badge == nil ? "blink" : "smile"
        var result = [Layer("body", 10, 23), Layer("shell", 6, 5), Layer(eyes, pose == 2 ? 13 : 12, 16)]
        if pose == 2 { result.append(Layer("laptop", 9, 23)) }
        result.append(Layer("paw", 5, 23 - left))
        result.append(Layer("paw", 22, 23 - right))
        return result
    }
}

/// 不依赖 UI 的动作采样器，由调用方提供相对时间。
public struct MotionBook: Decodable, Sendable {
    struct Clip: Decodable, Sendable {
        let loop: Bool?
        let badge: String?
        let frames: [[Int]]
    }

    public let palette: [String: String]
    public let sprites: [String: [String]]
    let aliases: [String: String]
    let clips: [String: Clip]
    public static let shared: MotionBook = {
        guard let url = Bundle.module.url(forResource: "bot_motion", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let book = try? JSONDecoder().decode(MotionBook.self, from: data) else {
            return MotionBook(palette: [:], sprites: [:], aliases: [:], clips: [:])
        }
        return book
    }()

    public var actions: [String] {
        ["idle", "wave", "thinking", "dispatch", "working", "summarizing", "approval", "question",
         "done", "failed", "stopped", "independent"].filter { clips[$0] != nil }
    }

    public func action(_ phase: String) -> String {
        let key = aliases[phase] ?? phase
        return clips[key] == nil ? "still" : key
    }

    public func sample(_ phase: String, elapsedMs: Int, reduced: Bool = false) -> MotionFrame {
        let ms = max(0, elapsedMs)
        guard let clip = clips[action(phase)],
              let end = clip.frames.last?.first else { return Self.still }
        let loop = clip.loop == true && end > 0
        let t = reduced ? (loop ? 0 : end) : (loop ? ms % end : min(ms, end))
        guard let i = clip.frames.lastIndex(where: { ($0.first ?? Int.max) <= t }) else { return Self.still }
        let a = clip.frames[i]
        let b = i + 1 < clip.frames.count ? clip.frames[i + 1] : a
        guard a.count == 7, b.count == 7 else { return Self.still }
        let u = Double(t - a[0]) / Double(max(1, b[0] - a[0]))
        let mix = u * u * (3 - 2 * u)
        func at(_ n: Int) -> Double { Double(a[n]) + Double(b[n] - a[n]) * mix }
        return MotionFrame(pose: a[1], x: at(2), y: at(3), angle: at(4),
                           left: Int(at(5).rounded()), right: Int(at(6).rounded()),
                           badge: phase == "wave" && t == end ? nil : clip.badge,
                           finished: reduced || (!loop && t == end))
    }

    static let still = MotionFrame(pose: 0, x: 0, y: 0, angle: 0, left: 0, right: 0, badge: nil, finished: true)
}
