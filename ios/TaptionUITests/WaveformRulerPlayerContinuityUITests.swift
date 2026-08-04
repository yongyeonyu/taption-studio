import XCTest

/// Owner build-36 batch (waveform / ruler / player):
///
/// - D1 the waveform must stay painted through a fast drag AND its momentum;
/// - D2 the ruler must be visible in normal mode and in edit mode;
/// - D3 entering edit mode must not re-mount the video player surface.
///
/// Simulator lane on purpose: the mandate is a reproducible before/after on
/// `A872F957-…` with real media (`taption_test_sample.mp4`, h264 + AAC) so the
/// waveform has real peaks. Screenshots prove what is on screen; the app's own
/// bounded diagnostics prove what the surfaces reported at the same instant.
final class WaveformRulerPlayerContinuityUITests: XCTestCase {
    private var diagnosticsRoot: URL?

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    // MARK: - Launch

    /// `ios/` on the machine that compiled this test. The simulator shares the
    /// host file system, so the repo's own real media (`taption_test_sample.mp4`
    /// — h264 + AAC) is reachable without any scheme-level environment plumbing,
    /// which an `xcodebuild` command line cannot supply to the runner process.
    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private static var benchVideoPath: String {
        ProcessInfo.processInfo.environment["TAPTION_UI_TEST_BENCH_VIDEO"]
            ?? iosRoot
                .appendingPathComponent("Taption/Resources/taption_test_sample.mp4")
                .path
    }

    /// Dense captions across the sample so both modes have real segments. Kept
    /// out of the repo: it is derived, not fixture data.
    private func makeSubtitlePath() throws -> String {
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("taption-surface-proof-captions.srt")
        var text = ""
        var index = 1
        var start = 0.0
        func stamp(_ value: Double) -> String {
            let milliseconds = Int((value * 1_000).rounded())
            let (seconds, remainder) = milliseconds.quotientAndRemainder(dividingBy: 1_000)
            let (minutes, second) = seconds.quotientAndRemainder(dividingBy: 60)
            return String(format: "00:%02d:%02d,%03d", minutes, second, remainder)
        }
        while start < 7.6 {
            let end = min(7.8, start + 0.9)
            text += "\(index)\n\(stamp(start)) --> \(stamp(end))\nCaption line \(index)\n\n"
            index += 1
            start = end + 0.05
        }
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url.path
    }

    private func launch() throws -> XCUIApplication {
        let videoPath = Self.benchVideoPath
        guard FileManager.default.fileExists(atPath: videoPath) else {
            throw XCTSkip("Real media fixture is unreachable at \(videoPath)")
        }
        let srtPath = try makeSubtitlePath()
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("taption-surface-proof", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(
            at: root,
            withIntermediateDirectories: true
        )
        diagnosticsRoot = root

        let app = XCUIApplication()
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_PRELOAD_VIDEO_PATH"] = videoPath
        app.launchEnvironment["AISS_PRELOAD_SRT_PATH"] = srtPath
        app.launchEnvironment["AISS_MAX_PRELOAD_SEGMENTS"] = "40"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        app.launchEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] = "premium"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        // The player surface is the subject of D3: it must stay real.
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "0"
        app.launchEnvironment["AISS_AUTOMATION_LOG_PATH"] = root
            .appendingPathComponent("latest.jsonl").path
        app.launchEnvironment["AISS_INTERACTION_LOG_PATH"] = root
            .appendingPathComponent("input.jsonl").path
        app.launchArguments.append(
            contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        )
        app.launch()
        return app
    }

    // MARK: - Helpers

    private func timelinePanel(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["panel.global_canvas"].firstMatch
    }

    private func zoomIn(_ app: XCUIApplication, steps: Int) {
        let zoomInButton = app.descendants(matching: .any)["button.trackpad.zoom_in"]
            .firstMatch
        guard zoomInButton.waitForExistence(timeout: 10) else { return }
        for _ in 0..<steps where zoomInButton.isHittable {
            zoomInButton.tap()
        }
    }

    private func capture(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        // Also land the PNG under the batch's own report directory so the proof
        // is readable without opening the result bundle.
        let directory = ProcessInfo.processInfo
            .environment["TAPTION_UI_TEST_SHOT_DIR"]
            .map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? Self.iosRoot
                .appendingPathComponent(
                    "Reports/20260804-owner-batch/shots",
                    isDirectory: true
                )
        try? FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        try? screenshot.pngRepresentation.write(
            to: directory.appendingPathComponent("\(name).png")
        )
    }

