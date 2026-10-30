import XCTest

/// HLPTW1029A: runs the core editing tour over the example project with its
/// reference subtitles (start state `start-ch2`), so the subtitle steps spotlight
/// real subtitle segments. Walks all 17 steps with Next, checks the progress
/// label, and attaches a screenshot of each step. Opens no file picker.
///
/// The tour auto-shows once per app version; the launch argument below resets
/// that marker so the tour appears even on a device that already saw it.
final class HelpCoreTutorialSubtitleUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    @MainActor
    func testCoreTourWithReferenceSubtitles() throws {
        let app = XCUIApplication()
        let env = ProcessInfo.processInfo.environment
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = env["HELP_CAPTURE_SURFACE"] ?? "release"
        app.launchEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] = "premium"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "0"
        app.launchEnvironment["AISS_ENABLE_KEYBOARD_HIDE_DEBUG"] = "1"
        app.launchEnvironment["TAPTION_HELP_SHOT"] = "guide-capture"
        app.launchEnvironment["AISS_HELP_START_STATE"] = "start-ch2"
        app.launchEnvironment["AISS_HELP_START_STATE_BUILD"] = "0"
        app.launchArguments.append(contentsOf: [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-help.coreTutorial.seenVersion", "0"
        ])
        app.launch()
        app.setValue(false, forKey: "idleAnimationWaitEnabled")
        defer { app.terminate() }

        let session = HelpCaptureSession(app: app, test: self)
        XCTAssertTrue(session.waitReady(timeout: 90), "start-ch2 never became ready")

        let panel = app.descendants(matching: .any).matching(identifier: "panel.help.tutorial.core").firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 20), "core tour did not auto-show")

        let total = 17
        for step in 1...total {
            // The spotlight and arrow fade in after the card moves; wait for them before capturing.
            RunLoop.current.run(until: Date().addingTimeInterval(2.5))
            let progress = app.descendants(matching: .any)
                .matching(identifier: "label.help.tutorial.core.progress").firstMatch
            XCTAssertTrue(progress.waitForExistence(timeout: 10), "progress label missing at step \(step)")
            XCTAssertEqual(progress.label, "Step \(step) of \(total)", "wrong progress at step \(step)")

            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = String(format: "core-tour-subtitles-%02d", step)
            shot.lifetime = .keepAlways
            add(shot)

            if step == total { break }
            let next = app.descendants(matching: .any)
                .matching(identifier: "button.help.tutorial.core.next").firstMatch
            XCTAssertTrue(next.waitForExistence(timeout: 10), "Next missing at step \(step)")
            next.tap()
        }

        let finish = app.descendants(matching: .any)
            .matching(identifier: "button.help.tutorial.core.finish").firstMatch
        XCTAssertTrue(finish.waitForExistence(timeout: 10), "Finish missing on the last step")
        finish.tap()
        XCTAssertTrue(panel.waitForNonExistence(timeout: 10), "tour did not close after Finish")
    }
}
