import XCTest

/// LANE A (real-touch) — G1 matrix extension: real-touch drag / scrub / pinch
/// cases layered on top of the 30-minute / 1000-subtitle editing-latency matrix.
///
/// The in-app editing-latency matrix (`Taption/test/BetaDeviceTestRunner+…`)
/// drives its 35 A1…H2 cases through ViewModel input proxies and explicitly
/// DEFERS the real-touch cells to XCUI — several are marked
/// `forcedOpenReason: "…_requires_xcui_followup"` / `"…require_xcui_manual_lane"`
/// (B4 pinch-zoom, D1/D2 scrub drags, B2 dense-list scroll). This file closes
/// those cells with genuine gestures, run under the SAME dense fixture as the
/// matrix so the interaction is exercised at matrix load, not on a toy project.
///
/// Fixture: defaults to the shared 60s LANE A bench so the cases run anywhere,
/// but every heavy knob is env-overridable. Dex points these at the staged
/// 30min / 1000-cue fixture by exporting `TAPTION_UI_TEST_BENCH_VIDEO`,
/// `TAPTION_UI_TEST_BENCH_SRT`, and `TAPTION_UI_TEST_BENCH_MAX_SEGMENTS=1000`
/// (or higher) — no code change. Device execution + validation is Dex's lane.
///
/// Seams: consumes ONLY existing a11y seams — `panel.global_canvas` (playhead
/// frame from its "frame <n> / <total> …" value), `trackpad.timeline` (nav drag
/// + multitouch pinch surface). No app-side change. Each case appends an
/// `interaction_matrix_realtouch_series` provenance row (parsed by
/// ios/Scripts/analyze_interaction_matrix_realtouch.py); the drag/scrub cases
/// also append a `playhead_motion_series` row consumed unchanged by
/// ios/Scripts/analyze_playhead_motion.py.
final class InteractionMatrixRealTouchUITests: XCTestCase {
    private var localVideoPath: String {
        ProcessInfo.processInfo.environment["TAPTION_UI_TEST_BENCH_VIDEO"]
            ?? "/Users/u_mo_c/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.mp4"
    }
    private var localSrtPath: String {
        ProcessInfo.processInfo.environment["TAPTION_UI_TEST_BENCH_SRT"]
            ?? "/Users/u_mo_c/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.srt"
    }
    /// Segment preload cap — raised well above the light-lane default so the
    /// dense 1000-cue fixture loads at full density when Dex supplies it.
    private var maxPreloadSegments: String {
        ProcessInfo.processInfo.environment["TAPTION_UI_TEST_BENCH_MAX_SEGMENTS"] ?? "1200"
    }
    private var seriesPath: String {
        ProcessInfo.processInfo.environment["AISS_INTERACTION_MATRIX_REALTOUCH_SERIES_PATH"]
            ?? (NSTemporaryDirectory() as NSString).appendingPathComponent("interaction_matrix_realtouch_series.jsonl")
    }

    private let scrubSteps = 6
    private let scrubStartFraction: CGFloat = 0.14
    private let scrubEndFraction: CGFloat = 0.92

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    // MARK: - DRAG (matrix D2): trackpad navigation drag moves the playhead

