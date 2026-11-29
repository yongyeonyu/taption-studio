import XCTest

/// `AIASST1128` Part B: with the example project open (start-ch2: reference
/// captions and speech ranges), the Fillers and Silences popup opens from the
/// Project menu (iPad) or the phone More menu, lists candidates, cuts the
/// selection in one step and one undo restores it. Every query is scoped to
/// the popup container.
final class SpeechCleanupUITests: XCTestCase {
    @MainActor
    func testSpeechCleanupCutsAndUndoesFromTheProjectMenu() throws {
        continueAfterFailure = false
        let app = try hostApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        // `Taption Tests` shows its test console unless asked for the editor root.
        app.launchEnvironment["TAPTION_XCUI_EDITOR_HOST"] = "1"
        app.launchEnvironment["TAPTION_HELP_SHOT"] = "guide-capture"
        app.launchEnvironment["AISS_HELP_START_STATE"] = "start-ch2"
        app.launchEnvironment["AISS_HELP_START_STATE_BUILD"] = "0"
        app.launch()
        defer { app.terminate() }
        // The Help ready signal is not published in the `Taption Tests` editor
        // host; the open project and its loaded speech ranges are the gate.
        let popup = app.descendants(matching: .any)["popup.speech_cleanup"].firstMatch
        let unavailable = popup.descendants(matching: .any)["label.speech_cleanup.unavailable"].firstMatch
        let deadline = Date().addingTimeInterval(120)
        repeat {
            openSpeechCleanup(in: app)
            XCTAssertTrue(popup.waitForExistence(timeout: 10), "Fillers and Silences popup did not open")
            XCTAssertTrue(popup.descendants(matching: .any)["label.speech_cleanup.title"].firstMatch.waitForExistence(timeout: 5))
            guard unavailable.exists else { break }
            // The project or its speech ranges are still loading: close and retry.
            popup.descendants(matching: .any)["button.speech_cleanup.close"].firstMatch.tap()
            RunLoop.current.run(until: Date().addingTimeInterval(5))
        } while Date() < deadline
        XCTAssertFalse(unavailable.exists,
                       "Unavailable reason shown for a project with speech ranges: \(unavailable.label)")

        let strip = popup.descendants(matching: .any)["strip.speech_cleanup.candidates"].firstMatch
        XCTAssertTrue(strip.waitForExistence(timeout: 30),
                      "No candidate strip; popup:\n\(popup.debugDescription.prefix(2_000))")
        let summary = popup.descendants(matching: .any)["label.speech_cleanup.summary"].firstMatch
        XCTAssertTrue(summary.exists, "Selection summary missing")
        XCTAssertFalse(summary.label.contains("{") || summary.label.contains("("), "Unfilled placeholder: \(summary.label)")
        attach(screenshot: "speech-cleanup-candidates")

        // Clear, then drag across the whole strip: the scrub selects again.
        let clear = popup.descendants(matching: .any)["button.speech_cleanup.clear"].firstMatch
        let cut = popup.descendants(matching: .any)["button.speech_cleanup.cut"].firstMatch
        XCTAssertTrue(clear.exists && cut.exists, "Clear or cut control missing")
        clear.tap()
        XCTAssertFalse(cut.isEnabled, "Cut must be disabled with nothing selected")
        let start = strip.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
        let end = strip.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end)
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: cut)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 5), .completed, "A scrub across the strip selected nothing")
        attach(screenshot: "speech-cleanup-scrubbed")

        cut.tap()
        let applied = popup.descendants(matching: .any)["label.speech_cleanup.applied"].firstMatch
        XCTAssertTrue(applied.waitForExistence(timeout: 30),
                      "Cut did not report a result; popup:\n\(popup.debugDescription.prefix(2_000))")
        XCTAssertFalse(applied.label.contains("{"), "Unfilled placeholder: \(applied.label)")
        attach(screenshot: "speech-cleanup-applied")

        let undo = popup.descendants(matching: .any)["button.speech_cleanup.undo"].firstMatch
        XCTAssertTrue(undo.exists, "Undo control missing after the cut")
        undo.tap()
        // Undo searches again: the candidate strip returns.
        XCTAssertTrue(strip.waitForExistence(timeout: 30), "Candidates did not return after undo")
        attach(screenshot: "speech-cleanup-undone")

        popup.descendants(matching: .any)["button.speech_cleanup.close"].firstMatch.tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: popup)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 10), .completed, "Popup must close from its own close control")
    }

    // MARK: - Harness

    /// On a device this must drive `Taption Tests`, never the owner's app.
    private func hostApplication() throws -> XCUIApplication {
        let raw = ProcessInfo.processInfo.environment["UI_TEST_HOST_BUNDLE_ID"]?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        #if targetEnvironment(simulator)
        return raw.isEmpty ? XCUIApplication() : XCUIApplication(bundleIdentifier: raw)
        #else
        guard !raw.isEmpty else {
            throw XCTSkip("Device run without TEST_RUNNER_UI_TEST_HOST_BUNDLE_ID: refusing to launch the owner's app")
        }
        return XCUIApplication(bundleIdentifier: raw)
        #endif
    }

    private func openSpeechCleanup(in app: XCUIApplication) {
        if UIDevice.current.userInterfaceIdiom == .phone {
            let more = app.descendants(matching: .any)["button.phone.tab.more"].firstMatch
            XCTAssertTrue(more.waitForExistence(timeout: 20), "Missing phone More tab")
            more.tap()
            let sheet = app.descendants(matching: .any)["popup.phone_more_menu"].firstMatch
            XCTAssertTrue(sheet.waitForExistence(timeout: 5), "Phone More menu did not open")
            let row = sheet.descendants(matching: .any)["button.phone_more_menu.speech_cleanup"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5), "Row missing from the phone More menu")
            let scroll = sheet.descendants(matching: .scrollView).firstMatch
            for _ in 0..<8 where !row.isHittable && scroll.exists {
                scroll.swipeUp()
            }
            row.tap()
        } else {
            let projectMenu = app.descendants(matching: .any)["button.project_menu"].firstMatch
            XCTAssertTrue(projectMenu.waitForExistence(timeout: 90), "Missing project button")
            projectMenu.tap()
            let projectPopup = app.descendants(matching: .any)["popup.project_menu"].firstMatch
            XCTAssertTrue(projectPopup.waitForExistence(timeout: 10), "Project menu popup did not open")
            let row = projectPopup.descendants(matching: .any)["button.project_menu.speech_cleanup"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10), "Row missing from the Project menu")
            row.tap()
        }
    }

    private func attach(screenshot name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
