import XCTest

/// "I'll try it" on a gesture page: the example plays first, the button hands the stage
/// to real touches, and a drag on the real trackpad is recognised. Opens Help only.
final class HelpTryItUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(page: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["AISS_FORCE_HELP_SCREEN"] = "1"
        app.launchEnvironment["AISS_ENABLE_KEYBOARD_HIDE_DEBUG"] = "1"
        app.launchEnvironment["AISS_HELP_FOCUSED_PAGE"] = page
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.suppressRestoredCaptionQueuePreviewForUITests()
        app.launch()
        XCUIDevice.shared.orientation = .portrait
        return app
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func attach(_ name: String, _ app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor
    func testAnExamplePlaysFirstThenTheStageTakesRealTouchesAndGoesBack() throws {
        let app = launch(page: "help-touch-widget-slide-1")
        defer { app.terminate() }
        let toggle = element("button.help.gesture.try_it", in: app)
        XCTAssertTrue(toggle.waitForExistence(timeout: 30), "try-it button missing")
        XCTAssertTrue(element("button.help.gesture.play", in: app).exists, "the example controls should show first")
        attach("try-it-example", app)

        toggle.tap()
        let result = element("label.help.practice.result", in: app)
        XCTAssertTrue(result.waitForExistence(timeout: 5), "try-it result label missing")
        XCTAssertFalse(element("button.help.gesture.play", in: app).exists, "the example controls stay hidden while trying")
        attach("try-it-idle", app)
        let idle = result.label

        let frame = toggle.frame
        let window = app.coordinate(withNormalizedOffset: .zero)
        let from = window.withOffset(CGVector(dx: frame.midX - frame.width * 0.2, dy: frame.minY - 50))
        let to = window.withOffset(CGVector(dx: frame.midX + frame.width * 0.2, dy: frame.minY - 50))
        from.press(forDuration: 0.02, thenDragTo: to)
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        attach("try-it-after-drag", app)
        XCTAssertNotEqual(result.label, idle, "the drag was not recognised")
        print("[try-it] result=\(result.label)")

        let stage = element("stage.help.try_it", in: app)
        XCTAssertTrue(stage.waitForExistence(timeout: 2), "try-it stage missing")
        let afterDrag = result.label
        stage.twoFingerTap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        attach("try-it-after-two-finger-tap", app)
        print("[try-it] two_finger=\(result.label)")
        XCTAssertNotEqual(result.label, afterDrag, "the two-finger tap was not seen")
        stage.pinch(withScale: 1.6, velocity: 2)
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        attach("try-it-after-pinch", app)
        print("[try-it] pinch=\(result.label)")

        toggle.tap()
        XCTAssertTrue(element("button.help.gesture.play", in: app).waitForExistence(timeout: 5), "the example did not come back")
        attach("try-it-example-again", app)
    }

    /// A page of the second chapter reaches the same mode.
    @MainActor
    func testASegmentPageOffersTheSameMode() throws {
        let app = launch(page: "guide-04-01-select")
        defer { app.terminate() }
        let toggle = element("button.help.gesture.try_it", in: app)
        XCTAssertTrue(toggle.waitForExistence(timeout: 30), "try-it button missing on a segment page")
        toggle.tap()
        XCTAssertTrue(element("label.help.practice.result", in: app).waitForExistence(timeout: 5))
        attach("try-it-segment", app)
    }
}
