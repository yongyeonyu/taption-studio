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

        // The style panel no longer has an export tab; export lives in its
        // footer popup, which this DEBUG force opens directly.
        let exportStyleApp = launchStagedFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_STYLE_POPUP": "1",
                "AISS_FORCE_SUBTITLE_STYLE_FOOTER_EXPORT": "1",
            ]
        )
        waitForEditor(in: exportStyleApp, context: "export capture")
        let exportMenu = exportStyleApp
            .descendants(matching: .any)["menu.subtitle_style.footer_export"]
            .firstMatch
        XCTAssertTrue(exportMenu.waitForExistence(timeout: 8), "Export popup did not open")
        attachScreen(named: "app-store-05-export")
        terminate(exportStyleApp)

        let helpApp = launchStagedFixture(
            extraEnvironment: ["AISS_FORCE_HELP_SCREEN": "1"]
        )
        let helpScreen = helpApp.descendants(matching: .any)["screen.help"].firstMatch
        XCTAssertTrue(helpScreen.waitForExistence(timeout: 30), "Help did not open")
        // Help opens on "Get started", which is nearly empty; the shortcuts tab
        // fills the popup with real content.
        let shortcutsTab = helpApp.descendants(matching: .any)["button.help.home.tab.shortcuts"].firstMatch
        XCTAssertTrue(shortcutsTab.waitForExistence(timeout: 8), "Help shortcuts tab missing")
        shortcutsTab.tap()
        XCTAssertTrue(
            helpApp.descendants(matching: .any)["scroll.keyboard_shortcuts"].firstMatch
                .waitForExistence(timeout: 5),
            "Help shortcuts did not open"
        )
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
        // The regular app (shown as FINALiER) opens the bundled Help sample under
        // its own file names through the existing preload seam. The staged
        // beta-device-test fixture this test used before exists only in the
        // "Taption Tests" host, which shows that name and a test memo marker.
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_PRELOAD_VIDEO_PATH"] =
            Self.helpSampleURL("finalier_sample_\(Self.captureLanguage)_16x9.mp4").path
        app.launchEnvironment["AISS_PRELOAD_SRT_PATH"] =
            Self.helpSampleURL("finalier_sample_\(Self.captureLanguage)_reference.srt").path
        for (key, value) in extraEnvironment {
            app.launchEnvironment[key] = value
        }
        app.launchArguments.append(contentsOf: [
            "-AppleLanguages", "(\(Self.captureLanguage))",
            "-AppleLocale", Self.captureLanguage == "ko" ? "ko_KR" : "en_US",
        ])
        app.launch()
        return app
    }

    /// Store language: "en" (default) or "ko". Set it from xcodebuild with
    /// `TEST_RUNNER_STORE_CAPTURE_LANGUAGE=ko`; each language has its own
    /// bundled Help sample video and subtitles.
    private static var captureLanguage: String {
        ProcessInfo.processInfo.environment["STORE_CAPTURE_LANGUAGE"] == "ko" ? "ko" : "en"
    }

    /// Simulator only: the app reads the sample straight from the repository
    /// checkout. On a device the path does not exist and the app falls back to
    /// its bundled test sample.
    private static func helpSampleURL(_ name: String) -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Taption/Resources/HelpSample", isDirectory: true)
            .appendingPathComponent(name, isDirectory: false)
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

    /// A forced panel exists in the accessibility tree while the launch splash
    /// still covers it, which once captured the splash instead of the panel.
    private func attachScreen(named name: String) {
        let splash = XCUIApplication()
            .descendants(matching: .any)["overlay.launch_splash"]
            .firstMatch
        let deadline = Date().addingTimeInterval(20)
        while splash.exists, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        XCTAssertFalse(splash.exists, "Launch splash still covered \(name)")
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