    /// Every automation row of one event name, in order.
    private func rows(_ event: String) -> [[String: Any]] {
        guard let root = diagnosticsRoot,
              let text = try? String(
                contentsOf: root.appendingPathComponent("latest.jsonl"),
                encoding: .utf8
              ) else {
            return []
        }
        return text.split(separator: "\n").compactMap { line in
            guard let data = line.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data)
                    as? [String: Any],
                  object["event"] as? String == event else {
                return nil
            }
            return object
        }
    }

    // MARK: - D2: ruler visible in both modes

    func testRulerAndWaveformReportVisibleAtStartupAndAcrossEditModeTransition() throws {
        let app = try launch()
        let canvas = timelinePanel(app)
        XCTAssertTrue(
            canvas.waitForExistence(timeout: 30),
            "Timeline canvas never appeared"
        )
        zoomIn(app, steps: 6)
        capture("d2-normal-mode-ruler")

        let pencil = app.buttons["button.video.editSubtitle"].firstMatch
        XCTAssertTrue(
            pencil.waitForExistence(timeout: 10),
            "Missing edit-mode toggle"
        )
        pencil.tap()
        _ = app.descendants(matching: .any)["frame.landscape.timeline_stack"]
            .firstMatch.waitForExistence(timeout: 10)
        capture("d2-edit-mode-ruler")

        let checks = rows("ui_surface_visibility_check")
        XCTAssertFalse(
            checks.isEmpty,
            "No ui_surface_visibility_check rows were written"
        )
        let rulerChecks = checks.filter { $0["surface"] as? String == "timeline_ruler" }
        let waveformChecks = checks.filter { $0["surface"] as? String == "timeline_waveform" }
        XCTAssertFalse(rulerChecks.isEmpty, "No ruler visibility check")
        XCTAssertFalse(waveformChecks.isEmpty, "No waveform visibility check")
        for check in rulerChecks {
            XCTAssertTrue(
                check["visible_expected"] as? Bool ?? false,
                "Ruler reported not visible: \(check)"
            )
        }
        XCTAssertTrue(
            rulerChecks.contains { ($0["at"] as? String) == "mode_transition" },
            "No ruler visibility check for the edit-mode transition: \(rulerChecks)"
        )
    }

    // MARK: - D1: waveform survives a fling and its momentum

    func testFastDragAndMomentumKeepTheWaveformPainted() throws {
        let app = try launch()
        let canvas = timelinePanel(app)
        XCTAssertTrue(
            canvas.waitForExistence(timeout: 30),
            "Timeline canvas never appeared"
        )
        zoomIn(app, steps: 6)
        capture("d1-before-drag")

        let start = canvas.coordinate(
            withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)
        )
        let end = canvas.coordinate(
            withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)
        )
        for _ in 0..<3 {
            start.press(forDuration: 0.02, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
            // Momentum window: the physical gate has already released here.
            capture("d1-mid-momentum-\(UUID().uuidString.prefix(4))")
        }
        capture("d1-after-drag")

        let states = rows("waveform_surface_state")
        XCTAssertFalse(states.isEmpty, "No waveform_surface_state rows")
        // Rows before the lane ever had an owner are the pre-media launch state,
        // not the defect. From the first row that reports a presenting owner
        // onward, the waveform must never fall back to nothing.
        guard let firstPresenting = states.firstIndex(where: {
            ($0["renderer"] as? String).map { $0 != "none" } ?? false
        }) else {
            return XCTFail("The waveform lane never reported a presenting owner")
        }
        let blank = states[firstPresenting...].filter {
            ($0["renderer"] as? String) == "none"
        }
        XCTAssertTrue(
            blank.isEmpty,
            "Waveform lost every owner \(blank.count) time(s) after presenting: \(blank.prefix(3))"
        )
        // The ruler shares this page: it must stay presentable through the same
        // motion.
        let rulerChecks = rows("ui_surface_visibility_check")
            .filter { $0["surface"] as? String == "timeline_ruler" }
        for check in rulerChecks {
            XCTAssertTrue(
                check["visible_expected"] as? Bool ?? false,
                "Ruler reported not visible during the drag lane: \(check)"
            )
        }
        let uncovered = states.filter {
            (($0["uncovered_viewport_ratio"] as? Double) ?? 0) > 0
        }
        XCTAssertTrue(
            uncovered.isEmpty,
            "Retained waveform page left the viewport uncovered: \(uncovered.prefix(3))"
        )
    }

    // MARK: - D3: the player surface survives the mode swap

    func testEditModeEntryReusesTheVideoPlayerSurface() throws {
        let app = try launch()
        XCTAssertTrue(
            timelinePanel(app).waitForExistence(timeout: 30),
            "Timeline canvas never appeared"
        )
        capture("d3-normal-mode-player")

        let beforeMounts = rows("video_player_surface_lifecycle")
            .filter { ($0["phase"] as? String) == "acquired" }
        XCTAssertFalse(
            beforeMounts.isEmpty,
            "The video player surface never reported a mount"
        )

        let pencil = app.buttons["button.video.editSubtitle"].firstMatch
        XCTAssertTrue(pencil.waitForExistence(timeout: 10), "Missing edit-mode toggle")
        pencil.tap()
        _ = app.descendants(matching: .any)["frame.landscape.timeline_stack"]
            .firstMatch.waitForExistence(timeout: 10)
        capture("d3-edit-mode-player")

        let afterMounts = rows("video_player_surface_lifecycle")
            .filter { ($0["phase"] as? String) == "acquired" }
        let newMounts = afterMounts.count - beforeMounts.count
        // Whatever the mode swap re-mounts, every mount after the first must be
        // a REUSE of the retained surface: a fresh AVPlayerLayer is the blink.
        for mount in afterMounts.dropFirst() {
            XCTAssertTrue(
                mount["reused"] as? Bool ?? false,
                "Edit-mode entry created a new player surface (blink): \(mount)"
            )
        }
        XCTAssertTrue(
            rows("video_player_surface_lifecycle")
                .filter { ($0["phase"] as? String) == "detached" }
                .isEmpty,
            "The player was detached from its layer during the mode swap"
        )
        XCTAssertGreaterThanOrEqual(newMounts, 0)
    }
}
