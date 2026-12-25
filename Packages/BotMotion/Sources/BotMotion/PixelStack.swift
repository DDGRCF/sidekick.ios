import Foundation

/// 角色配色与物种定义，自包含于 BotMotion 高清像素头像模块。每种物种拥有完全独立的 3D 体素剪影。
public struct PixelCharacter: Sendable, Equatable, Identifiable {
    public let id: String
    public let tool: String
    public let accessory: String
    public let bgArgb: UInt32
    /// index 1...10 对应材质 ID
    public let paletteArgb: [UInt32]
    public let eyeArgb: UInt32
    public let pawArgb: UInt32
    public let bodyHiArgb: UInt32
    public let screenFace: Bool

    public init(
        id: String,
        tool: String,
        accessory: String,
        bgArgb: UInt32,
        paletteArgb: [UInt32],
        eyeArgb: UInt32,
        pawArgb: UInt32,
        bodyHiArgb: UInt32,
        screenFace: Bool = false
    ) {
        self.id = id
        self.tool = tool
        self.accessory = accessory
        self.bgArgb = bgArgb
        self.paletteArgb = paletteArgb
        self.eyeArgb = eyeArgb
        self.pawArgb = pawArgb
        self.bodyHiArgb = bodyHiArgb
        self.screenFace = screenFace
    }
}

/// 实时交互输入快照：支持盯光标、按键活力、惊讶、发送、流式速率、配饰滞后与点击特效。
public struct StackInteraction: Sendable, Equatable {
    public var lookX: Float
    public var lookY: Float
    public var typingEnergy: Float
    public var surprised: Bool
    public var triggerIdea: Bool
    public var tapProgress: Float
    public var burstKind: String
    public var dizzy: Bool
    public var sendProgress: Float
    public var streamRate: Float
    public var earLag: Float
    public var enterProgress: Float
    public var sleepy: Bool

    public init(
        lookX: Float = 0,
        lookY: Float = 0,
        typingEnergy: Float = 0,
        surprised: Bool = false,
        triggerIdea: Bool = false,
        tapProgress: Float = 0,
        burstKind: String = "heart",
        dizzy: Bool = false,
        sendProgress: Float = 0,
        streamRate: Float = 0,
        earLag: Float = 0,
        enterProgress: Float = 1,
        sleepy: Bool = false
    ) {
        self.lookX = lookX
        self.lookY = lookY
        self.typingEnergy = typingEnergy
        self.surprised = surprised
        self.triggerIdea = triggerIdea
        self.tapProgress = tapProgress
        self.burstKind = burstKind
        self.dizzy = dizzy
        self.sendProgress = sendProgress
        self.streamRate = streamRate
        self.earLag = earLag
        self.enterProgress = enterProgress
        self.sleepy = sleepy
    }
}

/// 单帧实时驱动参数，时间由调用方提供。
public struct StackPose: Sendable, Equatable {
    public var yaw: Float
    public var pitch: Float
    public var bobY: Float
    public var shakeX: Float
    public var squash: Float
    public var blink: Bool
    public var mood: String
    public var pawL: Float
    public var pawR: Float
    public var laptop: Bool
    public var badge: String?
    public var gazeX: Float
    public var gazeZ: Float
    public var blushBoost: Bool
    public var surprisedMouth: Bool
    public var angryEyes: Bool
    public var cryEyes: Bool
    public var loveEyes: Bool
    public var pawIn: Float
    public var dizzy: Bool
    public var burstProgress: Float
    public var burstKind: String
    public var fxMark: String?
    public var codeSpeed: Float
    public var earLag: Float
    public var elapsedSec: Float
    public var ao: Bool
    public var outline: Bool

    public init(
        yaw: Float = 0,
        pitch: Float = 0.39,
        bobY: Float = 0,
        shakeX: Float = 0,
        squash: Float = 1,
        blink: Bool = false,
        mood: String = "idle",
        pawL: Float = 0,
        pawR: Float = 0,
        laptop: Bool = false,
        badge: String? = nil,
        gazeX: Float = 0,
        gazeZ: Float = 0,
        blushBoost: Bool = false,
        surprisedMouth: Bool = false,
        angryEyes: Bool = false,
        cryEyes: Bool = false,
        loveEyes: Bool = false,
        pawIn: Float = 0,
        dizzy: Bool = false,
        burstProgress: Float = 0,
        burstKind: String = "heart",
        fxMark: String? = nil,
        codeSpeed: Float = 1,
        earLag: Float = 0,
        elapsedSec: Float = 0,
        ao: Bool = true,
        outline: Bool = true
    ) {
        self.yaw = yaw
        self.pitch = pitch
        self.bobY = bobY
        self.shakeX = shakeX
        self.squash = squash
        self.blink = blink
        self.mood = mood
        self.pawL = pawL
        self.pawR = pawR
        self.laptop = laptop
        self.badge = badge
        self.gazeX = gazeX
        self.gazeZ = gazeZ
        self.blushBoost = blushBoost
        self.surprisedMouth = surprisedMouth
        self.angryEyes = angryEyes
        self.cryEyes = cryEyes
        self.loveEyes = loveEyes
        self.pawIn = pawIn
        self.dizzy = dizzy
        self.burstProgress = burstProgress
        self.burstKind = burstKind
        self.fxMark = fxMark
        self.codeSpeed = codeSpeed
        self.earLag = earLag
        self.elapsedSec = elapsedSec
        self.ao = ao
        self.outline = outline
    }
}

/// 纯 Foundation 96×96 高清混合堆叠像素（t3ssel8r 风格 G-buffer）软栅格引擎。
/// 特性：深度+法线双缓冲、冷暖色相偏移 3 阶 Cel 光照、受光彩色外描边、
/// 重叠深度内描边、机器人直角棱边与顶部棱线高光。
/// 内置 9 只剪影完全独立的 30×28×36 体素角色：恐龙、神龙、老虎、狮子、机器人、小猫、小狗、机器兔、小狐。
public enum PixelStack {
    public static let resolution = 96

    private static let gx = 30
    private static let gy = 28
    private static let gz = 36
    private static let cx: Float = Float(gx - 1) / 2.0
    private static let cy: Float = Float(gy - 1) / 2.0

    private static let empty: UInt8 = 0
    private static let body: UInt8 = 1
    private static let bodyHi: UInt8 = 2
    private static let headMain: UInt8 = 3
    private static let headBack: UInt8 = 4
    private static let headTrim: UInt8 = 5
    private static let visor: UInt8 = 6
    private static let accent: UInt8 = 7
    private static let stripe: UInt8 = 8
    private static let belly: UInt8 = 9
    private static let nose: UInt8 = 10

    private static let outlineArgb: UInt32 = 0xFF21234E
    private static let whiteArgb: UInt32 = 0xFFFEFEFA
    private static let blushArgb: UInt32 = 0xFFFF83A1
    private static let heartArgb: UInt32 = 0xFFFF6B9D
    private static let yellowArgb: UInt32 = 0xFFFFE56B
    private static let mintArgb: UInt32 = 0xFF69F6DA
    private static let skyArgb: UInt32 = 0xFF7CEBFF
    private static let screenBgArgb: UInt32 = 0xFF2A2E5E
    private static let codeDimArgb: UInt32 = 0xFFA9A0FF
    private static let warmHiArgb: UInt32 = 0xFFFFF2CC
    private static let coolShArgb: UInt32 = 0xFF2D275C

    private static let lightX: Float = -0.40
    private static let lightY: Float = 0.60
    private static let lightZ: Float = 0.69

    private final class GBuffer {
        var depth: [Float]
        var nx: [Float]
        var ny: [Float]
        var nz: [Float]
        var lit: [UInt8]
        var raw: [UInt32]

        init(size: Int) {
            depth = Array(repeating: -999, count: size)
            nx = Array(repeating: 0, count: size)
            ny = Array(repeating: 0, count: size)
            nz = Array(repeating: 0, count: size)
            lit = Array(repeating: 0, count: size)
            raw = Array(repeating: 0, count: size)
        }
    }

    private final class BufferPool: @unchecked Sendable {
        private let lock = NSLock()
        private var items: [GBuffer] = []

        func borrow() -> GBuffer {
            lock.lock()
            let buf = items.popLast()
            lock.unlock()
            return buf ?? GBuffer(size: resolution * resolution)
        }

        func recycle(_ buf: GBuffer) {
            lock.lock()
            if items.count < 4 { items.append(buf) }
            lock.unlock()
        }
    }

    private final class ModelCache: @unchecked Sendable {
        private let lock = NSLock()
        private var cache: [String: [UInt8]] = [:]

        func model(for species: String) -> [UInt8] {
            lock.lock()
            if let hit = cache[species] {
                lock.unlock()
                return hit
            }
            lock.unlock()
            let built = PixelStack.buildModel(species)
            lock.lock()
            cache[species] = built
            lock.unlock()
            return built
        }
    }

    private struct SpriteBitmap: Sendable {
        let width: Int
        let height: Int
        let argb: [UInt32]
    }

    private static let bufferPool = BufferPool()
    private static let modelCache = ModelCache()

    private static let badgeSprites: [String: SpriteBitmap] = {
        let book = MotionBook.shared
        let pal: [Character: UInt32] = book.palette.reduce(into: [:]) { acc, pair in
            guard let ch = pair.key.first, let rgb = UInt32(pair.value, radix: 16) else { return }
            acc[ch] = rgb | 0xFF000000
        }
        return book.sprites.reduce(into: [:]) { out, entry in
            let rows = entry.value
            let h = rows.count
            let w = rows.first?.count ?? 0
            var pixels = Array(repeating: UInt32(0), count: w * h)
            for (y, row) in rows.enumerated() {
                for (x, ch) in row.enumerated() {
                    if let col = pal[ch] { pixels[y * w + x] = col }
                }
            }
            out[entry.key] = SpriteBitmap(width: w, height: h, argb: pixels)
        }
    }()

