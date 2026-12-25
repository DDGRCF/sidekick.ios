import XCTest
@testable import BotMotion

final class BotMotionTests: XCTestCase {
    func testClipsAndLayers() {
        let book = MotionBook.shared
        XCTAssertEqual(book.actions.count, 12)
        XCTAssertEqual(book.action("starting"), "dispatch")
        XCTAssertEqual(book.action("finished"), "done")
        XCTAssertEqual(book.action("unknown"), "still")
        XCTAssertEqual(book.actions.count + 1, book.clips.count)
        for rows in book.sprites.values {
            for line in rows {
                XCTAssertEqual(line.count, rows.first?.count)
                for pixel in line where pixel != "." { XCTAssertNotNil(book.palette[String(pixel)]) }
            }
        }
        for phase in book.actions {
            for ms in stride(from: 0, through: 4400, by: 40) {
                let frame = book.sample(phase, elapsedMs: ms)
                XCTAssertTrue((0...2).contains(frame.pose) && abs(frame.angle) <= 10)
                if let badge = frame.badge { XCTAssertNotNil(book.sprites[badge]) }
                for l in frame.layers {
                    guard let sprite = book.sprites[l.sprite] else { XCTFail(l.sprite); return }
                    XCTAssertTrue(l.x >= 0 && l.x + (sprite.first?.count ?? 0) <= 32)
                    XCTAssertTrue(l.y >= 0 && l.y + sprite.count <= 32)
                }
            }
            let frozen = book.sample(phase, elapsedMs: 0, reduced: true)
            XCTAssertTrue(frozen.finished)
            XCTAssertEqual(frozen, book.sample(phase, elapsedMs: .max, reduced: true))
        }
        XCTAssertEqual(book.sample("working", elapsedMs: 0), book.sample("working", elapsedMs: 2160))
        XCTAssertEqual(book.sample("idle", elapsedMs: 3060).pose, 1)
        XCTAssertEqual(book.sample("thinking", elapsedMs: 1250).pose, 2)
        XCTAssertEqual(book.sample("approval", elapsedMs: 0).pose, 0)
        XCTAssertTrue(book.sample("approval", elapsedMs: 900).finished)
        XCTAssertEqual(book.sample("done", elapsedMs: 0).pose, 1)
        XCTAssertEqual(book.sample("starting", elapsedMs: 310), book.sample("dispatch", elapsedMs: 310))
        XCTAssertEqual(book.sample("unknown", elapsedMs: 10), book.sample("still", elapsedMs: 0))
    }

    func testPixelStackRenders9SpeciesAnd40Actions() {
        XCTAssertEqual(PixelStack.resolution, 96)
        XCTAssertEqual(PixelStack.characters.count, 9)
        XCTAssertEqual(PixelStack.actions.count, 40)
        XCTAssertEqual(PixelStack.defaultSlot(for: "pi"), 5)
        XCTAssertEqual(PixelStack.defaultSlot(for: "codex"), 4)
        XCTAssertEqual(PixelStack.defaultSlot(for: "claude"), 3)
        XCTAssertEqual(PixelStack.defaultSlot(for: "agy"), 1)
        var out = Array(repeating: UInt32(0), count: PixelStack.resolution * PixelStack.resolution)
        var mask = Array(repeating: false, count: PixelStack.resolution * PixelStack.resolution)
        for ch in PixelStack.characters {
            for angle: Float in [0, 0.78, 1.92, 3.14] {
                PixelStack.render(character: ch, pose: StackPose(yaw: angle, mood: "idle"), out: &out, maskScratch: &mask)
                XCTAssertGreaterThan(out.filter { $0 != 0 }.count, 1200)
            }
        }
        for act in PixelStack.actions {
            XCTAssertEqual(PixelStack.resolveAction(act), act)
            let p = PixelStack.pose(act, elapsedMs: 450)
            PixelStack.render(character: PixelStack.character(slot: 0), pose: p, out: &out, maskScratch: &mask)
            XCTAssertGreaterThan(out.filter { $0 != 0 }.count, 1100, "\(act) rendered too few pixels")
        }
        XCTAssertEqual(PixelStack.pose("angry", elapsedMs: 200).fxMark, "anger")
        XCTAssertTrue(PixelStack.pose("angry", elapsedMs: 200).angryEyes)
        XCTAssertTrue(PixelStack.pose("cry", elapsedMs: 200).cryEyes)
        XCTAssertTrue(PixelStack.pose("love", elapsedMs: 200).loveEyes)
        XCTAssertEqual(PixelStack.pose("coffee", elapsedMs: 200).fxMark, "cup")
        XCTAssertEqual(PixelStack.pose("celebrate", elapsedMs: 200).fxMark, "confetti")
    }
}
