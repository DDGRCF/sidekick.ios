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
}
