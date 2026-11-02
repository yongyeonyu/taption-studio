import XCTest

/// HLPTW1029A: runs the core editing tour over the example project with its
/// reference subtitles (start state `start-ch2`), so the subtitle steps spotlight
/// real subtitle segments. Walks every step with Next, checks the progress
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
        // `CORE_TOUR_ORIENTATION=landscape` (`TEST_RUNNER_` prefixed through xcodebuild).
        XCUIDevice.shared.orientation = env["CORE_TOUR_ORIENTATION"] == "landscape" ? .landscapeLeft : .portrait
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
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
        // The tour no longer auto-shows on a first start (HLPLND1103); capture asks for it.
        app.launchEnvironment["AISS_FORCE_CORE_TUTORIAL"] = "1"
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

        // The step count comes from the app's own progress label: the catalog is not
        // importable here, and a hard-coded total went stale with every added step.
        let progress = app.descendants(matching: .any)
            .matching(identifier: "label.help.tutorial.core.progress").firstMatch
        XCTAssertTrue(progress.waitForExistence(timeout: 10), "progress label missing at step 1")
        let total = try XCTUnwrap(Self.total(in: progress.label), "unreadable progress label: \(progress.label)")
        XCTAssertGreaterThan(total, 1, "the tour needs more than one step")
        for step in 1...total {
            // The spotlight and arrow fade in after the card moves; wait for them before capturing.
            RunLoop.current.run(until: Date().addingTimeInterval(2.5))
            XCTAssertTrue(progress.waitForExistence(timeout: 10), "progress label missing at step \(step)")
            XCTAssertEqual(progress.label, "Step \(step) of \(total)", "wrong progress at step \(step)")

            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = String(format: "core-tour-subtitles-%02d", step)
            shot.lifetime = .keepAlways
            add(shot)
            checkSpotlight(step: step, total: total, app: app, panel: panel)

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

    /// Reads `N` from the English `Step 1 of N` label.
    static func total(in label: String) -> Int? {
        guard let range = label.range(of: " of ") else { return nil }
        return Int(label[range.upperBound...].trimmingCharacters(in: .whitespaces))
    }

    /// The first and last steps are centered cards. Every other step must have a
    /// spotlight on screen with the card clear of it, except a target too tall for
    /// that on a phone, where the overlap is reported rather than hidden.
    @MainActor
    private func checkSpotlight(step: Int, total: Int, app: XCUIApplication, panel: XCUIElement) {
        let probe = app.descendants(matching: .any)
            .matching(identifier: "probe.help.tutorial.core.target").firstMatch
        XCTAssertTrue(probe.waitForExistence(timeout: 5), "spotlight probe missing at step \(step)")
        let values = probe.label.split(separator: "|").compactMap { Double($0) }
        if step == 1 || step == total {
            XCTAssertEqual(probe.label, "none", "step \(step) should be a centered card")
            return
        }
        guard values.count == 4 else {
            XCTFail("step \(step) has no spotlight: \(probe.label)")
            return
        }
        let target = CGRect(x: values[0], y: values[1], width: values[2], height: values[3])
        let window = app.windows.firstMatch.frame
        XCTAssertFalse(target.isEmpty, "empty spotlight at step \(step)")
        XCTAssertTrue(window.insetBy(dx: -1, dy: -1).contains(target), "spotlight leaves the screen at step \(step): \(target)")
        let overlap = panel.frame.intersection(target)
        let overlapArea = overlap.isNull ? 0 : overlap.width * overlap.height
        print("[core-tour] step=\(step) target=\(target) card=\(panel.frame) overlap=\(overlapArea)")
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCTAssertEqual(overlapArea, 0, "card covers the spotlight at step \(step)")
        } else {
            XCTAssertLessThan(overlapArea, target.width * target.height * 0.5, "card covers most of the spotlight at step \(step)")
        }
    }
}
