import XCTest

/// The sample opens in the real editor and the tutorial moves on only after the asked action.
final class HelpPracticeUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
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
    func testAStepPassesOnlyForTheAskedGesture() throws {
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["AISS_FORCE_HELP_SCREEN"] = "1"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.suppressRestoredCaptionQueuePreviewForUITests()
        app.launch()
        defer { app.terminate() }
        let tab = element("button.help.home.tab.touchpad", in: app)
        XCTAssertTrue(tab.waitForExistence(timeout: 30), "touch widget tab missing")
        tab.tap()
        let start = element("button.help.home.action.help.practice.start", in: app)
        XCTAssertTrue(start.waitForExistence(timeout: 5), "practice entry missing")
        attach("practice-entry", app)
        start.tap()

        let progress = element("label.help.practice.progress", in: app)
        XCTAssertTrue(progress.waitForExistence(timeout: 30), "coach card missing")
        RunLoop.current.run(until: Date().addingTimeInterval(3))
        attach("practice-step-1", app)
        let stepOne = progress.label

        // XCUITest's drag starts late, so the touch widget reads it as slow search.
        let window = app.windows.firstMatch.frame
        let y = window.maxY * 0.8
        let root = app.coordinate(withNormalizedOffset: .zero)
        func drag() {
            root.withOffset(CGVector(dx: window.width * 0.6, dy: y))
                .press(forDuration: 0.3, thenDragTo: root.withOffset(CGVector(dx: window.width * 0.2, dy: y)))
        }

        // Wrong gesture for step 1: it moves the playhead but does not pass.
        drag()
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))
        attach("practice-wrong-gesture", app)
        XCTAssertEqual(progress.label, stepOne, "a slow search must not pass the plain drag step")
        XCTAssertTrue(element("label.help.practice.feedback", in: app).exists, "no feedback for the wrong gesture")

        // Skip takes its own tap over the editor.
        element("button.help.practice.skip", in: app).tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        let stepTwo = progress.label
        XCTAssertNotEqual(stepTwo, stepOne, "Skip did not advance")

        // The same drag is right for step 2.
        drag()
        // XCUITest returns late from a drag, so the short praise may already have passed;
        // the step moving on is what proves the check.
        let moved = NSPredicate(format: "label != %@", stepTwo)
        wait(for: [expectation(for: moved, evaluatedWith: progress)], timeout: 5)
        attach("practice-step-3", app)

        element("button.help.practice.end", in: app).tap()
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))
        XCTAssertFalse(progress.exists, "the card stayed after Finish")
        attach("practice-ended", app)
    }
}
