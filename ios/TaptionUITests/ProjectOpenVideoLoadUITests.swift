import XCTest

/// LANE A (real-touch) — OWNER PAIN #3: "프로젝트 불러오면 영상 안 나와" — open a
/// saved project and the video does not appear / is not usable (KPD-197/203).
///
/// A function-level restore test can prove the project graph decodes, but it
/// cannot see whether the LIVE editor actually shows a loaded video with a
/// usable playhead. This test opens the multi-clip project fixture — the
/// owner-free launchable equivalent of a saved-project open (it drives the same
/// `nle_multiclip_forced_fixture` project-restore/mapping path that a real
/// project open uses) — and asserts the editor screen is present, the video
/// frame badge reports a POSITIVE total frame count (the video loaded, not a
/// blank preview), and the playhead is USABLE: tapping Play advances the frame.
/// A screenshot proves the non-blank video, and the sampled playhead frames are
/// emitted both as a `playhead_motion_series` row (consumed unchanged by
/// ios/Scripts/analyze_playhead_motion.py) and a `project_open_video_series`
/// provenance row.
///
/// Seam note: consumes ONLY already-existing a11y seams (`panel.global_canvas`
/// as the editor-ready seam, `label.video.frame` rendering "F <frame> / <total>",
/// `button.video.playPause`). No app-side change.
///
/// Blocker flagged for review: a fully real project-BROWSER open flow (tap a
/// saved entry in `projectBrowserSheet`) has no owner-free launch env that seeds
/// a saved project on disk, so this uses the closest launch-reproducible path —
/// the multi-clip project fixture. If a "preload+auto-open saved project" env is
/// added later, swap `launchProjectFixture()`'s env for it.
final class ProjectOpenVideoLoadUITests: XCTestCase {
    private var localVideoPath: String {
        ProcessInfo.processInfo.environment["TAPTION_UI_TEST_BENCH_VIDEO"]
            ?? "/Users/u_mo_c/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.mp4"
    }
    private var localSrtPath: String {
        ProcessInfo.processInfo.environment["TAPTION_UI_TEST_BENCH_SRT"]
            ?? "/Users/u_mo_c/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.srt"
    }
    private var seriesPath: String {
        ProcessInfo.processInfo.environment["AISS_PROJECT_OPEN_VIDEO_SERIES_PATH"]
            ?? (NSTemporaryDirectory() as NSString).appendingPathComponent("project_open_video_series.jsonl")
    }