    private static let fxSprites: [String: [String]] = [
        "heart": [
            ".kk.kk.",
            "khhkhwk",
            "khhhhhk",
            ".khhhk.",
            "..khk..",
            "...k...",
        ],
        "star": [
            "...k...",
            "..kyk..",
            ".kkykk.",
            "kyywykk",
            ".kkykk.",
            "..kyk..",
            "...k...",
        ],
        "note": [
            "...kkk.",
            "...kskk",
            "...ks.k",
            "..ksk..",
            ".kksk..",
            "ksssk..",
            ".kkk...",
        ],
        "spark": [
            "..g..",
            ".gwg.",
            "gwwwg",
            ".gwg.",
            "..g..",
        ],
        "mini_star": [
            ".y.",
            "ywy",
            ".y.",
        ],
        "anger": [
            ".r...r.",
            ".r.k.r.",
            "rr.r.rr",
            "...k...",
            "rr.r.rr",
            ".r.k.r.",
            ".r...r.",
        ],
        "snack": [
            "..kkk..",
            ".kccck.",
            "kcrcwck",
            "kccccck",
            ".kcrck.",
            "..kkk..",
        ],
        "sweat": [
            "..k..",
            ".ksk.",
            "kswwk",
            "ksssk",
            ".kkk.",
        ],
        "zzz": [
            "kkkkk..",
            "...k...",
            "..k..kk",
            ".k..k..",
            "kkkkkkk",
        ],
        "exclaim": [
            ".kkk.",
            ".krk.",
            ".krk.",
            ".krk.",
            ".kkk.",
            ".....",
            ".krk.",
            ".kkk.",
        ],
        "qmark": [
            ".kkk.",
            "ksssk",
            "..ksk",
            ".ksk.",
            ".kkk.",
            ".....",
            ".ksk.",
            ".kkk.",
        ],
        "crown": [
            "k..k..k",
            "kykykyk",
            "kyyryyk",
            "kyyyyyk",
            ".kkkkk.",
        ],
        "cup": [
            ".w..w..",
            "..w..w.",
            "kkkkkk.",
            "kwwwwkk",
            "kcccckk",
            "kwwwwk.",
            ".kkkk..",
        ],
        "book": [
            ".kkkkkkk.",
            "kwwwkwwwk",
            "kwswkwswk",
            "kwwwkwwwk",
            "ksssksssk",
            ".kkk.kkk.",
        ],
        "magnifier": [
            ".kkk...",
            "ksssk..",
            "kswsk..",
            "ksssk..",
            ".kkkk..",
            "...kck.",
            "....kk.",
        ],
        "confetti": [
            "y..h..g",
            ".s...y.",
            "h..y..s",
            "..g.h..",
            "s..h..y",
        ],
        "tear": [
            "..k..",
            ".ksk.",
            "ksswk",
            ".ksk.",
            "..k..",
        ],
    ]

    private static let fxColors: [Character: UInt32] = [
        "k": outlineArgb,
        "h": heartArgb,
        "w": whiteArgb,
        "y": yellowArgb,
        "s": skyArgb,
        "g": mintArgb,
        "r": 0xFFFF5E6C,
        "c": 0xFFF2B66D,
    ]

    /// 全部 40 个动作名，涵盖状态反馈、舞蹈、情绪与可爱日常。
    public static let actions: [String] = [
        "idle", "wave", "thinking", "dispatch", "working", "summarizing",
        "approval", "question", "done", "failed", "stopped", "independent",
        "dance", "spin", "jump", "peek", "shy", "laugh",
        "angry", "eat", "sleep_yawn", "bow", "nod", "stretch",
        "cry", "love", "surprised", "proud", "confused", "scared",
        "clap", "salute", "peek_right", "sing", "flip", "party",
        "coffee", "read", "search", "celebrate",
    ]

    private static let actionSet: Set<String> = Set(actions)

    public static func resolveAction(_ phase: String) -> String {
        let norm = MotionBook.shared.action(phase)
        if norm != "still" { return norm }
        return actionSet.contains(phase) ? phase : "still"
    }

    private static func rgb(_ hex: String) -> UInt32 {
        (UInt32(hex, radix: 16) ?? 0) | 0xFF000000
    }

    private static func spec(
        _ id: String, _ tool: String, bg: String, body: String, bodyHi: String, belly: String,
        headMain: String, headBack: String, headTrim: String, visor: String,
        accent: String, stripe: String, nose: String, eye: String, paw: String, screenFace: Bool
    ) -> PixelCharacter {
        let pal: [UInt32] = [
            0, rgb(body), rgb(bodyHi), rgb(headMain), rgb(headBack),
            rgb(headTrim), rgb(visor), rgb(accent), rgb(stripe), rgb(belly), rgb(nose),
        ]
        return PixelCharacter(
            id: id, tool: tool, accessory: id, bgArgb: rgb(bg),
            paletteArgb: pal, eyeArgb: rgb(eye), pawArgb: rgb(paw),
            bodyHiArgb: pal[2], screenFace: screenFace
        )
    }

    /// 9 只剪影各异的高清像素角色：恐龙、神龙、老虎、狮子、机器人、小猫、小狗、机器兔、小狐。
    public static let characters: [PixelCharacter] = [
        spec("dino", "dino", bg: "DCF5E5", body: "3F9B66", bodyHi: "66C488", belly: "F9E79F", headMain: "4FAF73", headBack: "348553", headTrim: "8ADBA5", visor: "348553", accent: "FF9E44", stripe: "24663E", nose: "244732", eye: "1E2630", paw: "8ADBA5", screenFace: false),
        spec("dragon", "dragon", bg: "E0F3F7", body: "2E7C8F", bodyHi: "55B2C4", belly: "FFE599", headMain: "378FA4", headBack: "215C6B", headTrim: "8CE0F0", visor: "215C6B", accent: "FFD15C", stripe: "E85D5D", nose: "193842", eye: "1A2836", paw: "8CE0F0", screenFace: false),
        spec("tiger", "tiger", bg: "FFF0DB", body: "F2993F", bodyHi: "FFB86B", belly: "FFF6E8", headMain: "F7A244", headBack: "D97C26", headTrim: "FFF6E8", visor: "FFF6E8", accent: "FFD9A8", stripe: "3B2820", nose: "D9626B", eye: "231F20", paw: "FFF6E8", screenFace: false),
        spec("lion", "lion", bg: "FFF4D6", body: "E8B454", bodyHi: "F7CE79", belly: "FFF3D6", headMain: "F5C362", headBack: "C99236", headTrim: "FFE8B3", visor: "FFF3D6", accent: "A85D2A", stripe: "7A3E1A", nose: "4A2A20", eye: "2B1F1B", paw: "FFE8B3", screenFace: false),
        spec("robot", "robot", bg: "DFE8FA", body: "6474A8", bodyHi: "97A7DB", belly: "394570", headMain: "DCE4F5", headBack: "8594C2", headTrim: "FEFEFA", visor: "1F264A", accent: "FF83A1", stripe: "69F6DA", nose: "1F264A", eye: "69F6DA", paw: "B8C5EA", screenFace: true),
        spec("cat", "cat", bg: "FCE8F0", body: "7A839E", bodyHi: "A6AECC", belly: "FEFEFA", headMain: "8B94B0", headBack: "616985", headTrim: "FEFEFA", visor: "FEFEFA", accent: "FF96B7", stripe: "4D546B", nose: "FF83A1", eye: "202438", paw: "FEFEFA", screenFace: false),
        spec("dog", "dog", bg: "F7EDE1", body: "C98E59", bodyHi: "E3AF7B", belly: "FFF3E2", headMain: "D49B64", headBack: "A66E3F", headTrim: "FFF3E2", visor: "FFF3E2", accent: "7D4C2B", stripe: "7D4C2B", nose: "2A2020", eye: "231D1A", paw: "FFF3E2", screenFace: false),
        spec("bunny", "bunny", bg: "D5F2EC", body: "655ADC", bodyHi: "A9A0FF", belly: "DEDFFF", headMain: "FEFEFA", headBack: "A9A0FF", headTrim: "DEDFFF", visor: "21234E", accent: "FF83A1", stripe: "69F6DA", nose: "FF83A1", eye: "69F6DA", paw: "FEFEFA", screenFace: true),
        spec("fox", "fox", bg: "FDEADF", body: "E86D3A", bodyHi: "FF9461", belly: "FFF5EB", headMain: "ED7642", headBack: "BA4F22", headTrim: "FFF5EB", visor: "FFF5EB", accent: "3A2824", stripe: "FFF5EB", nose: "2E201E", eye: "231A1A", paw: "3A2824", screenFace: false),
    ]

    public static func character(slot: Int) -> PixelCharacter {
        characters[max(0, min(characters.count - 1, slot))]
    }