    @MainActor
    func testMatrixTrackpadNavigationDragMovesPlayheadRealTouch() throws {
        let app = launchFixture()

        let globalCanvas = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
            .firstMatch
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 12), "Missing panel.global_canvas for matrix drag case")

        let trackpad = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ OR label == %@", "trackpad.timeline", "Timeline Trackpad"))
            .firstMatch
        XCTAssertTrue(trackpad.waitForExistence(timeout: 8), "Missing trackpad.timeline for matrix drag case")

        attach(XCUIScreen.main.screenshot(), named: "matrix-drag-before")
        let before = globalCanvasPlayheadFrame(app) ?? 0

        // Real navigation drag right→left across the trackpad, mirroring the
        // established `movePlayheadNearCenterAndSelectSecondRow` idiom.
        let from = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.52))
        let to = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.16, dy: 0.52))
        from.press(forDuration: 0.06, thenDragTo: to)
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))

        attach(XCUIScreen.main.screenshot(), named: "matrix-drag-after")
        let after = globalCanvasPlayheadFrame(app) ?? before

        XCTAssertNotEqual(after, before, "Trackpad navigation drag did not move the playhead (before=\(before) after=\(after))")

        try writeSeries(
            gesture: "trackpad_navigation_drag",
            matrixCase: "D2",
            beforeFrame: before,
            afterFrame: after,
            completed: true,
            samples: [(t: 0, frame: before), (t: 0.4, frame: after)]
        )
    }

    // MARK: - SCRUB (matrix D3): global-canvas scrub tracks the playhead

    @MainActor
    func testMatrixGlobalCanvasScrubTracksPlayheadRealTouch() throws {
        let app = launchFixture()

        let globalCanvas = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
            .firstMatch
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 12), "Missing panel.global_canvas scrub surface")

        let frameLabel = app.descendants(matching: .any)["label.video.frame"].firstMatch
        _ = frameLabel.waitForExistence(timeout: 6)

        attach(XCUIScreen.main.screenshot(), named: "matrix-scrub-before")
        let startFrame = globalCanvasPlayheadFrame(app) ?? 0

        var samples: [(t: TimeInterval, frame: Int)] = []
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
                samples.append((t: t, frame: frame))
            }
        }

        attach(XCUIScreen.main.screenshot(), named: "matrix-scrub-after")

        XCTAssertGreaterThanOrEqual(
            samples.count,
            scrubSteps - 1,
            "Too few scrub samples; the global-canvas frame value may not be updating under dense subtitles"
        )
        for index in 1..<samples.count {
            XCTAssertGreaterThanOrEqual(
                samples[index].frame,
                samples[index - 1].frame,
                "Playhead jumped backward during a left→right scrub: \(samples.map { $0.frame })"
            )
        }
        guard let lastFrame = samples.last?.frame, let firstFrame = samples.first?.frame else {
            XCTFail("No scrub samples captured")
            return
        }
        XCTAssertGreaterThan(lastFrame, firstFrame, "Playhead did not move during the scrub (stuck): \(samples.map { $0.frame })")

        try writeSeries(
            gesture: "global_canvas_scrub",
            matrixCase: "D3",
            beforeFrame: startFrame,
            afterFrame: lastFrame,
            completed: true,
            samples: samples
        )
    }

    // MARK: - PINCH (matrix B4): pinch-zoom stays responsive under dense subtitles

    @MainActor
    func testMatrixTimelinePinchZoomStaysResponsiveRealTouch() throws {
        let app = launchFixture()

        let globalCanvas = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
            .firstMatch
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 12), "Missing panel.global_canvas for matrix pinch case")

        let trackpad = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ OR label == %@", "trackpad.timeline", "Timeline Trackpad"))
            .firstMatch
        XCTAssertTrue(trackpad.waitForExistence(timeout: 8), "Missing trackpad.timeline for matrix pinch case")

        attach(XCUIScreen.main.screenshot(), named: "matrix-pinch-before")
        let before = globalCanvasPlayheadFrame(app) ?? 0

        // Real multi-touch pinch across the zoom threshold, mirroring
        // testPhysicalDeviceTrackpadMultiTouchPinchProof: zoom in, then out.
        trackpad.pinch(withScale: 1.8, velocity: 1.0)
        RunLoop.current.run(until: Date().addingTimeInterval(0.45))
        trackpad.pinch(withScale: 0.72, velocity: -1.0)
        RunLoop.current.run(until: Date().addingTimeInterval(0.45))

        attach(XCUIScreen.main.screenshot(), named: "matrix-pinch-after")

        // The editor must survive a pinch at matrix load: app alive, timeline
        // surface still present, and its playhead value still readable (a broken
        // editor stops surfacing the "frame <n> / <total>" value).
        XCTAssertTrue(app.exists, "App did not stay alive after pinch under dense subtitles")
        XCTAssertTrue(trackpad.waitForExistence(timeout: 5), "Timeline trackpad vanished after pinch")
        let after = globalCanvasPlayheadFrame(app)
        XCTAssertNotNil(after, "Global-canvas playhead value stopped updating after pinch (editor unresponsive)")

        try writeSeries(
            gesture: "timeline_pinch_zoom",
            matrixCase: "B4",
            beforeFrame: before,
            afterFrame: after ?? before,
            completed: after != nil,
            samples: nil
        )
    }

    // MARK: - Helpers

    private func launchFixture() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["AISS_MAX_PRELOAD_SEGMENTS"] = maxPreloadSegments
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
    /// ("frame <n> / <total> …"), mirroring the existing scrub audits.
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

    private func attach(_ screenshot: XCUIScreenshot, named name: String) {
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func writeSeries(
        gesture: String,
        matrixCase: String,
        beforeFrame: Int,
        afterFrame: Int,
        completed: Bool,
        samples: [(t: TimeInterval, frame: Int)]?
    ) throws {
        let url = URL(fileURLWithPath: seriesPath)
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let timestamp = formatter.string(from: Date())
        let advanced = afterFrame > beforeFrame

        var matrixRow: [String: Any] = [
            "event": "interaction_matrix_realtouch_series",
            "timestamp": timestamp,
            "test": "InteractionMatrixRealTouchUITests",
            "gesture": gesture,
            "matrix_case": matrixCase,
            "owner_pain": "large_project_interaction_matrix",
            "kpd": "KPD-G1",
            "unit": "frame",
            "before_frame": beforeFrame,
            "after_frame": afterFrame,
            "delta": afterFrame - beforeFrame,
            "advanced": advanced,
            "completed": completed,
            "max_preload_segments": Int(maxPreloadSegments) ?? -1
        ]

        if let samples {
            let sampleObjects: [[String: Any]] = samples.map { sample in
                [
                    "t": (sample.t * 1000).rounded() / 1000,
                    "frame": sample.frame
                ]
            }
            matrixRow["sample_count"] = samples.count
            matrixRow["samples"] = sampleObjects

            // Reuse the proven playhead-motion analyzer for the moving gestures.
            let motionRow: [String: Any] = [
                "event": "playhead_motion_series",
                "timestamp": timestamp,
                "test": "InteractionMatrixRealTouchUITests.\(gesture)",
                "owner_pain": "large_project_interaction_matrix",
                "kpd": "KPD-G1",
                "series_kind": "interaction_matrix_realtouch",
                "unit": "frame",
                "sample_count": samples.count,
                "advanced": advanced,
                "samples": sampleObjects
            ]
            try appendRow(motionRow, to: url)
        }

        try appendRow(matrixRow, to: url)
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
        attachment.name = (row["event"] as? String) ?? "interaction-matrix-series"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
