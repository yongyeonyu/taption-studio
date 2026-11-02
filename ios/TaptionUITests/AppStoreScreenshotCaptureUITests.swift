import XCTest

final class AppStoreScreenshotCaptureUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        let screenSize = XCUIScreen.main.screenshot().image.size
        let aspectRatio = max(screenSize.width, screenSize.height)
            / max(1, min(screenSize.width, screenSize.height))
        XCUIDevice.shared.orientation = aspectRatio > 1.8 ? .portrait : .landscapeLeft
    }

    @MainActor
    func testCaptureCurrentPublicScreens() throws {
        let warmupApp = launchStagedFixture()
        waitForEditor(in: warmupApp, context: "waveform cache warmup")
        waitForWaveformLoadingToFinish(in: warmupApp)
        terminate(warmupApp)

        let app = launchStagedFixture()
        waitForEditor(in: app, context: "main capture")
        waitForWaveformLoadingToFinish(in: app)
        attachScreen(named: "app-store-01-editor")
        terminate(app)

        let analysisApp = launchStagedFixture(
            extraEnvironment: ["AISS_FORCE_VIDEO_ANALYSIS_POPUP": "1"]
        )
        waitForEditor(in: analysisApp, context: "Video Analysis capture")
        let analysisPopup = analysisApp.descendants(matching: .any)["popup.waveform_vad_run"].firstMatch
        XCTAssertTrue(analysisPopup.waitForExistence(timeout: 8), "Video Analysis popup did not open")
        attachScreen(named: "app-store-02-video-analysis")
        terminate(analysisApp)

        let textStyleApp = launchStagedFixture(
            extraEnvironment: ["AISS_FORCE_SUBTITLE_STYLE_POPUP": "1"]
        )
        waitForEditor(in: textStyleApp, context: "text style capture")
        let stylePanel = textStyleApp.descendants(matching: .any)["panel.subtitle_style"].firstMatch
        XCTAssertTrue(stylePanel.waitForExistence(timeout: 8), "Subtitle style panel did not open")
        attachScreen(named: "app-store-03-caption-style-text")
        terminate(textStyleApp)

        let backgroundStyleApp = launchStagedFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_STYLE_POPUP": "1",
                "AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB": "background",
            ]
        )
        waitForEditor(in: backgroundStyleApp, context: "background style capture")
        let backgroundStylePanel = backgroundStyleApp
            .descendants(matching: .any)["panel.subtitle_style"]
            .firstMatch
        XCTAssertTrue(
            backgroundStylePanel.waitForExistence(timeout: 8),
            "Background subtitle style panel did not open"
        )
        attachScreen(named: "app-store-04-caption-style-background")
        terminate(backgroundStyleApp)

        let exportStyleApp = launchStagedFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_STYLE_POPUP": "1",
                "AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB": "export",
            ]
        )
        waitForEditor(in: exportStyleApp, context: "export style capture")
        let exportStylePanel = exportStyleApp
            .descendants(matching: .any)["panel.subtitle_style"]
            .firstMatch
        XCTAssertTrue(exportStylePanel.waitForExistence(timeout: 8), "Export style panel did not open")
        attachScreen(named: "app-store-05-export")
        terminate(exportStyleApp)

        let helpApp = launchStagedFixture(
            extraEnvironment: ["AISS_FORCE_HELP_SCREEN": "1"]
        )
        let helpTopics = helpApp.descendants(matching: .any)["panel.help.topic_list"].firstMatch
        let helpDetail = helpApp.descendants(matching: .any)["panel.help.topic_detail"].firstMatch
        XCTAssertTrue(helpTopics.waitForExistence(timeout: 8), "Help topic list did not open")
        XCTAssertTrue(helpDetail.waitForExistence(timeout: 3), "Help detail did not open")
        attachScreen(named: "app-store-06-help")
        terminate(helpApp)
    }

    private func launchStagedFixture(
        extraEnvironment: [String: String] = [:]
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.suppressCoreTutorialForUITests()
        app.launchEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] = "premium"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "release"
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
        for (key, value) in extraEnvironment {
            app.launchEnvironment[key] = value
        }
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        app.launch()
        return app
    }

    private func waitForEditor(
        in app: XCUIApplication,
        context: String
    ) {
        let editor = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(
            editor.waitForExistence(timeout: 20),
            "Editor did not render for \(context)"
        )
    }

    private func waitForWaveformLoadingToFinish(in app: XCUIApplication) {
        let minimumRenderDeadline = Date().addingTimeInterval(12)
        while Date() < minimumRenderDeadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }

        let loadingText = app.staticTexts
            .containing(NSPredicate(format: "label CONTAINS[c] %@", "Loading waveform"))
            .firstMatch
        let deadline = Date().addingTimeInterval(180)
        while loadingText.exists, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        XCTAssertFalse(
            loadingText.exists,
            "Waveform loading was still visible at screenshot time"
        )
        RunLoop.current.run(until: Date().addingTimeInterval(1))
    }

    private func terminate(_ app: XCUIApplication) {
        app.terminate()
        XCTAssertTrue(
            app.wait(for: .notRunning, timeout: 5),
            "Previous screenshot app instance did not terminate"
        )
    }

    private func attachScreen(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