    public static func defaultSlot(for tool: String) -> Int {
        switch tool.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "pi": return 5
        case "codex": return 4
        case "claude", "claude-code": return 3
        case "omp": return 2
        case "opencode": return 0
        case "devin": return 6
        case "grok": return 8
        case "agy", "antigravity": return 1
        default: return 7
        }
    }

    public static func phaseOffsetMs(seed: String) -> Int {
        let hash = seed.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7FFF }
        return hash % 3700
    }

    private static func clamp(_ v: Float, _ lo: Float, _ hi: Float) -> Float {
        min(hi, max(lo, v))
    }

    private static func buildModel(_ species: String) -> [UInt8] {
        var grid = Array(repeating: UInt8(0), count: gx * gy * gz)

        func put(_ x: Int, _ y: Int, _ z: Int, _ mat: UInt8) {
            if x >= 0 && x < gx && y >= 0 && y < gy && z >= 0 && z < gz {
                grid[(z * gy + y) * gx + x] = mat
            }
        }

        func ellip(_ ecx: Float, _ ecy: Float, _ ecz: Float, _ rx: Float, _ ry: Float, _ rz: Float, _ fn: (Int, Int, Int, Float) -> UInt8) {
            let z0 = max(0, Int(ecz - rz) - 1)
            let z1 = min(gz - 1, Int(ecz + rz) + 1)
            let y0 = max(0, Int(ecy - ry) - 1)
            let y1 = min(gy - 1, Int(ecy + ry) + 1)
            let x0 = max(0, Int(ecx - rx) - 1)
            let x1 = min(gx - 1, Int(ecx + rx) + 1)
            for z in z0...z1 {
                for y in y0...y1 {
                    for x in x0...x1 {
                        let dx = (Float(x) - ecx) / rx
                        let dy = (Float(y) - ecy) / ry
                        let dz = (Float(z) - ecz) / rz
                        let d = dx * dx + dy * dy + dz * dz
                        if d <= 1 {
                            let m = fn(x, y, z, d)
                            if m != empty { put(x, y, z, m) }
                        }
                    }
                }
            }
        }

        switch species {
        case "dino":
            ellip(cx, cy, 5.0, 6.2, 5.2, 4.5) { x, y, z, _ in
                if Float(y) > cy + 2.0 && abs(Float(x) - cx) <= 3.5 && z <= 8 { return belly }
                return Float(y) > cy + 1 ? bodyHi : body
            }
            for dy in 1...6 {
                let r = max(Float(1.1), 3.0 - Float(dy) * 0.35)
                ellip(cx, cy - 4.0 - Float(dy) * 0.9, 4.5 - Float(dy) * 0.25, r, 1.5, r) { _, _, _, _ in
                    dy < 5 ? body : headBack
                }
            }
            ellip(cx, cy - 0.4, 14.5, 7.4, 6.2, 6.2) { _, y, _, _ in
                Float(y) < cy - 2 ? headBack : headMain
            }
            ellip(cx, cy + 5.4, 13.6, 5.6, 4.6, 3.8) { _, _, z, _ in
                if z <= 11 { return belly }
                return z >= 16 ? headTrim : headMain
            }
            put(12, 23, 15, nose); put(17, 23, 15, nose)
            put(11, 22, 11, belly); put(18, 22, 11, belly)
            put(11, 22, 10, belly); put(18, 22, 10, belly)
            for i in 0...6 {
                let fi = Float(i)
                ellip(
                    cx + 5.2 + fi * 0.9,
                    cy - 2.0 - fi * 0.4,
                    4.0 + fi * 0.55,
                    max(Float(1.0), 2.2 - fi * 0.2),
                    max(Float(1.0), 1.9 - fi * 0.18),
                    max(Float(1.0), 2.1 - fi * 0.2)
                ) { _, _, _, _ in i % 2 == 0 ? body : bodyHi }
            }
            for spec in [(12, 20, 6, 2), (8, 17, 5, 1), (5, 13, 4, 1), (4, 9, 3, 1), (3, 5, 2, 1)] {
                let (sy, sz, h, w0) = spec
                for dz in 0..<h {
                    let w = dz < h - 2 ? w0 : (dz < h - 1 ? 1 : 0)
                    for dx in -w...w {
                        put(14 + dx, sy, sz + dz, accent)
                        put(15 + dx, sy, sz + dz, accent)
                    }
                }
            }
            for side in [-1, 1] {
                ellip(cx + Float(side) * 3.4, cy - 0.8, 22.0, 1.5, 1.4, 2.5) { _, _, _, _ in accent }
            }

        case "dragon":
            ellip(cx, cy, 5.2, 5.8, 5.0, 4.4) { x, y, _, _ in
                (Float(y) > cy + 1.8 && abs(Float(x) - cx) <= 3.0) ? belly : body
            }
            for i in 0...5 {
                let fi = Float(i)
                let r = max(Float(1.0), 2.3 - fi * 0.25)
                ellip(cx + fi * 0.4, cy - 4.0 - fi, 4.5 + sin(fi * 0.8), r, 1.4, r) { _, _, _, _ in body }
            }
            for side in [-1, 1] {
                for dw in 1...6 {
                    let fdw = Float(dw)
                    let wx = Int(cx + Float(side) * (5.2 + fdw * 0.9))
                    let wy = Int(cy - 3.5 - fdw * 0.25)
                    let wzTop = 10.0 + fdw * 0.85
                    let zStart = max(4, Int(wzTop - 4.5 + fdw * 0.3))
                    for z in zStart...Int(wzTop) {
                        put(wx, wy, z, z >= Int(wzTop) - 1 ? accent : stripe)
                        put(wx, wy + 1, z, z < Int(wzTop) ? bodyHi : accent)
                    }
                }
            }
            ellip(cx, cy - 0.5, 14.8, 7.6, 6.2, 5.8) { _, y, _, _ in
                Float(y) < cy - 2 ? headBack : headMain
            }
            ellip(cx, cy + 4.8, 13.5, 4.4, 3.6, 3.2) { _, y, _, _ in
                Float(y) > cy + 6 ? headTrim : headMain
            }
            put(13, 21, 15, nose); put(16, 21, 15, nose)
            for side in [-1, 1] {
                let bx = side == -1 ? 10 : 19
                for dz in 0...8 {
                    let z = 19 + dz
                    let hx = bx + side * (dz / 3)
                    let hy = 11 - (dz / 2)
                    put(hx, hy, z, accent)
                    put(hx + (side == -1 ? -1 : 1), hy, z, accent)
                    put(hx, hy + 1, z, accent)
                    if dz == 4 {
                        put(hx + side * 2, hy, z + 1, accent)
                        put(hx + side * 2, hy, z + 2, headTrim)
                    }
                }
            }
            for (sy, sz) in [(12, 20), (8, 17), (6, 13), (5, 9)] {
                for dx in 14...15 {
                    put(dx, sy, sz, stripe); put(dx, sy, sz + 1, stripe); put(dx, sy, sz + 2, accent)
                }
            }

        case "tiger":
            ellip(cx, cy, 5.0, 6.4, 5.2, 4.4) { x, y, z, _ in
                if Float(y) > cy + 2.2 && abs(Float(x) - cx) <= 3.6 { return belly }
                if (z == 3 || z == 6) && abs(Float(x) - cx) >= 4 { return stripe }
                return body
            }
            for i in 0...5 {
                let fi = Float(i)
                ellip(cx + 3.5 + fi * 0.5, cy - 4.0 - fi * 0.7, 4.5 + fi * 0.6, 1.4, 1.4, 1.4) { _, _, _, _ in
                    i % 2 == 1 ? stripe : body
                }
            }
            ellip(cx, cy, 14.8, 9.2, 7.2, 6.6) { _, y, _, _ in
                Float(y) < cy - 2 ? headBack : headMain
            }
            for side in [-1, 1] {
                ellip(cx + Float(side) * 8.2, cy + 1.5, 12.2, 2.8, 2.6, 2.6) { _, _, _, _ in belly }
            }
            ellip(cx, cy + 5.6, 12.4, 3.8, 2.6, 2.4) { _, _, _, _ in belly }
            put(14, 21, 13, nose); put(15, 21, 13, nose); put(14, 21, 12, nose); put(15, 21, 12, nose)
            for z in 18...20 {
                for x in 12...17 {
                    if z == 19 && x != 14 && x != 15 { continue }
                    put(x, 19, z, stripe); put(x, 20, z, stripe)
                }
            }
            for side in [-1, 1] {
                for z in [13, 15] {
                    for dxx in 0...2 { put(Int(cx + Float(side) * (5.5 + Float(dxx))), 19, z, stripe) }
                }
            }
            for side in [-1, 1] {
                ellip(cx + Float(side) * 6.8, cy - 0.5, 20.5, 2.8, 1.8, 2.8) { _, y, _, d in
                    if Float(y) < cy - 0.5 { return stripe }
                    return (Float(y) > cy + 0.4 && d < 0.55) ? accent : headMain
                }
            }

        case "lion":
            ellip(cx, cy, 5.0, 6.2, 5.0, 4.4) { x, y, _, _ in
                (Float(y) > cy + 2.0 && abs(Float(x) - cx) <= 3.2) ? belly : body
            }
            for i in 0...5 {
                let fi = Float(i)
                let r: Float = i < 4 ? 1.2 : 2.2
                ellip(cx + 3.0 + fi * 0.5, cy - 4.0 - fi * 0.7, 4.0 + fi * 0.5, r, r, r) { _, _, _, _ in
                    i >= 4 ? accent : body
                }
            }
            for ai in 0..<16 {
                let ang = Float(ai) / 16.0 * 2.0 * Float.pi
                ellip(cx + cos(ang) * 8.2, cy - 1.2, 14.8 + sin(ang) * 6.8, 3.6, 3.4, 3.6) { _, y, _, _ in
                    Float(y) < cy - 3.2 ? stripe : accent
                }
            }
            ellip(cx, cy - 2.6, 14.8, 9.6, 5.0, 7.6) { _, y, _, _ in
                Float(y) < cy - 5.5 ? stripe : accent
            }
            ellip(cx, cy + 2.0, 14.5, 6.8, 4.6, 5.4) { _, _, _, _ in headMain }
            ellip(cx, cy + 5.8, 12.6, 3.6, 2.4, 2.2) { _, _, _, _ in belly }
            put(14, 21, 13, nose); put(15, 21, 13, nose); put(14, 21, 12, nose); put(15, 21, 12, nose)
            for side in [-1, 1] {
                ellip(cx + Float(side) * 6.2, cy + 1.0, 20.6, 2.2, 1.6, 2.2) { _, y, _, d in
                    (Float(y) > cy + 1.5 && d < 0.5) ? belly : headMain
                }
            }

        case "robot":
            for z in 1...8 {
                for y in 9...18 {
                    for x in 8...21 {
                        if (x == 8 || x == 21) && (y == 9 || y == 18) { continue }
                        let mat: UInt8 = (y == 18 && x >= 11 && x <= 18 && z >= 3 && z <= 6) ? belly : (y == 18 ? bodyHi : body)
                        put(x, y, z, mat)
                    }
                }
            }
            put(12, 18, 5, stripe); put(13, 18, 5, stripe); put(15, 18, 5, accent); put(16, 18, 5, accent); put(17, 18, 5, headTrim)
            for z in 9...21 {
                for y in 7...20 {
                    for x in 5...24 {
                        let ce = x == 5 || x == 24
                        let cye = y == 7 || y == 20
                        let cze = z == 9 || z == 21
                        if (ce && cye) || (ce && cze) || (cye && cze) { continue }
                        let mat: UInt8
                        if y >= 18 && z >= 11 && z <= 19 && x >= 7 && x <= 22 { mat = visor }
                        else if y <= 10 { mat = headBack }
                        else if z == 21 { mat = headTrim }
                        else { mat = headMain }
                        put(x, y, z, mat)
                    }
                }
            }
            for side in [-1, 1] {
                let bx = side == -1 ? 4 : 25
                for z in 13...17 {
                    for y in 12...15 {
                        put(bx, y, z, ((z == 13 || z == 17) && (y == 12 || y == 15)) ? headBack : headTrim)
                    }
                }
            }
            for z in 22...28 { put(10, 13, z, headBack); put(10, 14, z, headBack) }
            ellip(10, 13.5, 29.2, 1.8, 1.8, 1.8) { _, _, _, _ in stripe }
            for z in 22...25 { put(19, 13, z, headBack); put(19, 14, z, headBack) }
            ellip(19, 13.5, 26.2, 1.5, 1.5, 1.5) { _, _, _, _ in accent }

        case "cat":
            ellip(cx, cy, 5.0, 5.6, 4.8, 4.4) { x, y, _, _ in
                (Float(y) > cy + 1.8 && abs(Float(x) - cx) <= 3.0) ? belly : body
            }
            for i in 0...9 {
                let fi = Float(i)
                ellip(cx + 4.8 + sin(fi * 0.7) * 1.4, cy - 4.2 - min(4.0, fi * 0.4), 3.5 + fi * 1.1, 1.35, 1.35, 1.35) { _, _, _, _ in
                    if i >= 8 { return headTrim }
                    return i % 3 == 1 ? stripe : body
                }
            }
            ellip(cx, cy, 14.5, 8.6, 6.8, 6.2) { _, y, _, _ in
                Float(y) < cy - 2 ? headBack : headMain
            }
            ellip(cx, cy + 5.2, 12.2, 3.2, 2.2, 2.0) { _, _, _, _ in belly }
            put(14, 20, 13, nose); put(15, 20, 13, nose)
            for sx in [11, 12, 14, 15, 17, 18] {
                for z in 18...20 {
                    if (sx == 14 || sx == 15) && z == 18 { continue }
                    put(sx, 19, z, stripe)
                }
            }
            for side in [-1, 1] {
                let ex = side == -1 ? 8 : 21
                for dz in 0...8 {
                    let z = 19 + dz
                    let hw = dz < 2 ? 3 : (dz < 5 ? 2 : (dz < 7 ? 1 : 0))
                    for dy in -1...1 {
                        if dz >= 6 && dy == -1 { continue }
                        for dx in -hw...hw {
                            let mat: UInt8
                            if dy == 1 && abs(dx) <= max(0, hw - 1) && dz >= 1 && dz <= 5 { mat = accent }
                            else if dy == -1 { mat = headBack }
                            else { mat = headMain }
                            put(ex + dx, 13 + dy, z, mat)
                        }
                    }
                }
            }

        case "dog":
            ellip(cx, cy, 5.0, 6.2, 5.0, 4.4) { x, y, _, _ in
                (Float(y) > cy + 2.0 && abs(Float(x) - cx) <= 3.2) ? belly : body
            }
            for i in 0...3 {
                let fi = Float(i)
                ellip(cx + 3.0 + fi * 0.8, cy - 4.0 - fi * 0.5, 5.0 + fi * 0.9, 1.5, 1.5, 1.5) { _, _, _, _ in
                    i == 3 ? headTrim : body
                }
            }
            ellip(cx, cy, 14.8, 8.2, 6.8, 6.3) { _, y, _, _ in
                Float(y) < cy - 2 ? headBack : headMain
            }
            ellip(cx, cy + 5.8, 12.6, 4.2, 3.6, 3.0) { _, _, _, _ in belly }
            ellip(cx, cy + 8.8, 13.4, 1.5, 1.2, 1.2) { _, _, _, _ in nose }
            put(14, 22, 10, accent); put(15, 22, 10, accent)
            for side in [-1, 1] {
                for dz in 0...10 {
                    let z = Float(19 - dz)
                    let ex = cx + Float(side) * (7.8 + ((3...6).contains(dz) ? 1.4 : 0.6))
                    let ey = cy + (dz < 4 ? 0.6 : 1.4)
                    ellip(ex, ey, z, dz < 8 ? 2.2 : 1.8, 2.2, 1.6) { _, y, _, _ in
                        (dz >= 7 || Float(y) < cy) ? accent : stripe
                    }
                }
            }

        case "bunny":
            ellip(cx, cy, 5.0, 6.0, 5.0, 4.4) { _, y, z, _ in
                (Float(y) > cy + 1.8 && (4...6).contains(z)) ? bodyHi : body
            }
            for x in 14...15 { put(x, 18, 4, headTrim); put(x, 18, 5, accent) }
            ellip(cx, cy, 14.5, 9.2, 7.2, 6.4) { x, y, z, _ in
                if Float(y) > cy + 2.4 && (10...18).contains(z) && abs(Float(x) - cx) <= 6.0 { return visor }
                if Float(y) < cy - 1.8 { return headBack }
                return z >= 19 ? headTrim : headMain
            }
            for side in [-1, 1] {
                let earX = side == -1 ? 10 : 19
                for z in 20...30 {
                    let by = z < 27 ? 13 : 12
                    for dy in -1...1 {
                        for dx in -1...1 {
                            if z == 30 && abs(dx) + abs(dy) > 1 { continue }
                            let mat: UInt8
                            if dy == 1 && dx == 0 && (22...27).contains(z) { mat = accent }
                            else if dy == -1 { mat = headBack }
                            else if z < 27 { mat = headMain }
                            else { mat = headTrim }
                            put(earX + dx, by + dy, z, mat)
                        }
                    }
                }
            }

        default: // fox
            ellip(cx, cy, 5.0, 5.8, 4.8, 4.4) { x, y, _, _ in
                (Float(y) > cy + 1.8 && abs(Float(x) - cx) <= 3.2) ? belly : body
            }
            for i in 0...7 {
                let fi = Float(i)
                let r = 2.0 + sin(fi * 0.45) * 1.4
                ellip(cx + 3.2 + fi * 0.8, cy - 4.0 - fi * 0.7, 4.2 + fi * 0.8, r, r * 0.85, r) { _, _, _, _ in
                    i >= 5 ? belly : body
                }
            }
            ellip(cx, cy, 14.5, 8.6, 6.8, 6.0) { _, y, _, _ in
                Float(y) < cy - 2 ? headBack : headMain
            }
            for side in [-1, 1] {
                ellip(cx + Float(side) * 7.8, cy + 2.2, 11.8, 3.0, 2.8, 2.4) { _, _, _, _ in belly }
            }
            ellip(cx, cy + 6.2, 12.6, 3.0, 3.6, 2.4) { _, _, z, _ in
                z <= 12 ? belly : headMain
            }
            ellip(cx, cy + 9.2, 13.0, 1.1, 1.0, 1.0) { _, _, _, _ in nose }
            for side in [-1, 1] {
                let ex = side == -1 ? 7 : 22
                for dz in 0...9 {
                    let z = 19 + dz
                    let hw = dz < 2 ? 3 : (dz < 6 ? 2 : (dz < 8 ? 1 : 0))
                    let drift = side * (dz / 3)
                    for dy in -1...1 {
                        if dz >= 7 && dy == -1 { continue }
                        for dx in -hw...hw {
                            let mat: UInt8
                            if dz >= 7 { mat = accent }
                            else if dy == 1 && abs(dx) <= max(0, hw - 1) && (1...5).contains(dz) { mat = belly }
                            else if dy == -1 { mat = headBack }
                            else { mat = headMain }
                            put(ex + dx + drift, 13 + dy, z, mat)
                        }
                    }
                }
            }
        }
        return grid
    }

    public static func pose(
        _ phase: String,
        elapsedMs: Int,
        reduced: Bool = false,
        phaseOffsetMs: Int = 0,
        interaction: StackInteraction = StackInteraction()
    ) -> StackPose {
        let action = resolveAction(phase)
        if reduced || action == "still" {
            return StackPose(
                yaw: 0,
                mood: action == "still" ? "idle" : action,
                laptop: action == "working",
                badge: badgeFor(action)
            )
        }
        let t = Float(max(0, elapsedMs) + phaseOffsetMs) * 0.001
        let energy = clamp(interaction.typingEnergy, 0, 1)
        let stream = clamp(interaction.streamRate, 0, 1)
        let tap = clamp(interaction.tapProgress, 0, 1)
        let send = clamp(interaction.sendProgress, 0, 1)

        let idleAmbient: String
        if action == "idle" && energy < 0.05 && tap == 0 && send == 0 {
            switch Int(t.truncatingRemainder(dividingBy: 28)) {
            case 5...6: idleAmbient = "nod"
            case 10...11: idleAmbient = "peek"
            case 16...17: idleAmbient = "stretch"
            case 21...22: idleAmbient = "peek_right"
            case 25...26: idleAmbient = "coffee"
            default: idleAmbient = "idle"
            }
        } else {
            idleAmbient = action
        }

        let effectiveAction: String = (interaction.sleepy && action == "idle" && energy < 0.05 && tap == 0 && send == 0) ? "stopped" : idleAmbient

        let blinkWindow: Float = energy > 0.35 ? 4.8 : 3.7
        let noBlink: Set<String> = [
            "done", "failed", "laugh", "angry", "stretch", "eat",
            "cry", "love", "surprised", "scared", "celebrate", "party",
        ]
        let blink = !noBlink.contains(effectiveAction) && !interaction.dizzy && tap == 0 && !interaction.surprised && (
            effectiveAction == "stopped" ||
            (effectiveAction == "sleep_yawn" && t.truncatingRemainder(dividingBy: 2.8) > 1.0) ||
            t.truncatingRemainder(dividingBy: blinkWindow) > blinkWindow - 0.16
        )

        var yaw: Float
        switch effectiveAction {
        case "idle": yaw = sin(t * 1.1) * (0.26 * (1 - energy * 0.7))
        case "wave": yaw = sin(t * 3.0) * 0.22
        case "thinking": yaw = -0.28 + sin(t * 1.3) * 0.16
        case "dispatch": yaw = sin(t * 2.8) * 0.42
        case "working": yaw = sin(t * (2.4 + stream * 1.4)) * 0.18
        case "summarizing": yaw = sin(t * 1.9) * 0.24
        case "approval": yaw = sin(t * 2.2) * 0.12
        case "question": yaw = 0.22 + sin(t * 1.8) * 0.10
        case "done": yaw = sin(t * 3.6) * 0.42
        case "failed": yaw = sin(t * 9.0) * 0.16
        case "stopped": yaw = sin(t * 0.8) * 0.08
        case "independent": yaw = sin(t * 2.0) * 0.36
        case "dance": yaw = sin(t * 5.2) * 0.56
        case "spin": yaw = t * 3.2
        case "jump": yaw = sin(t * 3.0) * 0.16
        case "peek": yaw = 0.42 + sin(t * 1.4) * 0.14
        case "peek_right": yaw = -0.42 + sin(t * 1.4) * 0.14
        case "shy": yaw = sin(t * 4.4) * 0.32
        case "laugh": yaw = sin(t * 7.5) * 0.16
        case "angry": yaw = sin(t * 12.0) * 0.12
        case "eat": yaw = sin(t * 3.2) * 0.15
        case "sleep_yawn": yaw = sin(t * 1.1) * 0.10
        case "bow": yaw = sin(t * 2.0) * 0.06
        case "nod": yaw = 0
        case "stretch": yaw = sin(t * 1.8) * 0.12
        case "cry": yaw = sin(t * 4.0) * 0.14
        case "love": yaw = sin(t * 3.0) * 0.28
        case "surprised": yaw = sin(t * 10.0) * 0.08
        case "proud": yaw = -0.18 + sin(t * 2.0) * 0.18
        case "confused": yaw = sin(t * 2.4) * 0.38
        case "scared": yaw = sin(t * 24.0) * 0.09
        case "clap": yaw = sin(t * 3.5) * 0.14
        case "salute": yaw = -0.08
        case "sing": yaw = sin(t * 4.2) * 0.26
        case "flip": yaw = t * 7.2
        case "party": yaw = sin(t * 7.8) * 0.62
        case "coffee": yaw = sin(t * 1.6) * 0.12
        case "read": yaw = sin(t * 1.8) * 0.14
        case "search": yaw = sin(t * 2.2) * 0.48
        case "celebrate": yaw = sin(t * 4.5) * 0.34
        default: yaw = 0
        }
        if interaction.enterProgress >= 0 && interaction.enterProgress <= 0.99 {
            let e = 1 - (1 - interaction.enterProgress) * (1 - interaction.enterProgress)
            yaw += (1 - e) * Float.pi
        }
        yaw += clamp(interaction.lookX, -1, 1) * 0.46

        var bobY: Float
        switch effectiveAction {
        case "done": bobY = sin(t * 9.0) * 2.1
        case "wave": bobY = sin(t * 7.0) * 1.4
        case "stopped": bobY = sin(t * 1.5) * 0.7
        case "working": bobY = sin(t * (8.0 + stream * 6.0)) * 0.65
        case "dance": bobY = -abs(sin(t * 5.2)) * 2.4
        case "spin": bobY = -abs(sin(t * 3.2)) * 1.6
        case "jump", "celebrate": bobY = -max(0, sin(t * 5.4)) * 5.2
        case "flip": bobY = -abs(sin(t * 3.6)) * 6.2
        case "party": bobY = -abs(sin(t * 7.8)) * 3.2
        case "laugh": bobY = sin(t * 16.0) * 1.6
        case "angry": bobY = sin(t * 22.0) * 0.55
        case "eat": bobY = sin(t * 10.0) * 0.65
        case "bow": bobY = abs(sin(t * 2.6)) * 2.8
        case "nod": bobY = abs(sin(t * 7.0)) * 1.9
        case "stretch": bobY = -1.4 * abs(sin(t * 2.0))
        case "cry": bobY = abs(sin(t * 5.0)) * 1.2
        case "love": bobY = -abs(sin(t * 4.5)) * 1.8
        case "surprised": bobY = -max(0, sin(t * 6.0)) * 3.8
        case "proud": bobY = -0.9 + sin(t * 4.0) * 0.9
        case "scared": bobY = 0.8 + sin(t * 28.0) * 0.5
        case "clap": bobY = -abs(sin(t * 10.0)) * 1.4
        case "sing": bobY = sin(t * 8.4) * 1.3
        case "coffee": bobY = sin(t * 2.2) * 0.6
        default: bobY = sin(t * 2.6) * 0.9
        }
        if energy > 0.05 { bobY += sin(t * 14) * energy * 0.85 }

        var shakeX: Float
        switch effectiveAction {
        case "failed": shakeX = sin(t * 38.0) * 1.6
        case "angry": shakeX = sin(t * 34.0) * 0.9
        case "scared": shakeX = sin(t * 46.0) * 1.3
        case "cry": shakeX = sin(t * 18.0) * 0.45
        case "dance": shakeX = sin(t * 5.2) * 1.5
        case "party": shakeX = sin(t * 7.8) * 1.8
        default: shakeX = 0
        }

        var squash: Float
        switch effectiveAction {
        case "dance": squash = 1 + cos(t * 10.4) * 0.09
        case "party": squash = 1 + cos(t * 15.6) * 0.11
        case "jump", "celebrate": squash = sin(t * 5.4) > 0.2 ? 1.13 : 0.87
        case "flip": squash = 1 + sin(t * 7.2) * 0.15
        case "laugh": squash = 1 + sin(t * 16.0) * 0.08
        case "angry", "scared": squash = 0.93
        case "bow", "cry": squash = 0.92
        case "surprised": squash = 1.12
        case "proud": squash = 1.06
        case "stretch": squash = 1 + abs(sin(t * 2.0)) * 0.16
        case "sleep_yawn": squash = 1 + sin(t * 2.2) * 0.07
        default: squash = 1
        }

        let blushSet: Set<String> = ["shy", "peek", "peek_right", "laugh", "love", "sing", "celebrate"]
        var blushBoost = blushSet.contains(effectiveAction)
        let mouthSet: Set<String> = ["sleep_yawn", "eat", "surprised", "sing"]
        let surprisedMouth = interaction.surprised || mouthSet.contains(effectiveAction)
        let angryEyes = effectiveAction == "angry"
        let cryEyes = effectiveAction == "cry"
        let loveEyes = effectiveAction == "love"
        let pawIn: Float = effectiveAction == "clap" ? abs(sin(t * 10.0)) * 2.8 : 0

        var pawL: Float
        var pawR: Float
        let workFreq = 18.0 + stream * 12.0
        switch effectiveAction {
        case "working":
            let flip = sin(t * workFreq) > 0
            pawL = flip ? 2.4 : 0.2
            pawR = flip ? 0.2 : 2.4
        case "wave": pawL = 0; pawR = 3.2 + sin(t * 12.0) * 1.1
        case "salute": pawL = 0.2; pawR = 4.2
        case "done", "jump", "celebrate": let l = 2.8 + sin(t * 10.0) * 1.2; pawL = l; pawR = l
        case "approval", "stretch": pawL = 3.6; pawR = 3.6
        case "thinking": pawL = 0; pawR = 1.9 + sin(t * 3.0) * 0.7
        case "dispatch": pawL = 0.4; pawR = 2.2 + sin(t * 8.0) * 1.0
        case "question", "confused": pawL = 1.8; pawR = 0.3
        case "dance", "party":
            let up = sin(t * (effectiveAction == "party" ? 7.8 : 5.2)) > 0
            pawL = up ? 3.8 : 0.6
            pawR = up ? 0.6 : 3.8
        case "shy": pawL = 2.2 + sin(t * 6) * 0.4; pawR = 2.2 - sin(t * 6) * 0.4
        case "cry": pawL = 2.4 + sin(t * 8) * 0.4; pawR = 2.4 - sin(t * 8) * 0.4
        case "love": pawL = 2.1 + sin(t * 5) * 0.5; pawR = 2.1 + sin(t * 5) * 0.5
        case "surprised", "scared": pawL = 2.8; pawR = 2.8
        case "proud": pawL = 1.0; pawR = 1.0
        case "clap": pawL = 2.0; pawR = 2.0
        case "sing": pawL = 1.6 + sin(t * 8) * 0.9; pawR = 2.6 - sin(t * 8) * 0.9
        case "flip": pawL = 3.2; pawR = 3.2
        case "coffee": pawL = 0.4; pawR = 2.4 + sin(t * 2.2) * 0.9
        case "read", "search": pawL = 1.8; pawR = 1.8
        case "laugh": pawL = 2.0 + abs(sin(t * 16)) * 1.2; pawR = 2.0 + abs(cos(t * 16)) * 1.2
        case "angry": pawL = 1.8; pawR = 1.8
        case "eat": pawL = 2.4 + sin(t * 10) * 0.8; pawR = 2.4 - sin(t * 10) * 0.8
        case "bow": pawL = 0.3; pawR = 0.3
        default:
            pawL = max(0, sin(t * (2.2 + energy * 9))) * (0.8 + energy * 0.9)
            pawR = max(0, -sin(t * (2.2 + energy * 9))) * (0.8 + energy * 0.9)
        }

        if interaction.surprised {
            bobY -= 1.2; squash = 1.07
            pawL = max(pawL, 1.8); pawR = max(pawR, 1.8)
        }
        if send > 0 {
            let s = sin(send * Float.pi)
            bobY -= s * 2.8; squash = 1 + s * 0.08
            pawR = max(pawR, 3.6 * s)
        }

        var burstProgress: Float = 0
        var burstKind = interaction.burstKind
        if tap > 0 {
            blushBoost = true
            burstProgress = tap
            if interaction.dizzy {
                yaw += tap * 2 * Float.pi * 1.5
                shakeX += sin(tap * 24) * 1.3 * (1 - tap)
                squash = 1 + sin(tap * 18) * 0.08 * (1 - tap)
                bobY -= sin(tap * Float.pi) * 3.0
                pawL = 2.6; pawR = 2.6
            } else {
                if tap < 0.18 { squash = 1 - 0.16 * sin((tap / 0.18) * Float.pi) }
                else if tap < 0.55 { squash = 1 + 0.14 * sin(((tap - 0.18) / 0.37) * Float.pi) }
                else { squash = 1 - 0.05 * sin(((tap - 0.55) / 0.45) * Float.pi) }
                bobY -= sin(min(1, tap * 1.35) * Float.pi) * 3.4
                pawL = max(pawL, 2.8 * sin(tap * Float.pi))
                pawR = max(pawR, 2.8 * sin(tap * Float.pi))
            }
        } else if send > 0 {
            burstProgress = send
            burstKind = "send"
        }

        var gazeX: Float
        switch effectiveAction {
        case "thinking": gazeX = -0.9
        case "peek": gazeX = -1.4
        case "peek_right": gazeX = 1.4
        case "search": gazeX = sin(t * 3.8) * 1.6
        case "dispatch": gazeX = sin(t * 4.2) * 1.3
        case "working", "summarizing": gazeX = sin(t * (6.5 + stream * 5)) * 0.7
        default: gazeX = 0
        }
        gazeX += clamp(interaction.lookX, -1, 1) * 1.65

        var gazeZ: Float
        switch effectiveAction {
        case "thinking", "proud": gazeZ = 0.6
        case "working", "bow", "eat", "read", "cry": gazeZ = -0.4
        default: gazeZ = 0
        }
        gazeZ += clamp(interaction.lookY, -1, 1) * 1.15
        if interaction.triggerIdea { gazeZ += 0.6 }

        let fxMark: String?
        switch effectiveAction {
        case "dance", "sing": fxMark = "note"
        case "shy", "peek", "peek_right", "love": fxMark = "heart"
        case "laugh", "clap": fxMark = "mini_star"
        case "angry": fxMark = "anger"
        case "eat": fxMark = "snack"
        case "sleep_yawn": fxMark = "zzz"
        case "cry": fxMark = "tear"
        case "surprised": fxMark = "exclaim"
        case "proud": fxMark = "crown"
        case "confused": fxMark = "qmark"
        case "scared": fxMark = "sweat"
        case "salute", "flip": fxMark = "star"
        case "party", "celebrate": fxMark = "confetti"
        case "coffee": fxMark = "cup"
        case "read": fxMark = "book"
        case "search": fxMark = "magnifier"
        default: fxMark = nil
        }

        let activeBadge: String?
        if interaction.triggerIdea { activeBadge = "idea" }
        else if tap > 0 && !interaction.dizzy { activeBadge = nil }
        else if send > 0 { activeBadge = "send" }
        else if fxMark != nil { activeBadge = nil }
        else { activeBadge = badgeFor(effectiveAction) }

        let doneSet: Set<String> = ["laugh", "jump", "bow", "proud", "sing", "celebrate", "clap", "party"]
        let renderMood: String
        if tap > 0 && !interaction.dizzy { renderMood = "done" }
        else if doneSet.contains(effectiveAction) { renderMood = "done" }
        else if effectiveAction == "sleep_yawn" { renderMood = "stopped" }
        else { renderMood = effectiveAction }

        return StackPose(
            yaw: yaw, bobY: bobY, shakeX: shakeX, squash: squash, blink: blink,
            mood: renderMood, pawL: pawL, pawR: pawR,
            laptop: effectiveAction == "working" || effectiveAction == "summarizing",
            badge: activeBadge, gazeX: gazeX, gazeZ: gazeZ,
            blushBoost: blushBoost, surprisedMouth: surprisedMouth,
            angryEyes: angryEyes, cryEyes: cryEyes, loveEyes: loveEyes, pawIn: pawIn,
            dizzy: interaction.dizzy && tap > 0,
            burstProgress: burstProgress, burstKind: burstKind, fxMark: fxMark,
            codeSpeed: 1 + stream * 2.2, earLag: clamp(interaction.earLag, -1, 1),
            elapsedSec: t
        )
    }

    private static func badgeFor(_ action: String) -> String? {
        switch action {
        case "wave": return "star"
        case "thinking": return "idea"
        case "dispatch": return "send"
        case "working": return "keys"
        case "summarizing": return "note"
        case "approval": return "approve"
        case "question": return "ask"
        case "done": return "ok"
        case "failed": return "alert"
        case "stopped": return "rest"
        case "independent": return "out"
        default: return nil
        }
    }

    private static func shade(_ argb: UInt32, _ factor: Float) -> UInt32 {
        let r = UInt32(min(255, max(0, Int(Float((argb >> 16) & 0xFF) * factor))))
        let g = UInt32(min(255, max(0, Int(Float((argb >> 8) & 0xFF) * factor))))
        let b = UInt32(min(255, max(0, Int(Float(argb & 0xFF) * factor))))
        return 0xFF000000 | (r << 16) | (g << 8) | b
    }

    private static func mix(_ a: UInt32, _ b: UInt32, _ t: Float) -> UInt32 {
        let it = 1 - t
        let r = UInt32(min(255, max(0, Int(Float((a >> 16) & 0xFF) * it + Float((b >> 16) & 0xFF) * t))))
        let g = UInt32(min(255, max(0, Int(Float((a >> 8) & 0xFF) * it + Float((b >> 8) & 0xFF) * t))))
        let bl = UInt32(min(255, max(0, Int(Float(a & 0xFF) * it + Float(b & 0xFF) * t))))
        return 0xFF000000 | (r << 16) | (g << 8) | bl
    }

    private static func blitFx(_ out: inout [UInt32], _ n: Int, _ key: String, _ cx: Int, _ cy: Int, scale: Int = 2) {
        guard let rows = fxSprites[key], let first = rows.first else { return }
        let w = first.count
        let h = rows.count
        let x0 = cx - (w * scale) / 2
        let y0 = cy - (h * scale) / 2
        for (sy, row) in rows.enumerated() {
            for (sx, ch) in row.enumerated() {
                guard let col = fxColors[ch] else { continue }
                for dy in 0..<scale {
                    let ty = y0 + sy * scale + dy
                    if ty < 0 || ty >= n { continue }
                    for dx in 0..<scale {
                        let tx = x0 + sx * scale + dx
                        if tx >= 0 && tx < n { out[ty * n + tx] = col }
                    }
                }
            }
        }
    }

    private static func blitScaled(_ out: inout [UInt32], _ n: Int, _ sprite: SpriteBitmap, _ cx: Int, _ cy: Int, scale: Int = 2) {
        let x0 = cx - (sprite.width * scale) / 2
        let y0 = cy - (sprite.height * scale) / 2
        for sy in 0..<sprite.height {
            for sx in 0..<sprite.width {
                let px = sprite.argb[sy * sprite.width + sx]
                if px == 0 { continue }
                for dy in 0..<scale {
                    let ty = y0 + sy * scale + dy
                    if ty < 0 || ty >= n { continue }
                    for dx in 0..<scale {
                        let tx = x0 + sx * scale + dx
                        if tx >= 0 && tx < n { out[ty * n + tx] = px }
                    }
                }
            }
        }
    }

    /// 渲染 96×96 ARGB 像素帧到 `out`（大小至少 `resolution * resolution`）。
    public static func render(character: PixelCharacter, pose: StackPose, out: inout [UInt32], maskScratch: inout [Bool]) {
        let n = resolution
        let total = n * n
        precondition(out.count >= total && maskScratch.count >= total)
        for i in 0..<total { out[i] = 0; maskScratch[i] = false }

        let gb = bufferPool.borrow()
        defer { bufferPool.recycle(gb) }
        for i in 0..<total {
            gb.depth[i] = -999
            gb.lit[i] = 0
            gb.raw[i] = 0
        }

        let grid = modelCache.model(for: character.id)
        let cosY = cos(pose.yaw)
        let sinY = sin(pose.yaw)
        let scx: Float = 47.5 + pose.shakeX * 1.5
        let baseY: Float = 80.5 + pose.bobY * 1.5
        let squash = clamp(pose.squash, 0.76, 1.24)
        let scaleX: Float = 2.52 / sqrt(squash)
        let zStep: Float = 1.68 * squash
        let pitch = pose.pitch
        let pal = character.paletteArgb
        let organic: Float = character.id == "robot" ? 0.10 : 0.42

        let xMin = max(1, min(n - 2, Int(scx - 38)))
        let xMax = max(1, min(n - 2, Int(scx + 38)))
        let yMin = max(1, min(n - 2, Int(baseY - Float(gz) * zStep - 16)))
        let yMax = max(1, min(n - 2, Int(baseY + 13)))

        func occ(_ vx: Int, _ vy: Int, _ vz: Int) -> Float {
            if vx >= 0 && vx < gx && vy >= 0 && vy < gy && vz >= 0 && vz < gz && grid[(vz * gy + vy) * gx + vx] != empty {
                return 1
            }
            return 0
        }

        // Pass 1: 深度/法线 G-buffer 射线采样 + 冷暖色相偏移 3 阶 Cel 光照
        for sx in xMin...xMax {
            let rx = (Float(sx) - scx) / scaleX
            for sy in yMin...yMax {
                for z in stride(from: gz - 1, through: 0, by: -1) {
                    let dy = Float(sy) - (baseY - Float(z) * zStep)
                    if dy > 26 || dy < -26 { continue }
                    let ry = dy / (pitch * scaleX)
                    let lagOffset: Float = z >= 21 ? pose.earLag * (Float(z - 20) / 9.0) * 2.1 : 0
                    let rxAdj = rx - lagOffset
                    let vx = Int((rxAdj * cosY + ry * sinY + cx).rounded())
                    let vy = Int((-rxAdj * sinY + ry * cosY + cy).rounded())
                    if vx >= 0 && vx < gx && vy >= 0 && vy < gy {
                        let mat = Int(grid[(z * gy + vy) * gx + vx])
                        if mat != 0 {
                            var gxN = (occ(vx - 1, vy, z) - occ(vx + 1, vy, z)) + (Float(vx) - cx) * organic
                            var gyN = (occ(vx, vy - 1, z) - occ(vx, vy + 1, z)) + (Float(vy) - cy) * organic
                            var gzN = (occ(vx, vy, z - 1) - occ(vx, vy, z + 1)) + (Float(z) - 14.0) * (organic * 0.6)
                            let invLen = 1.0 / max(1e-4, sqrt(gxN * gxN + gyN * gyN + gzN * gzN))
                            gxN *= invLen; gyN *= invLen; gzN *= invLen

                            let rnx = gxN * cosY - gyN * sinY
                            let rny = gxN * sinY + gyN * cosY
                            let rnz = gzN

                            let idx = sy * n + sx
                            maskScratch[idx] = true
                            let baseCol = pal[mat]
                            gb.raw[idx] = baseCol
                            gb.depth[idx] = Float(z) * 0.9 + ry * 0.65
                            gb.nx[idx] = rnx
                            gb.ny[idx] = rny
                            gb.nz[idx] = rnz

                            var c = baseCol
                            if pose.ao {
                                let topEmpty = z + 1 >= gz || grid[((z + 1) * gy + vy) * gx + vx] == empty
                                let ndotl = rnx * lightX + rny * lightY + rnz * lightZ
                                let hAo: Float = 0.85 + 0.15 * (Float(z) / Float(gz - 1))
                                if topEmpty && ndotl > 0.30 {
                                    gb.lit[idx] = 2
                                    c = mix(shade(c, 1.14), warmHiArgb, 0.10)
                                } else if ndotl > 0.44 {
                                    gb.lit[idx] = 2
                                    c = mix(shade(c, 1.09), warmHiArgb, 0.08)
                                } else if ndotl < -0.10 || hAo < 0.88 {
                                    gb.lit[idx] = 0
                                    c = shade(mix(c, coolShArgb, 0.28), 0.90)
                                } else {
                                    gb.lit[idx] = 1
                                }
                            } else {
                                gb.lit[idx] = 1
                            }
                            out[idx] = c
                            break
                        }
                    }
                }
            }
        }

        // Pass 2: t3ssel8r 边缘检测（受光彩色外描边 + 重叠深度内描边 + 机器人棱边 + 顶棱高光）
        if pose.outline {
            let isRobot = character.id == "robot"
            for sy in yMin...yMax {
                let row = sy * n
                for sx in xMin...xMax {
                    let idx = row + sx
                    if !maskScratch[idx] {
                        let nIdx: Int
                        if maskScratch[idx + n] { nIdx = idx + n }
                        else if maskScratch[idx - 1] { nIdx = idx - 1 }
                        else if maskScratch[idx + 1] { nIdx = idx + 1 }
                        else if maskScratch[idx - n] { nIdx = idx - n }
                        else { nIdx = -1 }
                        if nIdx != -1 {
                            let isTopLit = maskScratch[idx + n] && gb.lit[idx + n] == 2
                            let baseColor = gb.raw[nIdx]
                            out[idx] = isTopLit
                                ? shade(mix(baseColor, outlineArgb, 0.52), 0.72)
                                : shade(mix(baseColor, outlineArgb, 0.68), 0.56)
                        }
                        continue
                    }

                    let z0 = gb.depth[idx]
                    let nx0 = gb.nx[idx]
                    let ny0 = gb.ny[idx]
                    let nz0 = gb.nz[idx]
                    for k in 0...1 {
                        let j = k == 0 ? idx + 1 : idx + n
                        if !maskScratch[j] { continue }
                        let dz = z0 - gb.depth[j]
                        if abs(dz) > 5.0 {
                            if dz > 0 && gb.lit[idx] >= 2 {
                                out[idx] = mix(out[idx], warmHiArgb, 0.22)
                            } else if dz < 0 {
                                out[idx] = shade(mix(gb.raw[idx], outlineArgb, 0.58), 0.70)
                            }
                        } else if isRobot {
                            let dotN = nx0 * gb.nx[j] + ny0 * gb.ny[j] + nz0 * gb.nz[j]
                            if dotN < 0.22 {
                                let litEdge = (ny0 + nz0) > (gb.ny[j] + gb.nz[j])
                                if litEdge && gb.lit[idx] >= 1 {
                                    out[idx] = mix(out[idx], warmHiArgb, 0.24)
                                } else if !litEdge {
                                    out[idx] = shade(mix(gb.raw[idx], outlineArgb, 0.50), 0.76)
                                }
                            }
                        }
                    }
                    if !maskScratch[idx - n] && nz0 > 0.35 && gb.lit[idx] >= 1 {
                        out[idx] = mix(out[idx], warmHiArgb, 0.22)
                    }
                }
            }
        }

        func setPx(_ x: Int, _ y: Int, _ argb: UInt32) {
            if x >= 0 && x < n && y >= 0 && y < n { out[y * n + x] = argb }
        }
        func projX(_ wx: Float, _ wy: Float) -> Float { scx + (wx * cosY - wy * sinY) * scaleX }
        func projY(_ wx: Float, _ wy: Float, _ wz: Float) -> Float { baseY - wz * zStep + (wx * sinY + wy * cosY) * pitch * scaleX }
        func projDepth(_ wx: Float, _ wy: Float) -> Float { wx * sinY + wy * cosY }

        func drawPaw(_ side: Float, _ lift: Float) {
            let px = Int(projX(side * (7.8 - pose.pawIn), 2.2).rounded())
            let py = Int(projY(side * (7.8 - pose.pawIn), 2.2, 5.2 + lift).rounded())
            let darker = shade(mix(character.pawArgb, coolShArgb, 0.26), 0.90)
            let hi = mix(shade(character.pawArgb, 1.08), warmHiArgb, 0.22)
            let outC = shade(mix(character.pawArgb, outlineArgb, 0.68), 0.58)
            for dy in -5...5 {
                for dx in -5...5 {
                    if character.id == "robot" {
                        let edge = abs(dx) == 5 || abs(dy) == 5
                        setPx(px + dx, py + dy, edge ? outC : (dy <= -2 ? hi : (dy <= 2 ? character.pawArgb : darker)))
                    } else {
                        let dist = sqrt(Float(dx * dx + dy * dy))
                        if dist > 5.1 { continue }
                        let edge = dist > 4.1
                        setPx(px + dx, py + dy, edge ? outC : ((dy <= -2 && dx <= 2) ? hi : (dy <= 1 ? character.pawArgb : darker)))
                    }
                }
            }
        }

        let lDep = projDepth(-7.8, 2.2)
        let rDep = projDepth(7.8, 2.2)
        if lDep < 0 { drawPaw(-1, pose.pawL) }
        if rDep < 0 { drawPaw(1, pose.pawR) }

        if cosY > 0.12 {
            let ec = character.eyeArgb
            let faceWy: Float = (character.id == "dino" || character.id == "dragon") ? 7.1 : (character.id == "robot" ? 7.3 : 7.5)
            for side in [-1, 1] {
                let wx = pose.gazeX + Float(side) * 3.1
                let wz = 15.6 + pose.gazeZ
                if projDepth(wx, faceWy) < 0.8 { continue }
                let ex = Int(projX(wx, faceWy).rounded())
                let ey = Int(projY(wx, faceWy, wz).rounded())
                if pose.dizzy || pose.mood == "failed" {
                    let col = pose.dizzy ? yellowArgb : blushArgb
                    for i in -2...2 { setPx(ex + i, ey + i, col); setPx(ex + i, ey - i, col) }
                } else if pose.loveEyes {
                    setPx(ex - 2, ey - 1, heartArgb); setPx(ex - 1, ey - 2, heartArgb)
                    setPx(ex, ey - 1, heartArgb); setPx(ex + 1, ey - 2, heartArgb)
                    setPx(ex + 2, ey - 1, heartArgb)
                    for dx in -2...2 { setPx(ex + dx, ey, heartArgb) }
                    for dx in -1...1 { setPx(ex + dx, ey + 1, heartArgb) }
                    setPx(ex, ey + 2, heartArgb)
                    setPx(ex - 1, ey - 1, whiteArgb)
                } else if pose.cryEyes {
                    for dx in -2...2 { setPx(ex + dx, ey, ec); setPx(ex + dx, ey + 1, skyArgb) }
                    let dropY = ey + 2 + (Int(pose.elapsedSec * 9) % 4)
                    setPx(ex, dropY, skyArgb); setPx(ex, dropY + 1, whiteArgb)
                    setPx(ex + side, dropY, skyArgb)
                } else if pose.angryEyes {
                    for dy in -1...2 {
                        for dx in -2...2 {
                            if abs(dx) == 2 && dy == 2 { continue }
                            setPx(ex + dx, ey + dy, ec)
                        }
                    }
                    for i in 0...3 {
                        setPx(ex + side * (3 - i), ey - 3 + (i >> 1), outlineArgb)
                        setPx(ex + side * (3 - i), ey - 2 + (i >> 1), outlineArgb)
                    }
                } else if pose.blink || pose.mood == "stopped" {
                    for dx in -3...3 {
                        setPx(ex + dx, ey, ec)
                        if abs(dx) <= 2 { setPx(ex + dx, ey + 1, ec) }
                    }
                } else if pose.mood == "done" {
                    setPx(ex - 3, ey + 1, ec); setPx(ex - 2, ey, ec); setPx(ex - 1, ey - 1, ec)
                    setPx(ex, ey - 1, ec); setPx(ex + 1, ey - 1, ec); setPx(ex + 2, ey, ec); setPx(ex + 3, ey + 1, ec)
                    setPx(ex - 2, ey + 1, ec); setPx(ex - 1, ey, ec); setPx(ex + 1, ey, ec); setPx(ex + 2, ey + 1, ec)
                } else if character.screenFace {
                    if pose.mood == "working" || pose.mood == "summarizing" {
                        for dy in -1...3 {
                            for dx in -2...2 {
                                if abs(dx) == 2 && dy == -1 { continue }
                                setPx(ex + dx, ey + dy - 1, ec)
                            }
                        }
                        setPx(ex + (side == -1 ? -1 : 1), ey - 1, whiteArgb)
                        setPx(ex + (side == -1 ? -1 : 1), ey, whiteArgb)
                    } else {
                        for dy in -3...3 {
                            for dx in -2...2 {
                                if abs(dy) == 3 && abs(dx) == 2 { continue }
                                setPx(ex + dx, ey + dy, ec)
                            }
                        }
                        setPx(ex - 1, ey - 2, whiteArgb); setPx(ex, ey - 2, whiteArgb)
                        setPx(ex - 1, ey - 1, whiteArgb); setPx(ex + 1, ey + 1, whiteArgb)
                    }
                } else {
                    for dy in -2...2 {
                        for dx in -2...2 {
                            if abs(dx) == 2 && abs(dy) == 2 { continue }
                            setPx(ex + dx, ey + dy, ec)
                        }
                    }
                    setPx(ex - 1, ey - 1, whiteArgb); setPx(ex, ey - 1, whiteArgb)
                    setPx(ex - 1, ey, whiteArgb)
                    setPx(ex + 1, ey + 1, character.id == "dragon" ? yellowArgb : whiteArgb)
                }
            }
            if cosY > 0.25 {
                for side in [-1, 1] {
                    let wx = Float(side) * 5.2
                    let wy = faceWy - 0.3
                    if projDepth(wx, wy) > 1.0 {
                        let bx = Int(projX(wx, wy).rounded())
                        let by = Int(projY(wx, wy, 13.0).rounded())
                        let bCol = pose.blushBoost ? heartArgb : blushArgb
                        for dx in 0...2 { setPx(bx + side * dx - side, by, bCol) }
                        setPx(bx, by + 1, bCol)
                        if pose.blushBoost {
                            setPx(bx + side, by + 1, bCol)
                            setPx(bx - side, by + 1, bCol)
                        }
                    }
                }
            }
            if (pose.surprisedMouth || pose.mood == "done" || pose.mood == "question" || pose.mood == "wave") && cosY > 0.45 {
                let mx = Int(projX(0, faceWy + 0.5).rounded())
                let my = Int(projY(0, faceWy + 0.5, 12.1).rounded())
                if pose.surprisedMouth || pose.mood == "question" {
                    setPx(mx - 1, my, ec); setPx(mx, my, ec); setPx(mx + 1, my, ec)
                    setPx(mx - 1, my + 1, ec); setPx(mx + 1, my + 1, ec)
                    setPx(mx - 1, my + 2, ec); setPx(mx, my + 2, ec); setPx(mx + 1, my + 2, ec)
                } else {
                    setPx(mx - 2, my, ec); setPx(mx - 1, my + 1, ec); setPx(mx, my + 1, ec)
                    setPx(mx + 1, my + 1, ec); setPx(mx + 2, my, ec)
                }
            }
        }

        if lDep >= 0 { drawPaw(-1, pose.pawL) }
        if rDep >= 0 { drawPaw(1, pose.pawR) }

        if pose.laptop {
            let lx0 = 35, ly0 = 71, lw = 26, lh = 13
            for y in ly0..<(ly0 + lh) {
                for x in lx0..<(lx0 + lw) {
                    if (x == lx0 || x == lx0 + lw - 1) && (y == ly0 || y == ly0 + lh - 1) { continue }
                    let edge = x == lx0 || x == lx0 + lw - 1 || y == ly0 || y == ly0 + lh - 1
                    let col: UInt32
                    if edge { col = outlineArgb }
                    else if y == ly0 + 1 { col = mix(character.bodyHiArgb, warmHiArgb, 0.25) }
                    else if y == ly0 + lh - 2 { col = codeDimArgb }
                    else { col = screenBgArgb }
                    out[y * n + x] = col
                }
            }
            let pulse = max(0, Int(pose.elapsedSec * 7.0 * pose.codeSpeed)) % 3
            for row in 0...2 {
                let w = 9 + ((row + pulse) % 7)
                let col = row == pulse ? character.eyeArgb : codeDimArgb
                for dx in 0..<w {
                    out[(ly0 + 3 + row * 3) * n + (lx0 + 4 + dx)] = col
                    out[(ly0 + 4 + row * 3) * n + (lx0 + 4 + dx)] = col
                }
            }
        }

        if pose.burstProgress >= 0.01 && pose.burstProgress <= 0.99 {
            let p = pose.burstProgress
            let easeOut = 1 - (1 - p) * (1 - p)
            if pose.dizzy {
                for i in 0...2 {
                    let ang = p * 10 + Float(i) * (2 * Float.pi / 3)
                    let sx = Int((48 + cos(ang) * 24).rounded())
                    let sy = Int((19 + sin(ang) * 6.5).rounded())
                    blitFx(&out, n, i == 0 ? "star" : "mini_star", sx, sy, scale: 2)
                }
            } else if pose.burstKind == "send" {
                if let sprite = badgeSprites["send"] {
                    let sx = Int((54 + easeOut * 24).rounded())
                    let sy = Int((36 - easeOut * 22).rounded())
                    blitScaled(&out, n, sprite, sx, sy, scale: 2)
                }
            } else {
                let mainY = Int((30 - easeOut * 18 + p * p * 6).rounded())
                let mainX = Int((48 + sin(p * 6) * 3.8).rounded())
                if p < 0.88 { blitFx(&out, n, pose.burstKind, mainX, mainY, scale: 2) }
                let spread = easeOut * 28
                let drop = p * p * 13
                let angles: [Float] = [-2.5, -1.9, -1.2, -0.6, 0.2, 2.9]
                for (i, ang) in angles.enumerated() {
                    if p > 0.78 && i % 2 == 0 { continue }
                    let px = Int((48 + cos(ang) * spread).rounded())
                    let py = Int((42 + sin(ang) * spread + drop).rounded())
                    if i % 3 == 0 && p < 0.65 {
                        blitFx(&out, n, "mini_star", px, py, scale: 2)
                    } else if px >= 2 && px < n - 2 && py >= 2 && py < n - 2 {
                        let dotCol: UInt32 = i % 3 == 0 ? yellowArgb : (i % 3 == 1 ? heartArgb : mintArgb)
                        setPx(px, py, dotCol); setPx(px + 1, py, dotCol)
                        setPx(px, py + 1, dotCol); setPx(px + 1, py + 1, dotCol)
                    }
                }
            }
        }

        if let key = pose.fxMark {
            let fx: Int
            let fy: Int
            switch key {
            case "snack", "book":
                fx = Int((48 + sin(pose.elapsedSec * 6) * 1.5).rounded())
                fy = 70
            case "cup":
                fx = 60
                fy = Int((62 + sin(pose.elapsedSec * 2.2) * 2.8).rounded())
            case "magnifier":
                fx = Int((48 + sin(pose.elapsedSec * 3.8) * 18).rounded())
                fy = 56
            case "crown":
                fx = 48
                fy = Int((16 + sin(pose.elapsedSec * 4.0) * 1.6).rounded())
            case "confetti":
                fx = 48
                fy = Int((18 + sin(pose.elapsedSec * 5.0) * 3.0).rounded())
            default:
                fx = 78
                fy = Int((16 + sin(pose.elapsedSec * 5.2) * 3.0).rounded())
            }
            blitFx(&out, n, key, fx, fy, scale: 2)
        }

        if let key = pose.badge, let sprite = badgeSprites[key] {
            let fy = Int((18 + sin(pose.elapsedSec * 4.8) * 2.1).rounded())
            blitScaled(&out, n, sprite, 77, fy, scale: 2)
        }
    }
}
