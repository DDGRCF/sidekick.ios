import XCTest

final class WorkspaceTests: XCTestCase {
    @MainActor
    func testDraftSurvivesRelaunch() {
        let app = XCUIApplication()
        app.launch()
        let row = app.descendants(matching: .any)["layout"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 12))
        capture("Workspace")
        row.tap()
        let draft = app.descendants(matching: .any)["draft"].firstMatch
        XCTAssertTrue(draft.waitForExistence(timeout: 6))
        capture("Conversation")
        let copy = app.buttons["copyCode"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        copy.tap()
        XCTAssertEqual(copy.label, "已复制")
        draft.tap()
        draft.typeText("hello")
        app.terminate()
        app.launch()
        if !draft.waitForExistence(timeout: 3) {
            row.tap()
        }
        XCTAssertTrue(draft.waitForExistence(timeout: 6))
        XCTAssertEqual(draft.value as? String, "hello")
    }

    @MainActor
    private func capture(_ name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
