import XCTest

final class AppStoreScreenshotCaptureUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    @MainActor
    func testCaptureCurrentPublicIPadScreens() throws {
        let app = launchStagedFixture()

        let editor = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        let filename = app.descendants(matching: .any)["label.video.filename"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 20), "Missing iPad editor")
        XCTAssertTrue(filename.waitForExistence(timeout: 20), "Staged video did not load")
        attachScreen(named: "app-store-01-editor")

        let projectButton = app.buttons["Project"].firstMatch
        XCTAssertTrue(projectButton.waitForExistence(timeout: 5), "Missing Project button")
        projectButton.tap()
        let projectBrowser = app.descendants(matching: .any)["sheet.project_browser"].firstMatch
        XCTAssertTrue(projectBrowser.waitForExistence(timeout: 8), "Project browser did not open")
        attachScreen(named: "app-store-02-project-browser")
        let projectCancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(projectCancel.waitForExistence(timeout: 3), "Missing project browser Cancel")
        projectCancel.tap()

        let captionButton = app.buttons["Caption"].firstMatch
        XCTAssertTrue(captionButton.waitForExistence(timeout: 5), "Missing Caption button")
        captionButton.tap()
        let stylePanel = app.descendants(matching: .any)["panel.subtitle_style"].firstMatch
        XCTAssertTrue(stylePanel.waitForExistence(timeout: 8), "Subtitle style panel did not open")
        attachScreen(named: "app-store-03-caption-style-text")

        let backgroundTab = app.buttons["button.subtitle_style.tab.background"].firstMatch
        XCTAssertTrue(backgroundTab.waitForExistence(timeout: 3), "Missing Background style tab")
        backgroundTab.tap()
        attachScreen(named: "app-store-04-caption-style-background")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.08)).tap()
        XCTAssertFalse(stylePanel.waitForExistence(timeout: 2), "Subtitle style panel did not dismiss")

        let settingsButton = app.buttons["Settings"].firstMatch
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5), "Missing Settings button")
        settingsButton.tap()
        let settingsPanel = app.descendants(matching: .any)["panel.settings"].firstMatch
        XCTAssertTrue(settingsPanel.waitForExistence(timeout: 8), "Settings panel did not open")
        attachScreen(named: "app-store-05-settings")
        app.terminate()

        let helpApp = launchStagedFixture()
        let helpEditor = helpApp.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(helpEditor.waitForExistence(timeout: 20), "Editor did not relaunch for Help capture")
        let helpButton = helpApp.buttons["Help"].firstMatch
        XCTAssertTrue(helpButton.waitForExistence(timeout: 5), "Missing Help button")
        helpButton.tap()
        let helpTopics = helpApp.descendants(matching: .any)["panel.help.topic_list"].firstMatch
        let helpDetail = helpApp.descendants(matching: .any)["panel.help.topic_detail"].firstMatch
        XCTAssertTrue(helpTopics.waitForExistence(timeout: 8), "Help topic list did not open")
        XCTAssertTrue(helpDetail.waitForExistence(timeout: 3), "Help detail did not open")
        attachScreen(named: "app-store-06-help")
    }

    private func launchStagedFixture() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] = "premium"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "0"
        app.launchEnvironment["TAPTION_XCUI_STAGED_FIXTURE"] = "1"
        app.launchEnvironment["TAPTION_XCUI_STAGED_MEDIA_FILENAME"] =
            "taption-heydealer-first180s.mp4"
        app.launchEnvironment["TAPTION_XCUI_STAGED_SUBTITLE_FILENAME"] =
            "taption-heydealer-first180s.srt"
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST"] = "1"
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_PLAN"] = "touch_keyboard_fixture"
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_MEDIA_FILENAME"] =
            "taption-heydealer-first180s.mp4"
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_SUBTITLE_FILENAME"] =
            "taption-heydealer-first180s.srt"
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_LOG_FILENAME"] =
            "beta-device-test-app-store-screenshots.jsonl"
        app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_DIRECTORY"] = "Documents/test"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        app.launch()
        return app
    }

    private func attachScreen(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
