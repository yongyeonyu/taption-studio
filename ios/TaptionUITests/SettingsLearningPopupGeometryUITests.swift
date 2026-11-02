import XCTest

/// BUG-004: Settings and the Learning tab it hosts share one primary-popup
/// layout. Opens Settings, records the panel frame on the first category and on
/// AI → Correction Notes (the only enabled tab, which hosts the learning view),
/// checks the pinned Save control stays inside the panel and window, then closes without saving.
/// Read only: no setting is changed.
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
        let isPhone = UIDevice.current.userInterfaceIdiom == .phone
        if isPhone {
            // The phone opens on its home screen, and Settings is in the editor's More menu.
            app.launchEnvironment["TAPTION_HELP_SHOT"] = "guide-capture"
            app.launchEnvironment["AISS_HELP_START_STATE"] = "start-ch2"
            app.launchEnvironment["AISS_HELP_START_STATE_BUILD"] = "0"
        }
        app.launch()
        defer { app.terminate() }

        if isPhone {
            XCTAssertTrue(HelpCaptureSession(app: app, test: self).waitReady(timeout: 90), "start-ch2 never became ready")
            openSettingsFromPhoneMoreMenu(in: app)
        } else {
            let settingsButton = element("button.settings", in: app)
            XCTAssertTrue(settingsButton.waitForExistence(timeout: 45), "Settings button not found")
            settingsButton.tap()
        }
        let panel = app.descendants(matching: .any).matching(identifier: "panel.settings").firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 10), "Settings panel did not open")
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        let settingsFrame = panel.frame
        attach("settings", app)

        let aiCategory = element("button.settings.category.ai", in: app)
        XCTAssertTrue(aiCategory.waitForExistence(timeout: 5), "AI category not found")
        aiCategory.tap()
        // Only the Correction Notes tab is enabled in the AI settings
        // (`isEnabled: { $0 == .correctionNotes }`), so it is the one tab that
        // hosts the shared subtitle-learning view and it is selected on entry.
        let notesTab = element("button.settings.ai.tab.correctionNotes", in: app)
        XCTAssertTrue(notesTab.waitForExistence(timeout: 5), "Correction Notes tab not found")
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        let learningFrame = panel.frame
        attach("learning-top", app)

        // The footer is pinned; it must sit fully inside the panel and the window.
        let save = element("button.settings.save", in: app)
        XCTAssertTrue(save.waitForExistence(timeout: 5), "Save control not found")
        attach("learning-bottom", app)
        let window = app.windows.firstMatch.frame
        let panelFrame = panel.frame
        print("[bug004] window=\(window) settings_panel=\(settingsFrame) learning_panel=\(learningFrame) save=\(save.frame) hittable=\(save.isHittable)")
        XCTAssertEqual(settingsFrame, learningFrame, "Settings and Learning panels differ")
        XCTAssertFalse(save.frame.isEmpty, "Save control has no frame")
        XCTAssertTrue(panelFrame.insetBy(dx: -0.5, dy: -0.5).contains(save.frame), "Save control \(save.frame) is outside the panel \(panelFrame)")
        XCTAssertTrue(window.contains(panelFrame), "The panel \(panelFrame) leaves the window \(window)")

        let close = element("button.settings.close", in: app)
        if close.exists { close.tap() }
    }

    @MainActor
    private func openSettingsFromPhoneMoreMenu(in app: XCUIApplication) {
        let more = element("button.phone.tab.more", in: app)
        XCTAssertTrue(more.waitForExistence(timeout: 20), "Phone More tab not found")
        more.tap()
        let popup = element("popup.phone_more_menu", in: app)
        XCTAssertTrue(popup.waitForExistence(timeout: 5), "Phone More menu did not open")
        let settings = element("button.phone_more_menu.settings", in: app)
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "Settings not in the phone More menu")
        let scroll = popup.descendants(matching: .scrollView).firstMatch
        for _ in 0..<8 where !settings.isHittable && scroll.exists {
            scroll.swipeUp()
        }
        settings.tap()
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func attach(_ name: String, _ app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "bug004-\(name)"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
