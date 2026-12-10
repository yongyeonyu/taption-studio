import XCTest

/// CTR1208A03: Auto Caption menu > Auto Caption tab > Cohere Transcribe (Beta).
///
/// The section sits under the speech recognition models (owner 2026-12-09),
/// outside the closed AI settings category. No debug launch argument is
/// passed, so these tests reach it the way a user does.
///
/// The first test needs nothing but the app. The others download and run the
/// real models, so they run only when the runner is started with
/// `TEST_RUNNER_TAPTION_COHERE_REAL_MODEL=1`, in the order the script gives.
final class CohereTranscribeSettingsUITests: XCTestCase {
    private static let nano = "cohere_transcribe_2_nano_q8"
    private static let full = "cohere_transcribe_2_f16"

    @MainActor
    func testAutoCaptionTabShowsTheCohereSectionWithBothModels() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Owned settings simulator only")
        #else
        let app = launchFixture()
        openCohereSection(app)
        let limits = element(app, "label.settings.cohere_recognition.limits")
        scroll(to: limits, in: app)
        XCTAssertTrue(limits.exists, "The timing limit must be stated on the choice screen")
        attach(app, "cohere-section-top")
        for id in [Self.nano, Self.full] {
            let status = element(app, "label.settings.cohere_recognition.status.\(id)")
            scroll(to: status, in: app)
            XCTAssertTrue(status.exists, "Missing model row \(id)")
        }
        attach(app, "cohere-section-models")
        #endif
    }

    @MainActor
    func testNanoDownloadCanBeCancelledThenInstalledAndChosen() throws {
        try requireRealModelRun()
        let app = launchFixture()
        openCohereSection(app)
        let download = element(app, "button.settings.cohere_recognition.download.\(Self.nano)")
        let cancel = element(app, "button.settings.cohere_recognition.cancel.\(Self.nano)")
        let delete = element(app, "button.settings.cohere_recognition.delete.\(Self.nano)")
        scroll(to: download, in: app)
        XCTAssertTrue(download.exists, "Nano must start not downloaded")

        tap(download, in: app)
        XCTAssertTrue(cancel.waitForExistence(timeout: 20), "A running download must offer Cancel")
        attach(app, "nano-downloading")
        tap(cancel, in: app)
        XCTAssertTrue(download.waitForExistence(timeout: 30), "Cancel must return the row to Download")
        attach(app, "nano-cancelled")

        tap(download, in: app)
        XCTAssertTrue(delete.waitForExistence(timeout: 1_800), "Nano did not finish downloading and verifying")
        attach(app, "nano-ready")

        let use = element(app, "toggle.settings.cohere_recognition.use.\(Self.nano)")
        scroll(to: use, in: app)
        tap(use, in: app)
        attach(app, "nano-chosen")
    }

    /// Runs Auto Caption once and waits for the recognition line in the
    /// automation log. `TEST_RUNNER_TAPTION_COHERE_EXPECT` is `cohere` (the
    /// model ran) or `fallback` (the model was missing and the default engine
    /// took over).
    @MainActor
    func testAutoCaptionRunWithTheChosenEngine() throws {
        try requireRealModelRun()
        let expectation = ProcessInfo.processInfo.environment["TAPTION_COHERE_EXPECT"] ?? "cohere"
        let logURL = reportsDirectory().appendingPathComponent("CTR1208A03/ui-cohere-\(expectation).jsonl")
        try? FileManager.default.removeItem(at: logURL)
        let media = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Taption/Resources/HelpSample/finalier_sample_ko_16x9.mp4")
        let app = launchFixture(mediaURL: media, preloadsFixtureSubtitles: false, logURL: logURL, language: "ko")

        let menu = app.buttons["button.stt_recognition"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 60))
        tap(menu, in: app)
        // The choice is the user's and may have been cleared since the
        // download test; make it explicit for this run.
        let use = element(app, "toggle.settings.cohere_recognition.use.\(Self.nano)")
        XCTAssertTrue(use.waitForExistence(timeout: 10))
        scroll(to: use, in: app)
        let onValues = ["On", "켬"]
        if !onValues.contains(use.value as? String ?? "") { tap(use, in: app) }
        XCTAssertTrue(onValues.contains(use.value as? String ?? ""), "Nano could not be chosen for Auto Caption")
        attach(app, "nano-chosen-\(expectation)")
        let start = app.buttons["button.auto_caption_menu.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        attach(app, "auto-caption-menu-\(expectation)")
        tap(start, in: app)

        let needle = expectation == "fallback"
            ? "cohere_transcribe_fallback_default_engine"
            : "\"cohere_model_id\""
        let found = waitForLog(logURL, containing: needle, timeout: 1_500)
        attach(app, "auto-caption-after-\(expectation)")
        XCTAssertTrue(found, "The automation log never recorded \(needle)")
    }

    /// Cohere starts only while the default engine's model is installed
    /// (the fallback needs it), so a fresh simulator gets it first, through
    /// the Auto Caption menu's own Download.
    @MainActor
    func testDefaultEngineModelDownloadsFromTheAutoCaptionMenu() throws {
        try requireRealModelRun()
        let logURL = reportsDirectory().appendingPathComponent("CTR1208A03/ui-default-model.jsonl")
        try? FileManager.default.removeItem(at: logURL)
        let app = launchFixture(logURL: logURL)
        let menu = app.buttons["button.stt_recognition"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 60))
        tap(menu, in: app)
        let row = element(app, "row.stt_model.small_multilingual")
        XCTAssertTrue(row.waitForExistence(timeout: 10), "The default model row is not in the menu")
        attach(app, "default-model-row")
        let downloads = app.buttons.matching(NSPredicate(format: "label IN %@", ["Download", "다운로드"]))
        let download = downloads.allElementsBoundByIndex
            .filter { $0.exists && !$0.frame.isEmpty }
            .min { abs($0.frame.midY - row.frame.midY) < abs($1.frame.midY - row.frame.midY) }
        try tap(XCTUnwrap(download, "No Download control beside the default model"), in: app)
        attach(app, "default-model-downloading")
        XCTAssertTrue(
            waitForLog(logURL, containing: "whisper_menu_model_download_completed", timeout: 1_800),
            "The default model did not finish downloading"
        )
        attach(app, "default-model-installed")
    }

    @MainActor
    func testNanoDeleteReturnsTheRowToDownload() throws {
        try requireRealModelRun()
        let app = launchFixture()
        openCohereSection(app)
        let delete = element(app, "button.settings.cohere_recognition.delete.\(Self.nano)")
        scroll(to: delete, in: app)
        XCTAssertTrue(delete.exists, "Nano must be installed before it can be deleted")
        tap(delete, in: app)
        let download = element(app, "button.settings.cohere_recognition.download.\(Self.nano)")
        XCTAssertTrue(download.waitForExistence(timeout: 30))
        attach(app, "nano-deleted")
    }

    // MARK: - Helpers

    private func requireRealModelRun() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Owned settings simulator only")
        #else
        guard ProcessInfo.processInfo.environment["TAPTION_COHERE_REAL_MODEL"] == "1" else {
            throw XCTSkip("Downloads and runs the real model: set TEST_RUNNER_TAPTION_COHERE_REAL_MODEL=1")
        }
        #endif
    }

    private func waitForLog(_ url: URL, containing needle: String, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let text = try? String(contentsOf: url, encoding: .utf8), text.contains(needle) { return true }
            if let data = try? Data(contentsOf: url), data.range(of: Data(needle.utf8)) != nil { return true }
            _ = XCTWaiter.wait(for: [XCTestExpectation(description: "poll")], timeout: 5)
        }
        return false
    }

    private func reportsDirectory() -> URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Reports")
    }

    @MainActor private func launchFixture(
        mediaURL: URL? = nil,
        preloadsFixtureSubtitles: Bool = true,
        logURL: URL? = nil,
        language: String = "en"
    ) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "com.taption.studio")
        app.suppressCoreTutorialForUITests()
        let fixtures = reportsDirectory().appendingPathComponent("Fixtures")
        var environment = [
            "AISS_AUTOMATION_LOG_PATH": (logURL ?? reportsDirectory()
                .appendingPathComponent("CTR1208A03/ui-cohere-settings.jsonl")).path,
            "AISS_PRELOAD_LOCAL_FIXTURE": "1", "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "1",
            "AISS_PRELOAD_VIDEO_PATH": (mediaURL ?? fixtures.appendingPathComponent("no_audio_fallback_8s.mp4")).path,
            "AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT": "1", "AISS_APP_CHANNEL": "internal",
            "AISS_MAX_PRELOAD_SEGMENTS": "40", "AISS_DEBUG_PREMIUM_OVERRIDE": "premium",
            "AISS_FORCE_LAUNCH_AD_MODE": "0", "AISS_PRODUCT_SURFACE": "beta"
        ]
        if preloadsFixtureSubtitles {
            environment["AISS_PRELOAD_SRT_PATH"] = fixtures.appendingPathComponent("no_audio_fallback_8s.srt").path
        }
        app.launchEnvironment = environment
        let locale = language == "ko" ? "ko_KR" : "en_US"
        app.launchArguments += ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        XCUIDevice.shared.orientation = .landscapeRight
        app.launch()
        let close = app.buttons.matching(NSPredicate(format: "label IN %@", ["Close", "닫기"])).firstMatch
        if close.waitForExistence(timeout: 3), close.isHittable { close.tap() }
        return app
    }

    @MainActor private func openCohereSection(_ app: XCUIApplication) {
        let menu = app.buttons["button.stt_recognition"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 60))
        tap(menu, in: app)
        let section = element(app, "section.settings.cohere_recognition")
        XCTAssertTrue(section.waitForExistence(timeout: 10), "Cohere Transcribe section is missing from the Auto Caption tab")
        scroll(to: section, in: app)
    }

    @MainActor private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    /// Scrolls the Auto Caption menu until the element's frame lies inside the
    /// menu, clear of the tab row above and the Start row below. A text label
    /// is never "hittable", so the frame is what is checked; an element that
    /// merely exists below the fold does not count.
    @MainActor private func scroll(to target: XCUIElement, in app: XCUIApplication) {
        let panel = app.descendants(matching: .any)["popup.waveform_vad_run"].firstMatch
        func offset() -> CGFloat? {
            guard target.exists, !target.frame.isEmpty else { return nil }
            let window = panel.frame.insetBy(dx: 0, dy: 110)
            let frame = target.frame
            let middle = frame.height > window.height ? frame.minY + window.height / 2 : frame.midY
            if middle < window.minY { return middle - window.minY }
            if middle > window.maxY { return middle - window.maxY }
            return 0
        }
        for _ in 0 ..< 30 {
            guard let distance = offset() else { break }
            if distance == 0 { return }
            // A swipe travels further than the window is tall and overshoots,
            // so drag by the measured distance instead.
            let step = max(-240, min(240, distance))
            let start = panel.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(
                forDuration: 0.05,
                thenDragTo: start.withOffset(CGVector(dx: 0, dy: -step)),
                withVelocity: .slow,
                thenHoldForDuration: 0.3
            )
        }
        XCTAssertEqual(offset(), 0, "Could not bring \(target) on screen")
    }

    @MainActor private func tap(_ control: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(control.waitForExistence(timeout: 10))
        if control.isHittable { control.tap(); return }
        let frame = control.frame
        XCTAssertFalse(frame.isEmpty)
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
    }

    @MainActor private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
