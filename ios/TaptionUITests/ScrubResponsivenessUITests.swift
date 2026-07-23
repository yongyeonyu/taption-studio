import XCTest

/// LANE A (real-touch) — OWNER PAIN #4: "동작속도/스크럽" — timeline scrub /
/// large-project responsiveness under a real drag.
///
/// A function-level test cannot see whether the on-screen playhead actually
/// TRACKS a finger dragging across the timeline, or whether it gets stuck /
/// lags. This test performs a stepped real `press(forDuration:thenDragTo:)`
/// scrub across the global-canvas timeline (`panel.global_canvas`) from left to
/// right, sampling the live playhead frame after each drag segment, and asserts
/// the frame tracks the drag: it advances monotonically across the scrub, is
/// never stuck for the whole gesture, and lands in the far region of the
/// timeline (near the drag target). The sampled frames are emitted as a
/// `playhead_motion_series` row (consumed unchanged by
/// ios/Scripts/analyze_playhead_motion.py) and a `scrub_responsiveness_series`
/// provenance row; screenshots are attached.
///
/// Seam note: consumes ONLY already-existing a11y seams. The tracked frame is
/// read from the `panel.global_canvas` a11y value ("frame <n> / <total> ...")
/// which is the PROVEN scrub-tracking signal the existing global-canvas-scrub
/// audits rely on; `label.video.frame` is captured alongside for cross-check.
/// No app-side change.
final class ScrubResponsivenessUITests: XCTestCase {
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
    private var seriesPath: String {
        ProcessInfo.processInfo.environment["AISS_SCRUB_RESPONSIVENESS_SERIES_PATH"]
            ?? (NSTemporaryDirectory() as NSString).appendingPathComponent("scrub_responsiveness_series.jsonl")
    }

