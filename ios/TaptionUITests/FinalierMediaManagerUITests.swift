import XCTest

/// `MEDMGR1104`: the Media Manager opens from the Project menu and closes
/// through its own close control. Every query is scoped to the popup container
/// so a generic close button behind it can never satisfy the assertion.
final class FinalierMediaManagerUITests: XCTestCase {
    @MainActor
    func testMediaManagerOpensFromProjectMenuAndCloses() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Simulator-only popup proof (MEDMGR1104)")
        #else
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = launchEditorFixture()

        let projectMenu = app.descendants(matching: .any)["button.project_menu"].firstMatch
        XCTAssertTrue(projectMenu.waitForExistence(timeout: 60), "Missing bottom-menu project button")
        projectMenu.tap()
        let projectPopup = app.descendants(matching: .any)["popup.project_menu"].firstMatch
        XCTAssertTrue(projectPopup.waitForExistence(timeout: 10), "Project menu popup did not open")

        let row = projectPopup.descendants(matching: .any)["button.project_menu.media_manager"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Media Manager row missing from the Project menu")
        row.tap()

        let popup = app.descendants(matching: .any)["popup.finalier_media_manager"].firstMatch
        XCTAssertTrue(popup.waitForExistence(timeout: 10), "Media Manager popup did not open")
        let projectMenuGone = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: projectPopup)
        XCTAssertEqual(XCTWaiter.wait(for: [projectMenuGone], timeout: 5), .completed,
                       "Project menu must close when the Media Manager opens")

