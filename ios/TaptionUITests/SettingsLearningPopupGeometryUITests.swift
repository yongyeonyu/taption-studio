import XCTest

/// BUG-004: Settings and the Learning tab it hosts share one primary-popup
/// layout. Opens Settings, records the panel frame on the first category and on
/// AI → Learning, scrolls Learning to its last card and records whether it is
/// reachable, then closes without saving. Read only: no setting is changed.
final class SettingsLearningPopupGeometryUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    @MainActor
    func testSettingsAndLearningShareThePanelGeometry() throws {
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.suppressRestoredCaptionQueuePreviewForUITests()
        app.launch()
        defer { app.terminate() }

        let settingsButton = app.buttons["button.settings"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 45), "Settings button not found")
        settingsButton.tap()
        let panel = app.descendants(matching: .any).matching(identifier: "panel.settings").firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 10), "Settings panel did not open")
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        let settingsFrame = panel.frame
        attach("settings", app)

        let aiCategory = app.buttons["button.settings.category.ai"]
        XCTAssertTrue(aiCategory.waitForExistence(timeout: 5), "AI category not found")
        aiCategory.tap()
        let learningTab = app.buttons["button.settings.ai.tab.subtitleLearning"]
        XCTAssertTrue(learningTab.waitForExistence(timeout: 5), "Learning tab not found")
        learningTab.tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        let learningFrame = panel.frame
        attach("learning-top", app)

        let lastCard = app.descendants(matching: .any).matching(identifier: "card.subtitle_learning.proposal").firstMatch
        var swipes = 0
        while !(lastCard.exists && lastCard.isHittable), swipes < 8 {
            panel.swipeUp()
            swipes += 1
        }
        attach("learning-bottom", app)
        let window = app.windows.firstMatch.frame
        let reachable = lastCard.exists && lastCard.isHittable
        let lastBottom = lastCard.exists ? lastCard.frame.maxY : -1
        print("[bug004] window=\(window) settings_panel=\(settingsFrame) learning_panel=\(learningFrame) last_card_reachable=\(reachable) last_card_maxY=\(lastBottom) swipes=\(swipes)")
        XCTAssertEqual(settingsFrame, learningFrame, "Settings and Learning panels differ")
        XCTAssertTrue(reachable, "Learning's last card was not reachable by scrolling")
        XCTAssertLessThanOrEqual(lastBottom, panel.frame.maxY + 0.5, "Learning's last card ends below the panel")

        let close = app.buttons["button.settings.close"]
        if close.exists { close.tap() }
    }

    private func attach(_ name: String, _ app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "bug004-\(name)"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