    private let sampleCount = 12
    private let sampleIntervalSeconds: TimeInterval = 0.2

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
        attachLifecycle(stage: "setup_completed")
    }

    @MainActor
    func testOpeningProjectLoadsVideoAndPlayheadIsUsable() throws {
        attachLifecycle(stage: "before_app_launch")
        let app = launchProjectFixture()
        attachLifecycle(stage: "after_app_launch", app: app)

        // DEX-203: `screen.editor` is a `.contain` container that does not
        // reliably surface as a queryable element; its child `panel.global_canvas`
        // does, so use it as the editor-ready seam.
        let editorReady = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(editorReady.waitForExistence(timeout: 15), "Editor not ready: panel.global_canvas missing")
        attachLifecycle(stage: "editor_ready", app: app)

        let frameLabel = app.descendants(matching: .any)["label.video.frame"].firstMatch
        XCTAssertTrue(frameLabel.waitForExistence(timeout: 12), "Missing label.video.frame after project open")

        // Video LOADED proof: the frame badge reports a positive total.
        let totalFrames = waitForPositiveTotalFrames(frameLabel, timeout: 12)
        XCTAssertNotNil(
            totalFrames,
            "Video did not load after project open (total frames not positive): label=\(frameLabel.label)"
        )

        attach(XCUIScreen.main.screenshot(), named: "project-open-video-loaded")

        let playButton = app.descendants(matching: .any)["button.video.playPause"].firstMatch
        XCTAssertTrue(playButton.waitForExistence(timeout: 5), "Missing play button after project open")

        // Playhead USABLE proof: press Play and sample the frame advancing.
        playButton.tap()

        var samples: [(t: TimeInterval, frame: Int)] = []
        let startUptime = ProcessInfo.processInfo.systemUptime
        for _ in 0..<sampleCount {
            RunLoop.current.run(until: Date().addingTimeInterval(sampleIntervalSeconds))
            let t = ProcessInfo.processInfo.systemUptime - startUptime
            if let frame = parseCurrentFrame(frameLabel.label) {
                samples.append((t: t, frame: frame))
            }
        }

        XCTAssertGreaterThanOrEqual(
            samples.count,
            sampleCount - 2,
            "Too few playhead frame samples; the frame badge may not be updating after project open"
        )
        for index in 1..<samples.count {
            XCTAssertGreaterThanOrEqual(
                samples[index].frame,
                samples[index - 1].frame,
                "Playhead frame went backward after project open: \(samples.map { $0.frame })"
            )
        }
        if let first = samples.first, let last = samples.last {
            XCTAssertGreaterThan(
                last.frame,
                first.frame,
                "Playhead did not advance after project open (video loaded but not playable): \(samples.map { $0.frame })"
            )
        } else {
            XCTFail("No playhead frame samples captured after project open")
        }

        attach(XCUIScreen.main.screenshot(), named: "project-open-playhead-advanced")

        try writeSeries(samples, totalFrames: totalFrames ?? 0)
    }

    // MARK: - Helpers

    private func launchProjectFixture() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_MAX_PRELOAD_SEGMENTS"] = "40"
        app.launchEnvironment["AISS_PRELOAD_BUNDLED_SAMPLE"] = "1"
        app.launchEnvironment["AISS_PRELOAD_VIDEO_PATH"] = localVideoPath
        app.launchEnvironment["AISS_PRELOAD_SRT_PATH"] = localSrtPath
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        // Multi-clip project fixture: exercises the project-restore/mapping path.
        app.launchEnvironment["AISS_FORCE_NLE_MULTICLIP_FIXTURE"] = "1"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        installSystemDialogAllowMonitor()
        app.launch()
        return app
    }

    private func waitForPositiveTotalFrames(_ label: XCUIElement, timeout: TimeInterval) -> Int? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if label.exists, let total = parseTotalFrames(label.label), total > 0 {
                return total
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return (label.exists ? parseTotalFrames(label.label) : nil).flatMap { $0 > 0 ? $0 : nil }
    }

    /// "F <current> / <total>" -> current.
    private func parseCurrentFrame(_ label: String) -> Int? {
        let digits = label.drop { !$0.isNumber }.prefix { $0.isNumber }
        return Int(digits)
    }

    /// "F <current> / <total>" -> total (the integer after the slash).
    private func parseTotalFrames(_ label: String) -> Int? {
        guard let slashIndex = label.firstIndex(of: "/") else { return nil }
        let tail = label[label.index(after: slashIndex)...]
        let digits = tail.drop { !$0.isNumber }.prefix { $0.isNumber }
        return Int(digits)
    }

    private func attach(_ screenshot: XCUIScreenshot, named name: String) {
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func attachLifecycle(stage: String, app: XCUIApplication? = nil) {
        let payload: [String: Any] = [
            "event": "project_open_test_lifecycle",
            "stage": stage,
            "runner_pid": ProcessInfo.processInfo.processIdentifier,
            "app_state": app.map { String(describing: $0.state) } ?? "not_created",
            "timestamp": ISO8601DateFormatter().string(from: Date())
        ]
        guard let data = try? JSONSerialization.data(
            withJSONObject: payload,
            options: [.prettyPrinted, .sortedKeys]
        ) else { return }
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = "project-open-lifecycle-\(stage)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func writeSeries(_ samples: [(t: TimeInterval, frame: Int)], totalFrames: Int) throws {
        let url = URL(fileURLWithPath: seriesPath)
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
        let timestamp = formatter.string(from: Date())
        // Row 1: playhead_motion_series — consumed UNCHANGED by
        // ios/Scripts/analyze_playhead_motion.py (frame-advance verdict).
        let motionRow: [String: Any] = [
            "event": "playhead_motion_series",
            "timestamp": timestamp,
            "test": "testOpeningProjectLoadsVideoAndPlayheadIsUsable",
            "owner_pain": "project_open_video_load",
            "kpd": "KPD-197",
            "series_kind": "project_open_video",
            "unit": "frame",
            "sample_count": samples.count,
            "advanced": advanced,
            "samples": sampleObjects
        ]
        // Row 2: project_open_video_series — provenance (video loaded + advances).
        let projectRow: [String: Any] = [
            "event": "project_open_video_series",
            "timestamp": timestamp,
            "test": "testOpeningProjectLoadsVideoAndPlayheadIsUsable",
            "owner_pain": "project_open_video_load",
            "kpd": "KPD-197",
            "unit": "frame",
            "total_frames": totalFrames,
            "video_loaded": totalFrames > 0,
            "sample_count": samples.count,
            "advanced": advanced,
            "samples": sampleObjects
        ]
        try appendRow(motionRow, to: url)
        try appendRow(projectRow, to: url)
    }

    private func appendRow(_ row: [String: Any], to url: URL) throws {
        let data = try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys])
        guard var line = String(data: data, encoding: .utf8) else { return }
        line.append("\n")
        if let existing = FileHandle(forWritingAtPath: url.path) {
            existing.seekToEndOfFile()
            existing.write(Data(line.utf8))
            existing.closeFile()
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }
        let attachment = XCTAttachment(data: Data(line.utf8), uniformTypeIdentifier: "public.json")
        attachment.name = (row["event"] as? String) ?? "project-open-series"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
