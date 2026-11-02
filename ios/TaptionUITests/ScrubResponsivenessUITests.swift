import XCTest

/// LANE A (real-touch) — OWNER PAIN #4: "동작속도/스크럽" — timeline scrub /
/// large-project responsiveness under a real drag, under the absolute
/// fixed-center playhead contract (owner 2026-07-25).
///
/// The global canvas is the full-duration overview strip, so its touch map is
/// absolute: dragging right seeks forward. The main-timeline playhead must
/// meanwhile stay pinned at one center X while ruler/waveform/clip/subtitle
/// content translates beneath it. This test performs a stepped real
/// `press(forDuration:thenDragTo:)` scrub across `panel.global_canvas`,
/// sampling the live playhead frame after each segment, and asserts the model
/// frame tracks the overview drag (monotonic, not stuck, lands in the far
/// region) AND the visible timeline playhead X never leaves the viewport
/// center. The sampled frames are emitted as a `playhead_motion_series` row
/// (consumed unchanged by ios/Scripts/analyze_playhead_motion.py) and a
/// `scrub_responsiveness_series` provenance row; screenshots are attached.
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

        let globalCanvas = largestGlobalCanvas(app)
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 10), "Missing panel.global_canvas scrub surface")

        let frameLabel = app.descendants(matching: .any)["label.video.frame"].firstMatch
        let hasFrameLabel = frameLabel.waitForExistence(timeout: 6)

        attach(XCUIScreen.main.screenshot(), named: "scrub-before")

        let startFrame = globalCanvasPlayheadFrame(app) ?? 0

        // Stepped real drag across the overview strip, sampling after each
        // segment so we can prove the model frame tracks the absolute overview
        // touch while the main-timeline playhead stays pinned at center.
        var samples: [(t: TimeInterval, frame: Int, videoFrame: Int?)] = []
        var sampleTargetFractions: [CGFloat] = []
        var centerSamples: [(playheadX: Double, viewportWidth: Double)] = []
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
                samples.append((
                    t: t,
                    frame: frame,
                    videoFrame: hasFrameLabel ? parseCurrentFrame(frameLabel.label) : nil
                ))
                sampleTargetFractions.append(toFraction)
            }
            if let playheadX = timelineProjectionValue(
                app,
                identifier: "diagnostic.timeline_projection.waveform_panel",
                key: "playhead"
            ),
            let viewportWidth = timelineProjectionValue(
                app,
                identifier: "diagnostic.timeline_projection.waveform_panel",
                key: "viewport"
            ) {
                centerSamples.append((playheadX: playheadX, viewportWidth: viewportWidth))
            }
        }

        attach(XCUIScreen.main.screenshot(), named: "scrub-after")

        // Absolute fixed-center contract: the visible timeline playhead X must
        // stay at the shared viewport center for every sampled scrub step.
        XCTAssertGreaterThanOrEqual(
            centerSamples.count,
            scrubSteps - 1,
            "Too few playhead-center projection samples; the diagnostic seam may be missing"
        )
        for sample in centerSamples {
            XCTAssertEqual(
                sample.playheadX,
                sample.viewportWidth / 2,
                accuracy: 1.5,
                "Visible playhead left the fixed center during an overview scrub: \(centerSamples)"
            )
        }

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
        let totalFrames = hasFrameLabel
            ? parseTotalFrames(frameLabel.label)
            : globalCanvasTotalFrames(app)
        if let total = totalFrames, total > 0 {
            let framesPerPoint = Double(total) / max(1, Double(globalCanvas.frame.width))
            let fingerCoordinateToleranceFrames = max(
                2,
                Int(ceil(framesPerPoint * 3))
            )
            for (sample, targetFraction) in zip(samples, sampleTargetFractions) {
                let expectedFrame = Int(
                    (Double(total) * Double(targetFraction)).rounded()
                )
                XCTAssertLessThanOrEqual(
                    abs(sample.frame - expectedFrame),
                    fingerCoordinateToleranceFrames,
                    "Global canvas frame did not follow the finger position: expected=\(expectedFrame) actual=\(sample.frame) tolerance=\(fingerCoordinateToleranceFrames)"
                )
            }
            XCTAssertGreaterThan(
                lastFrame,
                Int(Double(total) * 0.4),
                "Scrub to ~92% did not land the playhead in the far region (last=\(lastFrame) total=\(total))"
            )
        }

        try writeSeries(samples, startFrame: startFrame)
    }

    @MainActor
    func testZoomedTimelineTouchKeepsVisiblePlayheadSynchronized() throws {
        let app = launchFixture()
        let globalCanvas = largestGlobalCanvas(app)
        let waveformSurface = app.descendants(matching: .any)
            .matching(identifier: "timeline.surface.waveform_panel")
            .firstMatch

        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 10), "Missing global-canvas frame seam")
        XCTAssertTrue(waveformSurface.waitForExistence(timeout: 10), "Missing waveform direct-touch surface")

        let trackpad = app.descendants(matching: .any)
            .matching(
                NSPredicate(
                    format: "identifier == %@ OR label == %@",
                    "trackpad.timeline",
                    "Timeline Trackpad"
                )
            )
            .firstMatch
        XCTAssertTrue(trackpad.waitForExistence(timeout: 10), "Missing timeline trackpad for zoomed touch proof")
        for _ in 0..<3 {
            trackpad.pinch(withScale: 1.8, velocity: 1)
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
            if let range = globalCanvasViewportPercentRange(app),
               range.upperBound - range.lowerBound < 100 {
                break
            }
        }

        guard let viewportRange = globalCanvasViewportPercentRange(app) else {
            XCTFail("Missing zoomed viewport range in global-canvas accessibility value")
            return
        }
        XCTAssertLessThan(
            viewportRange.upperBound - viewportRange.lowerBound,
            100,
            "Real timeline pinch must leave fit-to-view before the direct-touch proof"
        )
        guard let timelineViewportWidth = timelineProjectionValue(
            app,
            identifier: "diagnostic.timeline_projection.waveform_panel",
            key: "viewport"
        ),
        let projectionElement = timelineProjectionElement(
            app,
            identifier: "diagnostic.timeline_projection.waveform_panel"
        ) else {
            XCTFail("Missing zoomed waveform projection seam")
            return
        }
        let timelineLeadingInset = max(
            0,
            Double(app.frame.width) - timelineViewportWidth
        )
        let waveformTopY = projectionElement.frame.minY
        let waveformBottomY = globalCanvas.frame.minY
        XCTAssertGreaterThan(
            waveformBottomY,
            waveformTopY,
            "Global canvas must follow the waveform band for direct-touch targeting"
        )
        let scrubScreenY = waveformTopY + (waveformBottomY - waveformTopY) * 0.35
        let scrubNormalizedY = scrubScreenY / max(1, app.frame.height)

        attach(XCUIScreen.main.screenshot(), named: "zoomed-touch-before")

        // Absolute fixed-center contract: a zoomed direct timeline touch is a
        // content grab. Dragging the finger LEFT moves later content under the
        // pinned center playhead, so the model frame advances while the visible
        // playhead X and the content offset carry the motion. Drag right→left.
        var samples: [(frame: Int, playheadX: Double, offsetX: Double)] = []
        for step in 1...scrubSteps {
            let fromFraction = fraction(forStep: scrubSteps - step + 1)
            let toFraction = fraction(forStep: scrubSteps - step)
            let from = app.coordinate(
                withNormalizedOffset: CGVector(dx: fromFraction, dy: scrubNormalizedY)
            )
            let to = app.coordinate(
                withNormalizedOffset: CGVector(dx: toFraction, dy: scrubNormalizedY)
            )
            from.press(forDuration: 0.05, thenDragTo: to)
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))

            guard let frame = globalCanvasPlayheadFrame(app),
                  let playheadX = timelineProjectionValue(
                    app,
                    identifier: "diagnostic.timeline_projection.waveform_panel",
                    key: "playhead"
                  ),
                  let offsetX = timelineProjectionValue(
                    app,
                    identifier: "diagnostic.timeline_projection.waveform_panel",
                    key: "offset"
                  ) else {
                XCTFail("Missing zoomed direct-touch frame/playhead projection at step \(step)")
                return
            }
            samples.append((frame: frame, playheadX: playheadX, offsetX: offsetX))
        }

        attach(XCUIScreen.main.screenshot(), named: "zoomed-touch-after")
        try writeZoomedTouchSeries(
            samples,
            viewportRange: viewportRange,
            viewportWidth: timelineViewportWidth,
            leadingInset: timelineLeadingInset,
            scrubScreenY: Double(scrubScreenY)
        )
        XCTAssertEqual(samples.count, scrubSteps)
        for index in 1..<samples.count {
            XCTAssertGreaterThanOrEqual(
                samples[index].frame,
                samples[index - 1].frame,
                "Leftward zoomed content grab moved the model frame backward"
            )
        }
        guard let firstSample = samples.first, let lastSample = samples.last else {
            XCTFail("No zoomed direct-touch samples captured")
            return
        }
        XCTAssertGreaterThan(
            lastSample.frame,
            firstSample.frame,
            "Zoomed content grab did not advance the frame (stuck): \(samples.map { $0.frame })"
        )
        // The playhead never leaves the shared center X; the content offset is
        // what travels (leftward grab -> later content -> offset decreases).
        for sample in samples {
            XCTAssertEqual(
                sample.playheadX,
                timelineViewportWidth / 2,
                accuracy: 1.5,
                "Visible playhead left the fixed center during a zoomed content grab; sample=\(sample)"
            )
        }
        XCTAssertLessThan(
            lastSample.offsetX,
            firstSample.offsetX - 1,
            "Timeline content did not translate beneath the fixed playhead: \(samples)"
        )
    }

    @MainActor
    func testTimelineScrubEmitsRealInteractionMetric() throws {
        let app = launchFixture()
        let globalCanvas = largestGlobalCanvas(app)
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

    private func largestGlobalCanvas(_ app: XCUIApplication) -> XCUIElement {
        let query = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
        return query.allElementsBoundByIndex.max {
            ($0.frame.width * $0.frame.height) < ($1.frame.width * $1.frame.height)
        } ?? query.firstMatch
    }

    private func launchFixture() -> XCUIApplication {
        let app = XCUIApplication()
        app.suppressCoreTutorialForUITests()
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
        guard let value = globalCanvasFrameValue(app) else { return nil }
        let pattern = #"frame\s+(\d+)\s*/"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)),
              let range = Range(match.range(at: 1), in: value) else {
            return nil
        }
        return Int(value[range])
    }

    private func globalCanvasTotalFrames(_ app: XCUIApplication) -> Int? {
        guard let value = globalCanvasFrameValue(app) else { return nil }
        let pattern = #"/\s*(\d+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)),
              let range = Range(match.range(at: 1), in: value) else {
            return nil
        }
        return Int(value[range])
    }

    private func globalCanvasFrameValue(_ app: XCUIApplication) -> String? {
        app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
            .allElementsBoundByIndex
            .compactMap { $0.value as? String }
            .first { $0.contains("frame ") }
    }

    private func globalCanvasViewportPercentRange(_ app: XCUIApplication) -> Range<Int>? {
        guard let value = globalCanvasFrameValue(app) else { return nil }
        let pattern = #"viewport\s+(\d+)-(\d+)\s+percent"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)),
              let lowerRange = Range(match.range(at: 1), in: value),
              let upperRange = Range(match.range(at: 2), in: value),
              let lower = Int(value[lowerRange]),
              let upper = Int(value[upperRange]) else {
            return nil
        }
        return lower..<upper
    }

    private func timelineProjectionValue(
        _ app: XCUIApplication,
        identifier: String,
        key: String
    ) -> Double? {
        guard let element = timelineProjectionElement(app, identifier: identifier) else {
            return nil
        }
        let value = (element.value as? String) ?? ""
        let raw: String
        if value.contains("viewport=") {
            raw = value
        } else if let separator = element.label.range(of: " | ") {
            raw = String(element.label[separator.upperBound...])
        } else {
            return nil
        }
        for component in raw.split(separator: ";") {
            let pair = component.split(separator: "=", maxSplits: 1)
            if pair.count == 2, pair[0] == Substring(key) {
                return Double(pair[1])
            }
        }
        return nil
    }

    private func timelineProjectionElement(
        _ app: XCUIApplication,
        identifier: String
    ) -> XCUIElement? {
        let elements = app.descendants(matching: .any).matching(identifier: identifier)
        for element in elements.allElementsBoundByIndex {
            let value = (element.value as? String) ?? ""
            if value.contains("viewport=") || element.label.contains("viewport=") {
                return element
            }
        }
        return nil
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

    private func writeZoomedTouchSeries(
        _ samples: [(frame: Int, playheadX: Double, offsetX: Double)],
        viewportRange: Range<Int>,
        viewportWidth: Double,
        leadingInset: Double,
        scrubScreenY: Double
    ) throws {
        let row: [String: Any] = [
            "event": "zoomed_direct_touch_playhead_series",
            "timestamp": ISO8601DateFormatter().string(from: Date()),
            "test": "testZoomedTimelineTouchKeepsVisiblePlayheadSynchronized",
            "contract": "fixed_center_playhead",
            "viewport_percent_start": viewportRange.lowerBound,
            "viewport_percent_end": viewportRange.upperBound,
            "viewport_width": (viewportWidth * 100).rounded() / 100,
            "timeline_leading_inset": (leadingInset * 100).rounded() / 100,
            "scrub_screen_y": (scrubScreenY * 100).rounded() / 100,
            "sample_count": samples.count,
            "samples": samples.map {
                [
                    "frame": $0.frame,
                    "playhead_x": ($0.playheadX * 100).rounded() / 100,
                    "content_offset_x": ($0.offsetX * 100).rounded() / 100
                ]
            }
        ]
        try appendRow(row, to: URL(fileURLWithPath: seriesPath))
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