        let title = popup.descendants(matching: .any)["label.finalier_media_manager.title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "Media Manager title missing inside the popup")
        XCTAssertEqual(title.label, "Media Manager")
        let cache = popup.descendants(matching: .any)["label.finalier_media_manager.cache_usage"].firstMatch
        XCTAssertTrue(cache.exists, "Cache usage line missing inside the popup")
        // Either a listed row or the explicit empty state must be visible.
        let hasRow = popup.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "row.finalier_media_manager.")
        ).firstMatch.exists
        let empty = popup.descendants(matching: .any)["label.finalier_media_manager.empty"].firstMatch
        XCTAssertTrue(hasRow || empty.waitForExistence(timeout: 10),
                      "Media Manager showed neither a media row nor its empty state")

        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "media-manager-open"
        shot.lifetime = .keepAlways
        add(shot)

        let close = popup.descendants(matching: .any)["button.finalier_media_manager.close"].firstMatch
        XCTAssertTrue(close.exists, "Media Manager close control missing inside the popup")
        let frames = XCTAttachment(string: "popup=\(popup.frame) close=\(close.frame) hittable=\(close.isHittable) window=\(app.windows.firstMatch.frame)")
        frames.name = "media-manager-frames"
        frames.lifetime = .keepAlways
        add(frames)
        close.tap()
        let afterTap = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        afterTap.name = "media-manager-after-close-tap"
        afterTap.lifetime = .keepAlways
        add(afterTap)
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: popup)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 10), .completed,
                       "Media Manager popup must close from its own close control")
        #endif
    }

    /// A real `.finalier` project: the list shows its media instead of the empty state.
    @MainActor
    func testMediaManagerListsTheMediaOfAnOpenProject() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["TAPTION_HELP_SHOT"] = "guide-capture"
        app.launchEnvironment["AISS_HELP_START_STATE"] = "start-ch2"
        app.launchEnvironment["AISS_HELP_START_STATE_BUILD"] = "0"
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(HelpCaptureSession(app: app, test: self).waitReady(timeout: 90), "start-ch2 never became ready")

        if UIDevice.current.userInterfaceIdiom == .phone {
            let more = app.descendants(matching: .any)["button.phone.tab.more"].firstMatch
            XCTAssertTrue(more.waitForExistence(timeout: 20), "Missing phone More tab")
            more.tap()
            let sheet = app.descendants(matching: .any)["popup.phone_more_menu"].firstMatch
            XCTAssertTrue(sheet.waitForExistence(timeout: 5), "Phone More menu did not open")
            let row = sheet.descendants(matching: .any)["button.phone_more_menu.media_manager"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5), "Media Manager row missing from the phone More menu")
            let scroll = sheet.descendants(matching: .scrollView).firstMatch
            for _ in 0..<8 where !row.isHittable && scroll.exists {
                scroll.swipeUp()
            }
            row.tap()
        } else {
            let projectMenu = app.descendants(matching: .any)["button.project_menu"].firstMatch
            XCTAssertTrue(projectMenu.waitForExistence(timeout: 20), "Missing project button")
            projectMenu.tap()
            let row = app.descendants(matching: .any)["button.project_menu.media_manager"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10), "Media Manager row missing")
            row.tap()
        }

        let popup = app.descendants(matching: .any)["popup.finalier_media_manager"].firstMatch
        XCTAssertTrue(popup.waitForExistence(timeout: 10), "Media Manager popup did not open")
        let mediaRow = popup.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "row.finalier_media_manager.")
        ).firstMatch
        let listed = mediaRow.waitForExistence(timeout: 15)
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = listed ? "media-manager-list" : "media-manager-no-row"
        shot.lifetime = .keepAlways
        add(shot)
        XCTAssertTrue(listed, "No media row for an open project:\n\(popup.debugDescription.prefix(2_000))")

        // Copying saves first, then reopens the project from its package.
        let copy = popup.descendants(matching: .any)["button.finalier_media_manager.copy"].firstMatch
        // The copy persists in the app's start-state package: on a rerun the row is
        // already Inside project, and only the Locate check below still applies.
        if copy.isEnabled { copy.tap() }
        let managed = popup.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "Inside project")
        ).firstMatch
        let copied = managed.waitForExistence(timeout: 60)
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        let after = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        after.name = copied ? "media-manager-copied" : "media-manager-not-copied"
        after.lifetime = .keepAlways
        add(after)
        XCTAssertTrue(copied, "The row did not become Inside project:\n\(popup.debugDescription.prefix(2_000))")

        // MEDFIX1128: a media copy inside the project offers no Locate button.
        let rowID = mediaRow.identifier
        let mediaID = String(rowID.dropFirst("row.finalier_media_manager.".count))
        let locate = popup.descendants(matching: .any)["button.finalier_media_manager.locate.\(mediaID)"].firstMatch
        let locateShot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        locateShot.name = locate.exists ? "media-manager-locate-shown" : "media-manager-locate-hidden"
        locateShot.lifetime = .keepAlways
        add(locateShot)
        XCTAssertFalse(locate.exists, "Locate is offered for a copy inside the project (\(rowID))")
    }

    // MARK: - Harness

    private func launchEditorFixture() -> XCUIApplication {
        let videoPath = fixturePath("no_audio_fallback_8s.mp4")
        let srtPath = fixturePath("no_audio_fallback_8s.srt")
        for path in [videoPath, srtPath] where !FileManager.default.fileExists(atPath: path) {
            XCTFail("Harness precondition unmet: missing repository fixture at \(path)")
        }
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_PRELOAD_VIDEO_PATH"] = videoPath
        app.launchEnvironment["AISS_PRELOAD_SRT_PATH"] = srtPath
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["AISS_MAX_PRELOAD_SEGMENTS"] = "40"
        app.launchEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] = "premium"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        app.launchEnvironment["AISS_AUTOMATION_LOG_PATH"] = automationLogPath
        app.launch()
        app.activate()
        let canvas = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 60), "Editor not ready (panel.global_canvas missing)")
        return app
    }

    private var automationLogPath: String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Reports/MEDMGR1104/ui-automation.jsonl")
            .path
    }

    private func fixturePath(_ name: String) -> String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Reports/Fixtures/\(name)")
            .path
    }
}