    private let scrubSteps = 6
    private let scrubStartFraction: CGFloat = 0.14
    private let scrubEndFraction: CGFloat = 0.92

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    @MainActor
    func testTimelineScrubTracksPlayheadResponsively() throws {
        let app = launchFixture()

        // DEX-203: rely on panel.global_canvas (below) as the readiness seam;
        // `screen.editor` container does not reliably surface as an element.

        let globalCanvas = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
            .firstMatch
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 10), "Missing panel.global_canvas scrub surface")

        let frameLabel = app.descendants(matching: .any)["label.video.frame"].firstMatch
        _ = frameLabel.waitForExistence(timeout: 6)

        attach(XCUIScreen.main.screenshot(), named: "scrub-before")

        let startFrame = globalCanvasPlayheadFrame(app) ?? 0

        // Stepped real drag across the timeline, sampling after each segment so we
        // can prove the playhead TRACKS the finger rather than jumping/sticking.
        var samples: [(t: TimeInterval, frame: Int, videoFrame: Int?)] = []
        let startUptime = ProcessInfo.processInfo.systemUptime
        for step in 1...scrubSteps {
            let fromFraction = fraction(forStep: step - 1)
            let toFraction = fraction(forStep: step)
            let from = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: fromFraction, dy: 0.5))
            let to = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: toFraction, dy: 0.5))
            from.press(forDuration: 0.05, thenDragTo: to)
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
            let t = ProcessInfo.processInfo.systemUptime - startUptime
            if let frame = globalCanvasPlayheadFrame(app) {
                samples.append((t: t, frame: frame, videoFrame: parseCurrentFrame(frameLabel.label)))
            }
        }

        attach(XCUIScreen.main.screenshot(), named: "scrub-after")

        XCTAssertGreaterThanOrEqual(
            samples.count,
            scrubSteps - 1,
            "Too few scrub samples; the global-canvas frame value may not be updating"
        )

        // TRACKS: monotonic (never jumps backward across the left→right scrub).
        for index in 1..<samples.count {
            XCTAssertGreaterThanOrEqual(
                samples[index].frame,
                samples[index - 1].frame,
                "Playhead jumped backward during a left→right scrub: \(samples.map { $0.frame })"
            )
        }

        // Not stuck: the scrub produced real forward travel.
        guard let lastFrame = samples.last?.frame, let firstFrame = samples.first?.frame else {
            XCTFail("No scrub samples captured")
            return
        }
        XCTAssertGreaterThan(
            lastFrame,
            firstFrame,
            "Playhead did not move during the scrub (stuck): \(samples.map { $0.frame })"
        )

        // Lands near the drag target: dragging to ~92% of the timeline should put
        // the playhead in the far region. Read total from the video badge; the
        // check is loose to tolerate viewport zoom.
        if let total = parseTotalFrames(frameLabel.label), total > 0 {
            XCTAssertGreaterThan(
                lastFrame,
                Int(Double(total) * 0.4),
                "Scrub to ~92% did not land the playhead in the far region (last=\(lastFrame) total=\(total))"
            )
        }

        try writeSeries(samples, startFrame: startFrame)
    }

    @MainActor
    func testTimelineScrubEmitsRealInteractionMetric() throws {
        let app = launchFixture()
        let globalCanvas = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
            .firstMatch
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 10), "Missing scrub metric surface")

        let metric = XCTOSSignpostMetric(
            subsystem: "com.taption.perf",
            category: "interaction",
            name: "scrub"
        )
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        measure(metrics: [metric], options: options) {
            let start = globalCanvas.coordinate(
                withNormalizedOffset: CGVector(dx: scrubStartFraction, dy: 0.5)
            )
            let end = globalCanvas.coordinate(
                withNormalizedOffset: CGVector(dx: scrubEndFraction, dy: 0.5)
            )
            start.press(forDuration: 0.05, thenDragTo: end)
        }

        attach(XCUIScreen.main.screenshot(), named: "scrub-signpost-metric")
    }

    // MARK: - Helpers

    private func launchFixture() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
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

    private func fraction(forStep step: Int) -> CGFloat {
        let span = scrubEndFraction - scrubStartFraction
        return scrubStartFraction + span * CGFloat(step) / CGFloat(scrubSteps)
    }

    /// Reads the global-canvas playhead frame from its a11y value
    /// ("frame <n> / <total> ..."), mirroring the existing scrub audits.
    private func globalCanvasPlayheadFrame(_ app: XCUIApplication) -> Int? {
        let elements = app.descendants(matching: .any).matching(identifier: "panel.global_canvas")
        guard let value = elements.allElementsBoundByIndex
            .compactMap({ $0.value as? String })
            .first(where: { $0.contains("frame ") }) else {
            return nil
        }
        let pattern = #"frame\s+(\d+)\s*/"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)),
              let range = Range(match.range(at: 1), in: value) else {
            return nil
        }
        return Int(value[range])
    }

    private func parseCurrentFrame(_ label: String) -> Int? {
        let digits = label.drop { !$0.isNumber }.prefix { $0.isNumber }
        return Int(digits)
    }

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

    private func writeSeries(
        _ samples: [(t: TimeInterval, frame: Int, videoFrame: Int?)],
        startFrame: Int
    ) throws {
        let url = URL(fileURLWithPath: seriesPath)
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let sampleObjects: [[String: Any]] = samples.map { sample in
            var object: [String: Any] = [
                "t": (sample.t * 1000).rounded() / 1000,
                "frame": sample.frame
            ]
            if let videoFrame = sample.videoFrame {
                object["video_frame"] = videoFrame
            }
            return object
        }
        let advanced = (samples.last?.frame ?? 0) > (samples.first?.frame ?? 0)
        let timestamp = formatter.string(from: Date())
        let motionRow: [String: Any] = [
            "event": "playhead_motion_series",
            "timestamp": timestamp,
            "test": "testTimelineScrubTracksPlayheadResponsively",
            "owner_pain": "large_project_scrub_responsiveness",
            "kpd": "KPD-211",
            "series_kind": "scrub_responsiveness",
            "unit": "frame",
            "sample_count": samples.count,
            "advanced": advanced,
            "samples": sampleObjects
        ]
        let scrubRow: [String: Any] = [
            "event": "scrub_responsiveness_series",
            "timestamp": timestamp,
            "test": "testTimelineScrubTracksPlayheadResponsively",
            "owner_pain": "large_project_scrub_responsiveness",
            "kpd": "KPD-211",
            "unit": "frame",
            "start_frame": startFrame,
            "sample_count": samples.count,
            "advanced": advanced,
            "samples": sampleObjects
        ]
        try appendRow(motionRow, to: url)
        try appendRow(scrubRow, to: url)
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
        attachment.name = (row["event"] as? String) ?? "scrub-series"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
