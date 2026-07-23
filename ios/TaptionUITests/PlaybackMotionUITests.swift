import XCTest

/// LANE A (real-touch) — OWNER PAIN #1: playback freeze (KPD-211).
///
/// A function-level assertion can prove the playback clock model ticks, but it
/// cannot see whether the LIVE UI actually moves and stays responsive on a real
/// device. This test taps the real Play control, then samples the on-screen
/// playhead FRAME (the `label.video.frame` accessibility label, which renders
/// "F <currentFrame> / <totalFrames>" and advances every playback tick) over
/// ~2.4s to prove the playhead ADVANCES — catching a freeze where the video
/// clock is stuck while the app claims to be playing. It also taps the transport
/// play/pause control mid-session and asserts its state toggles, proving the UI
/// is not frozen (the second half of the KPD-211 complaint). The sampled series
/// is emitted as a `playhead_motion_series` diagnostics JSONL row for
/// ios/Scripts/analyze_playhead_motion.py to consume, and screenshots are
/// attached for visual proof.
///
/// Seam note: this consumes the ALREADY-EXISTING `label.video.frame` a11y label
/// (ios/Taption/UI/Release/VideoPlayerPanelOverlays.swift) — no app-side debug
/// seam was added, so there is zero release-build impact and the KPD-211 spine
/// render path is untouched.
final class PlaybackMotionUITests: XCTestCase {
    private var localVideoPath: String {
        ProcessInfo.processInfo.environment["TAPTION_UI_TEST_BENCH_VIDEO"]
            ?? repositoryPerformanceFixturePath("taption-perf-30m.mp4")
    }
    private var localSrtPath: String {
        ProcessInfo.processInfo.environment["TAPTION_UI_TEST_BENCH_SRT"]
            ?? repositoryPerformanceFixturePath("taption-perf-30m.srt")
    }
    private func repositoryPerformanceFixturePath(_ name: String) -> String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Reports/Fixtures/Performance/\(name)")
            .path
    }
    private var motionSeriesPath: String {
        ProcessInfo.processInfo.environment["AISS_PLAYHEAD_MOTION_SERIES_PATH"]
            ?? (NSTemporaryDirectory() as NSString).appendingPathComponent("playhead_motion_series.jsonl")
    }

    private let sampleCount = 12
    private let sampleIntervalSeconds: TimeInterval = 0.2

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    @MainActor
    func testPlaybackPlayheadAdvancesAndUIResponsive() throws {
        let app = launchFixture()

        // DEX-203: `screen.editor` is a `.contain` container that does not
        // reliably surface as a queryable element; its child `panel.global_canvas`
        // does, so use it as the editor-ready seam.
        let editorReady = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(editorReady.waitForExistence(timeout: 15), "Editor not ready: panel.global_canvas missing")

        // Live playhead-frame seam: renders "F <currentFrame> / <totalFrames>".
        let frameLabel = app.descendants(matching: .any)["label.video.frame"].firstMatch
        XCTAssertTrue(frameLabel.waitForExistence(timeout: 8), "Missing label.video.frame playhead seam")

        let playButton = app.descendants(matching: .any)["button.video.playPause"].firstMatch
        XCTAssertTrue(playButton.waitForExistence(timeout: 5), "Missing play button")

        let beforeScreenshot = XCUIScreen.main.screenshot()
        attach(beforeScreenshot, named: "playback-motion-before-play")

        // Real touch: press Play.
        playButton.tap()

        // Sample the live playhead frame over time to build the motion series.
        var samples: [(t: TimeInterval, frame: Int)] = []
        let startUptime = ProcessInfo.processInfo.systemUptime
        for _ in 0..<sampleCount {
            RunLoop.current.run(until: Date().addingTimeInterval(sampleIntervalSeconds))
            let t = ProcessInfo.processInfo.systemUptime - startUptime
            if let frame = parseFrame(frameLabel.label) {
                samples.append((t: t, frame: frame))
            }
        }

        XCTAssertGreaterThanOrEqual(
            samples.count,
            sampleCount - 2,
            "Too few playhead frame samples captured; the frame seam may not be updating"
        )

        // Monotonic (non-decreasing) — the playhead must never jump backward.
        for index in 1..<samples.count {
            XCTAssertGreaterThanOrEqual(
                samples[index].frame,
                samples[index - 1].frame,
                "Playhead frame went backward: \(samples.map { $0.frame })"
            )
        }

        // Overall advance — catches the KPD-211 freeze (frame stuck while playing).
        if let first = samples.first, let last = samples.last {
            XCTAssertGreaterThan(
                last.frame,
                first.frame,
                "Playhead did not advance during playback (frozen): \(samples.map { $0.frame })"
            )
        } else {
            XCTFail("No playhead frame samples captured")
        }

        // Responsiveness proof: while playing the transport control reads the
        // pause glyph "||" (or "Pause"). Tapping it must flip to the play glyph
        // "▶" (or "Play") — proving the UI is live, not frozen. If the app were
        // frozen the tap would not register.
        XCTAssertTrue(
            waitForLabel(playButton, equalsAny: ["||", "Pause"], timeout: 3),
            "Play/pause control did not read the playing (pause) state during playback (label=\(playButton.label))"
        )
        playButton.tap()
        XCTAssertTrue(
            waitForLabel(playButton, equalsAny: ["▶", "▶︎", "Play"], timeout: 3),
            "Play/pause control did not toggle to the paused (play) state after mid-playback tap (label=\(playButton.label))"
        )

        let afterScreenshot = XCUIScreen.main.screenshot()
        attach(afterScreenshot, named: "playback-motion-after-samples")

        try writeMotionSeries(samples)
    }

    // MARK: - Helpers

    private func launchFixture() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_MAX_PRELOAD_SEGMENTS"] = "40"
        app.launchEnvironment["AISS_PRELOAD_BUNDLED_SAMPLE"] = "1"
        app.launchEnvironment["AISS_PRELOAD_VIDEO_PATH"] = localVideoPath
        app.launchEnvironment["AISS_PRELOAD_SRT_PATH"] = localSrtPath
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        installSystemDialogAllowMonitor()
        app.launch()
        return app
    }

    /// Extracts the leading integer from a "F <currentFrame> / <totalFrames>" label.
    private func parseFrame(_ label: String) -> Int? {
        let digits = label.drop { !$0.isNumber }.prefix { $0.isNumber }
        return Int(digits)
    }

    private func waitForLabel(
        _ element: XCUIElement,
        equals expected: String,
        timeout: TimeInterval
    ) -> Bool {
        waitForLabel(element, equalsAny: [expected], timeout: timeout)
    }

    /// DEX-206: the play/pause control's accessibility label is the transport
    /// GLYPH (`||` while playing, `▶` while paused) — locale-independent but not
    /// the English words. Accept the glyph and the word so the assertion is
    /// stable across representations.
    private func waitForLabel(
        _ element: XCUIElement,
        equalsAny expected: [String],
        timeout: TimeInterval
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if element.exists && expected.contains(element.label) {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        return element.exists && expected.contains(element.label)
    }

    private func attach(_ screenshot: XCUIScreenshot, named name: String) {
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Emits one `playhead_motion_series` JSONL row so the analyzer + pull tools
    /// can consume the same series the in-test assertions checked.
    private func writeMotionSeries(_ samples: [(t: TimeInterval, frame: Int)]) throws {
        let url = URL(fileURLWithPath: motionSeriesPath)
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let sampleObjects: [[String: Any]] = samples.map { sample in
            ["t": (sample.t * 1000).rounded() / 1000, "frame": sample.frame]
        }
        let advanced = (samples.last?.frame ?? 0) > (samples.first?.frame ?? 0)
        let row: [String: Any] = [
            "event": "playhead_motion_series",
            "timestamp": formatter.string(from: Date()),
            "test": "testPlaybackPlayheadAdvancesAndUIResponsive",
            "owner_pain": "playback_playhead_follow",
            "kpd": "KPD-211",
            "unit": "frame",
            "sample_count": samples.count,
            "advanced": advanced,
            "samples": sampleObjects
        ]
        let data = try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys])
        guard var line = String(data: data, encoding: .utf8) else { return }
        line.append("\n")
        if let existing = FileHandle(forWritingAtPath: motionSeriesPath) {
            existing.seekToEndOfFile()
            existing.write(Data(line.utf8))
            existing.closeFile()
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }

        let attachment = XCTAttachment(data: Data(line.utf8), uniformTypeIdentifier: "public.json")
        attachment.name = "playhead-motion-series"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
