import XCTest

@MainActor
final class WordTrailUITests: XCTestCase {
    private func boot(reset: Bool = true) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-mode", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        if reset { app.launchArguments.append("-reset-test-book") }
        app.launch()
        XCTAssertTrue(app.buttons["reveal"].waitForExistence(timeout: 12))
        return app
    }

    private func tap(_ button: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(button.waitForExistence(timeout: 6), button.debugDescription)
        for _ in 0..<5 where !button.isHittable { app.swipeUp() }
        XCTAssertTrue(button.isHittable, button.debugDescription)
        button.tap()
    }

    private func waitForWord(_ term: String, in app: XCUIApplication) -> Bool {
        let query = NSPredicate(format: "identifier == %@ AND label == %@", "headword", term)
        return app.staticTexts.matching(query).firstMatch.waitForExistence(timeout: 6)
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testLearnAndRelaunch() {
        let app = boot()
        XCTAssertEqual(app.staticTexts["headword"].label, "sustainable")
        capture("01 新词正面")
        tap(app.buttons["saveWord"], in: app)
        tap(app.buttons["reveal"], in: app)
        XCTAssertTrue(app.staticTexts["definition"].waitForExistence(timeout: 5))
        capture("02 释义与例句")
        tap(app.buttons["rate2"], in: app)
        XCTAssertTrue(waitForWord("habitat", in: app))
        app.terminate()
        let reopened = boot(reset: false)
        XCTAssertEqual(reopened.staticTexts["headword"].label, "habitat")
        reopened.tabBars.buttons["词库"].tap()
        reopened.segmentedControls.buttons["收藏"].tap()
        XCTAssertTrue(reopened.buttons["word-sustainable"].waitForExistence(timeout: 5))
        XCTAssertFalse(reopened.buttons["word-habitat"].exists)
    }

    func testClozeAndEarlyReview() {
        let app = boot()
        tap(app.buttons["reveal"], in: app)
        tap(app.buttons["rate0"], in: app)
        app.tabBars.buttons["复习"].tap()
        tap(app.buttons["reviewAll"], in: app)
        let input = app.textFields["spelling"]
        XCTAssertTrue(input.waitForExistence(timeout: 6))
        capture("03 语境填空")
        input.tap()
        input.typeText("sustainable\n")
        if !app.staticTexts["spellingResult"].waitForExistence(timeout: 2) {
            tap(app.buttons["reveal"], in: app)
        }
        XCTAssertTrue(app.staticTexts["spellingResult"].label.contains("正确"))
        tap(app.buttons["rate1"], in: app)
        XCTAssertTrue(app.staticTexts["roundComplete"].waitForExistence(timeout: 6))
        capture("04 复习小结")
    }

    func testReadingExtractionAndSelection() {
        let app = boot()
        app.tabBars.buttons["阅读摘词"].tap()
        tap(app.buttons["readExample"], in: app)
        tap(app.buttons["match-urban"], in: app)
        capture("05 选择词条")
        tap(app.buttons["collect"], in: app)
        XCTAssertTrue(waitForWord("biodiversity", in: app))
        tap(app.buttons["closeRound"], in: app)
        app.tabBars.buttons["词库"].tap()
        app.segmentedControls.buttons["摘词"].tap()
        XCTAssertTrue(app.buttons["word-habitat"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["word-urban"].exists)
    }

    func testSelectTopicAndNoAutoGrade() {
        let app = boot()
        tap(app.buttons["topic"], in: app)
        tap(app.buttons["图表写作"], in: app)
        XCTAssertTrue(waitForWord("proportion", in: app))
        tap(app.buttons["reveal"], in: app)
        app.terminate()
        let reopened = boot(reset: false)
        XCTAssertEqual(reopened.staticTexts["headword"].label, "proportion")
    }
}
