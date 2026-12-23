import XCTest

final class WorkspaceTests: XCTestCase {
    @MainActor
    private func chineseApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        return app
    }

    @MainActor
    func testTerminalTabs() {
        let app = chineseApp()
        app.launchArguments += ["-test-remote-chat", "-test-terminal"]
        app.launch()
        let row = app.descendants(matching: .any)["open-live/term"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.buttons["terminalKeyboard"].waitForExistence(timeout: 5))
        app.buttons["terminalLarger"].tap()
        app.buttons["newTerminal"].tap()
        let created = app.buttons["terminalTab-newterm"]
        XCTAssertTrue(created.waitForExistence(timeout: 5))
        XCTAssertTrue(created.isSelected)
        let original = app.buttons["terminalTab-term"]
        original.tap()
        XCTAssertTrue(original.wait(for: \.isSelected, toEqual: true, timeout: 5))
    }

    @MainActor
    func testDesktopRequiresExplicitMode() {
        let app = chineseApp()
        app.launchArguments.append("-test-remote-chat")
        app.launch()
        let row = app.descendants(matching: .any)["open-live/fixture"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        row.tap()
        XCTAssertTrue(app.buttons["pendingRequest"].firstMatch.waitForExistence(timeout: 12))
        app.buttons["chatMenu"].firstMatch.tap()
        app.buttons["openDesktop"].firstMatch.tap()
        XCTAssertTrue(app.buttons["desktopViewOnly"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["desktopInteract"].exists)
        app.buttons["desktopClose"].tap()
        XCTAssertTrue(app.buttons["pendingRequest"].firstMatch.waitForExistence(timeout: 6))
    }

    @MainActor
    func testWorkspaceInspector() throws {
        let app = chineseApp()
        app.launchArguments.append("-test-remote-chat")
        app.launch()
        let row = app.descendants(matching: .any)["open-live/fixture"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        row.tap()
        XCTAssertTrue(app.buttons["pendingRequest"].firstMatch.waitForExistence(timeout: 12))
        try XCTSkipIf(app.frame.width < 768, "检查器快捷入口只在宽屏显示")
        let inspect = app.buttons["workspaceInspector"].firstMatch
        XCTAssertTrue(inspect.waitForExistence(timeout: 8))
        inspect.tap()
        let file = app.buttons["changedFile-Conversation.swift"].firstMatch
        XCTAssertTrue(file.waitForExistence(timeout: 10))
        capture("WorkspaceInspector")
        file.tap()
        let draft = app.descendants(matching: .any)["remoteDraft"].firstMatch
        XCTAssertTrue(draft.waitForExistence(timeout: 5))
        XCTAssertTrue((draft.value as? String)?.contains("@Conversation.swift") == true)
    }

    @MainActor
    func testConversationAttachments() {
        let app = chineseApp()
        app.launchArguments.append("-test-remote-chat")
        app.launch()
        let row = app.descendants(matching: .any)["open-live/fixture"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        row.tap()
        XCTAssertTrue(app.buttons["inlinePreview"].firstMatch.waitForExistence(timeout: 15))
        app.buttons["chatMenu"].firstMatch.tap()
        app.buttons["openTransfers"].firstMatch.tap()
        let file = app.buttons["attachment-layout"].firstMatch
        XCTAssertTrue(file.waitForExistence(timeout: 6))
        let batch = app.buttons["batchDownload"].firstMatch
        XCTAssertTrue(batch.waitForExistence(timeout: 5))
        let search = app.textFields["transferSearch"].firstMatch
        search.tap()
        search.typeText("missing")
        XCTAssertTrue(file.waitForNonExistence(timeout: 5))
        XCTAssertTrue(batch.waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testArchiveAndRestore() {
        let app = chineseApp()
        openDemo(app)
        let row = app.descendants(matching: .any)["recovery"].firstMatch
        let scope = app.buttons["archiveScope"].firstMatch
        let action = app.descendants(matching: .any)["archive-recovery"].firstMatch
        for _ in 0..<2 {
            XCTAssertTrue(row.waitForExistence(timeout: 12))
            row.press(forDuration: 1)
            XCTAssertTrue(action.waitForExistence(timeout: 5))
            action.tap()
            XCTAssertTrue(row.waitForNonExistence(timeout: 5))
            scope.tap()
        }
        XCTAssertTrue(row.waitForExistence(timeout: 6))
    }

    @MainActor
    func testDraftSurvivesRelaunch() {
        let app = chineseApp()
        openDemo(app)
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
        openDemo(app)
        if !draft.waitForExistence(timeout: 3) {
            row.tap()
        }
        XCTAssertTrue(draft.waitForExistence(timeout: 6))
        XCTAssertEqual(draft.value as? String, "hello")
        let quote = app.buttons["quote-layout.prompt"]
        XCTAssertTrue(quote.waitForExistence(timeout: 8))
        quote.tap()
        let remove = app.buttons["removeQuote"]
        XCTAssertTrue(remove.waitForExistence(timeout: 8))
        remove.tap()
        XCTAssertEqual(draft.value as? String, "hello")
    }

    @MainActor
    func testHistoryGroupsAndSharedTitle() {
        let app = chineseApp()
        app.launchArguments.append("-test-remote-chat")
        app.launch()
        let history = app.buttons["sessionScope-1"].firstMatch
        XCTAssertTrue(history.waitForExistence(timeout: 15))
        history.tap()
        let main = app.buttons["open-history/Codex/thread"].firstMatch
        let branch = app.buttons["open-history/Codex/branch"].firstMatch
        let child = app.buttons["open-history/Codex/sub"].firstMatch
        let related = app.buttons["related-history/Codex/thread"].firstMatch
        XCTAssertTrue(main.waitForExistence(timeout: 12))
        XCTAssertTrue(related.waitForExistence(timeout: 8))
        XCTAssertFalse(branch.exists)
        XCTAssertFalse(child.exists)
        XCTAssertFalse(main.frame.intersects(related.frame))
        main.press(forDuration: 1)
        let summarize = app.buttons["historySummary"].firstMatch
        XCTAssertTrue(summarize.waitForExistence(timeout: 8))
        summarize.tap()
        XCTAssertTrue(app.staticTexts["summaryTitle"].firstMatch.waitForExistence(timeout: 15))
        app.buttons["closeSummary"].firstMatch.tap()
        let title = NSPredicate(format: "label CONTAINS %@", "iPad 分屏")
        XCTAssertTrue(app.buttons.matching(identifier: "open-history/Codex/thread").matching(title)
            .firstMatch.waitForExistence(timeout: 10))
        capture("History")
        related.tap()
        XCTAssertTrue(branch.waitForExistence(timeout: 8))
        XCTAssertTrue(child.waitForExistence(timeout: 8))
        capture("RelatedSessions")
        child.tap()
        XCTAssertTrue(app.buttons["conversationSummary"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["remoteSend"].exists)
    }

    @MainActor
    func testRemoteChatApproval() {
        let app = chineseApp()
        app.launchArguments.append("-test-remote-chat")
        app.launch()
        let row = app.descendants(matching: .any)["open-live/fixture"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        row.tap()
        let request = app.buttons["pendingRequest"].firstMatch
        XCTAssertTrue(request.waitForExistence(timeout: 12))
        XCTAssertTrue(app.buttons["remoteSend"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["inlinePreview"].firstMatch.waitForExistence(timeout: 15))
        let jump = app.buttons["jumpToLatest"].firstMatch
        if jump.exists {
            XCTAssertLessThanOrEqual(jump.frame.maxY, request.frame.minY)
            XCTAssertFalse(jump.frame.intersects(app.buttons["remoteSend"].firstMatch.frame))
        }
        let deny = app.buttons["approval-deny"].firstMatch
        let input = app.descendants(matching: .any)["remoteDraft"].firstMatch
        XCTAssertTrue(deny.waitForExistence(timeout: 10))
        XCTAssertTrue(input.waitForExistence(timeout: 8))
        XCTAssertLessThanOrEqual(deny.frame.maxY, input.frame.minY)
        XCTAssertTrue(deny.isHittable)
        capture("Approval")
        let expand = app.buttons["expandApprovalCommand"].firstMatch
        XCTAssertTrue(expand.waitForExistence(timeout: 5))
        expand.tap()
        let closePreview = app.buttons["closeApprovalCommand"].firstMatch
        XCTAssertTrue(closePreview.waitForExistence(timeout: 5))
        closePreview.tap()
        XCTAssertTrue(closePreview.waitForNonExistence(timeout: 5))
        XCTAssertTrue(deny.exists)
        request.tap()
        XCTAssertTrue(deny.waitForNonExistence(timeout: 8))
        capture("RemoteChat")
        request.tap()
        XCTAssertTrue(deny.waitForExistence(timeout: 10))
        deny.tap()
        XCTAssertTrue(request.waitForNonExistence(timeout: 15))
        let overview = app.buttons["conversationSummary"].firstMatch
        XCTAssertTrue(overview.waitForExistence(timeout: 10))
        overview.tap()
        let summary = app.staticTexts["summaryTitle"].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 20))
        capture("LocalSummary")
        let copySummary = app.buttons["copySummary"].firstMatch
        XCTAssertTrue(copySummary.waitForExistence(timeout: 8))
        copySummary.tap()
        XCTAssertEqual(copySummary.label, "已复制")
        app.buttons["closeSummary"].firstMatch.tap()
        if row.isHittable { XCTAssertTrue(row.label.contains("iPad 分屏")) }
    }

    @MainActor
    func testModelAndReasoning() {
        let app = chineseApp()
        app.launchArguments.append("-test-remote-chat")
        app.launch()
        let row = app.descendants(matching: .any)["open-live/fixture"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        row.tap()
        let deny = app.buttons["approval-deny"].firstMatch
        XCTAssertTrue(deny.waitForExistence(timeout: 12))
        deny.tap()
        XCTAssertTrue(deny.waitForNonExistence(timeout: 15))
        let input = app.descendants(matching: .any)["remoteDraft"].firstMatch
        let model = app.buttons["modelSettings"].firstMatch
        let send = app.buttons["remoteSend"].firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: 10))
        XCTAssertFalse(model.exists)
        XCTAssertEqual(input.frame.midY, send.frame.midY, accuracy: 3)
        input.tap()
        XCTAssertTrue(model.waitForExistence(timeout: 12))
        input.typeText("保留草稿")
        XCTAssertLessThanOrEqual(input.frame.maxY, send.frame.minY + 1)
        XCTAssertEqual(model.frame.midY, send.frame.midY, accuracy: 3)
        XCTAssertEqual(model.frame.width, 48, accuracy: 1)
        XCTAssertLessThanOrEqual(model.frame.maxX, send.frame.minX)
        XCTAssertTrue((model.value as? String)?.contains("18%") == true)
        capture("ModelBar")
        model.tap()
        let picker = app.buttons["modelPicker"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 15))
        let slider = app.descendants(matching: .any)["reasoningSlider"].firstMatch
        XCTAssertTrue(slider.waitForExistence(timeout: 12))
        capture("ModelSettings")
        let low = app.buttons["reasoning-low"].firstMatch
        XCTAssertTrue(low.waitForExistence(timeout: 10))
        low.tap()
        let light = NSPredicate(format: "value == %@", "轻量")
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "reasoningSlider")
            .matching(light).firstMatch.waitForExistence(timeout: 10))
        picker.tap()
        let filter = app.textFields["modelSearch"].firstMatch
        XCTAssertTrue(filter.waitForExistence(timeout: 8))
        filter.tap()
        filter.typeText("fast")
        XCTAssertTrue(app.buttons["model-standard"].firstMatch.waitForNonExistence(timeout: 8))
        let fast = app.buttons["model-fast"].firstMatch
        XCTAssertTrue(fast.waitForExistence(timeout: 12))
        fast.tap()
        XCTAssertTrue(slider.waitForExistence(timeout: 12))
        let origin = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: 0.50))
        let end = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: 0.50))
        origin.press(forDuration: 0.2, thenDragTo: end)
        let deep = NSPredicate(format: "value == %@", "深入")
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "reasoningSlider")
            .matching(deep).firstMatch.waitForExistence(timeout: 10))
        capture("HighReasoning")
        let close = app.buttons["closeTools"].firstMatch
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 15))
        XCTAssertTrue(model.waitForExistence(timeout: 12))
        let label = model.label
        XCTAssertTrue(label.contains("快速模型") && label.contains("深入"), label)
        XCTAssertTrue((model.value as? String)?.contains("62%") == true)
    }

    @MainActor
    private func openDemo(_ app: XCUIApplication) {
        app.launch()
        let demo = app.buttons["openDemo"]
        XCTAssertTrue(demo.waitForExistence(timeout: 12))
        demo.tap()
    }

    @MainActor
    func testRejectsInsecureRelay() {
        let app = chineseApp()
        app.launchArguments.append("-test-invalid-origin")
        app.launch()
        let address = app.textFields["relayAddress"]
        XCTAssertTrue(address.waitForExistence(timeout: 12))
        capture("Login")
        XCTAssertEqual(address.value as? String, "http://relay.invalid")
        app.buttons["githubLogin"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["loginError"].firstMatch
            .waitForExistence(timeout: 6))
    }

    @MainActor
    private func capture(_ name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
