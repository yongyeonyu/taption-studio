import XCTest

/// LANE A (real-touch) — OWNER PAIN #2: cut-boundary adjustment "안 됨" (KPD-199/201).
///
/// The cut-boundary handlers were proven function-level; the owner's remaining
/// complaint is the REAL GESTURE — dragging a ruler cut-boundary pin to a new
/// position and adding one by long-press. A function-level assertion cannot see
/// whether a genuine `press(forDuration:thenDragTo:)` on the live ruler actually
/// moves the on-screen pin.
///
/// This test launches the multi-clip fixture (which seeds cut boundaries at the
/// clip joins), then:
///   1. reads the owner model's cut-boundary frames through a test-only seam,
///   2. performs a REAL press-and-drag of that pin to a new x, and asserts its
///      anchored frame CHANGED (the boundary moved — the core complaint), and
///   3. long-presses an empty stretch of the ruler and asserts a NEW pin appears
///      (real-touch add).
/// Before/after positions are emitted as a `cut_boundary_drag_series` JSONL row
/// for ios/Scripts/analyze_cut_boundary_drag.py, and screenshots are attached.
///
/// Seam note: the ruler cut-boundary pins are `accessibilityHidden` in shipping
/// builds (Canvas paths). This test sets the internal, default-OFF flag
/// `AISS_EXPOSE_CUT_BOUNDARY_PIN_A11Y=1` (TimelineRulerCutBoundaryPinAccessibilityPolicy)
/// which surfaces each pin as `handle.cut_boundary_pin.<index>` with a
/// `frame <n> kind <exact|detected>` value. It changes NOTHING in release (never
/// set) and does not alter hit-testing — the drag still lands on the ruler's
/// gesture overlay, exactly as a user's finger would.
final class CutBoundaryDragUITests: XCTestCase {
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
    private var dragSeriesPath: String {
        ProcessInfo.processInfo.environment["AISS_CUT_BOUNDARY_DRAG_SERIES_PATH"]
            ?? (NSTemporaryDirectory() as NSString).appendingPathComponent("cut_boundary_drag_series.jsonl")
    }

    private let rulerGestureIdentifier = "debug.cut_boundary_ruler_gesture"
    private let modelStateIdentifier = "debug.cut_boundary_model_state"

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    /// rev433: synthetic automation begins navigation on the three real child
    /// surfaces. Owner real-touch remains the final tactile arbitration gate.
    @MainActor
    func testGlobalCanvasAcceptsPinchAndPanNavigation() throws {
        let app = launchFixture()
        let globalCanvas = largestGlobalCanvas(app)
        let stateProbe = activeTimelineProjection(app)
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 12), "Missing global-canvas navigation surface")
        XCTAssertTrue(stateProbe.waitForExistence(timeout: 12), "Missing timeline projection state probe")

        let beforePinch = timelineProjectionState(stateProbe)
        globalCanvas.pinch(withScale: 1.8, velocity: 1.0)
        XCTAssertTrue(
            waitForProjectionChange(stateProbe, from: beforePinch, timeout: 3),
            "Global-canvas pinch did not change the canonical timeline projection"
        )

        let beforePan = timelineProjectionState(stateProbe)
        let start = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.70, dy: 0.50))
        let end = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.40, dy: 0.50))
        start.press(forDuration: 0.08, thenDragTo: end)
        XCTAssertTrue(
            waitForProjectionChange(stateProbe, from: beforePan, timeout: 3),
            "Global-canvas drag did not change the canonical timeline projection"
        )
    }

    @MainActor
    func testRulerClipAndSubtitleSurfacesAcceptPinchAndPanNavigation() throws {
        let app = launchFixture()
        let ruler = activeRulerGesture(app)
        let clipSurface = app.descendants(matching: .any)["timeline.surface.waveform_panel"].firstMatch
        let subtitleSurface = app.descendants(matching: .any)["timeline.surface.subtitle_frame_track"].firstMatch
        let globalCanvas = largestGlobalCanvas(app)
        let stateProbe = activeTimelineProjection(app)
        let targets = [
            (name: "ruler", surface: ruler, panY: CGFloat(0.50)),
            (name: "subtitle", surface: subtitleSurface, panY: CGFloat(0.50)),
            (name: "global_canvas", surface: globalCanvas, panY: CGFloat(0.50)),
            // The filename rail intentionally owns clip selection/reordering.
            // Begin navigation in the lower visible clip/waveform body, which
            // is the clip lane's non-editing pan region.
            (name: "clip", surface: clipSurface, panY: CGFloat(0.85))
        ]
        for (name, surface, panY) in targets {
            XCTAssertTrue(surface.waitForExistence(timeout: 12), "Missing \(name) navigation surface")
            XCTAssertTrue(stateProbe.waitForExistence(timeout: 12), "Missing \(name) state probe")
            let beforePinch = timelineProjectionState(stateProbe)
            surface.pinch(withScale: 1.8, velocity: 1.0)
            XCTAssertTrue(
                waitForProjectionChange(stateProbe, from: beforePinch, timeout: 3),
                "\(name) pinch did not change timeline zoom/offset state"
            )
            let beforePan = timelineProjectionState(stateProbe)
            let start = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.70, dy: panY))
            let end = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.40, dy: panY))
            start.press(forDuration: 0.08, thenDragTo: end)
            XCTAssertTrue(
                waitForProjectionChange(stateProbe, from: beforePan, timeout: 3),
                "\(name) pan did not change timeline zoom/offset state"
            )
        }
        XCTAssertTrue(app.exists, "App terminated during surface pinch/pan navigation")
    }

    @MainActor
    func testCutBoundaryPinRealDragMovesBoundaryAndLongPressAdds() throws {
        let app = launchFixture()

        // DEX-203: `screen.editor` is a `.contain` container that does not
        // reliably surface as a queryable element; its child `panel.global_canvas`
        // does, so use it as the editor-ready seam.
        let editorReady = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(editorReady.waitForExistence(timeout: 15), "Editor not ready: panel.global_canvas missing")

        let rulerGesture = activeRulerGesture(app)
        XCTAssertTrue(
            rulerGesture.waitForExistence(timeout: 10),
            "Missing cut-boundary ruler gesture seam (expose flag off, or fixture not ready)"
        )
        let modelState = app.descendants(matching: .any)[modelStateIdentifier].firstMatch
        XCTAssertTrue(modelState.waitForExistence(timeout: 10), "Missing cut-boundary model-state seam")

        let beforeFrames = cutBoundaryModelFrames(app)
        XCTAssertFalse(beforeFrames.isEmpty, "Could not read frames from the model-state seam")

        let beforeScreenshot = XCUIScreen.main.screenshot()
        attach(beforeScreenshot, named: "cut-boundary-drag-before")

        let pinCountBefore = beforeFrames.count
        XCTAssertGreaterThanOrEqual(pinCountBefore, 1, "Expected at least one seeded cut boundary")

        // The multi-clip fixture keeps an exact boundary at the center of the
        // active ruler. Target the gesture-owning overlay itself; a pin element
        // may belong to a sibling retained render instance during transition.
        let appFrame = app.frame
        let rulerFrame = rulerGesture.frame
        let startOffsetX: CGFloat = 0.5
        let dragDeltaX: CGFloat = -140
        let startPoint = CGPoint(x: rulerFrame.midX, y: rulerFrame.midY)
        let start = rulerGesture.coordinate(
            withNormalizedOffset: CGVector(dx: startOffsetX, dy: 0.5)
        )
        let dragTarget = start.withOffset(CGVector(dx: dragDeltaX, dy: 0))
        attachDragGeometry(
            appFrame: appFrame,
            pinFrame: rulerFrame,
            startOffsetX: startOffsetX,
            resolvedStartPoint: startPoint,
            dragDeltaX: dragDeltaX,
            pinIsHittable: rulerGesture.isHittable
        )
        start.press(
            forDuration: 0.25,
            thenDragTo: dragTarget,
            withVelocity: .default,
            thenHoldForDuration: 0.3
        )

        // Assert the boundary MOVED: the first pin's anchored frame changed.
        let afterFrames = waitForModelFramesChange(app, from: beforeFrames, timeout: 5)
        XCTAssertNotEqual(
            afterFrames,
            beforeFrames,
            "No cut-boundary pin changed after a real drag (before=\(beforeFrames) after=\(afterFrames))"
        )
        let removedFrames = beforeFrames.filter { !afterFrames.contains($0) }
        let addedFrames = afterFrames.filter { !beforeFrames.contains($0) }
        XCTAssertEqual(removedFrames.count, 1, "Expected one moved source frame: \(removedFrames)")
        XCTAssertEqual(addedFrames.count, 1, "Expected one moved target frame: \(addedFrames)")
        if let before = removedFrames.first, let after = addedFrames.first {
            XCTAssertLessThan(
                after,
                before,
                "The synthesized ruler drag moved left, so its committed frame must decrease (before=\(before) after=\(after))"
            )
        }

        let afterScreenshot = XCUIScreen.main.screenshot()
        attach(afterScreenshot, named: "cut-boundary-drag-after")

        // Real gesture: long-press an empty stretch of the ruler to ADD a boundary.
        // The original edge location is empty after the pin moves inward, so it
        // is a deterministic add target that cannot collide with the moved pin.
        let addAnchor = app.coordinate(
            withNormalizedOffset: CGVector(
                dx: 0.5,
                dy: (startPoint.y - appFrame.minY) / max(appFrame.height, 1)
            )
        )
        addAnchor.press(forDuration: 0.7)

        let pinCountAfter = waitForModelFrameCount(app, greaterThan: pinCountBefore, timeout: 5)
        attach(XCUIScreen.main.screenshot(), named: "cut-boundary-after-add")
        XCTAssertGreaterThan(
            pinCountAfter,
            pinCountBefore,
            "Long-press on empty ruler did not add a cut boundary (before=\(pinCountBefore) after=\(pinCountAfter))"
        )

        try writeDragSeries(
            beforeFrame: removedFrames.first ?? -1,
            afterFrame: addedFrames.first ?? -1,
            pinCountBefore: pinCountBefore,
            pinCountAfter: pinCountAfter
        )
    }

    // MARK: - Helpers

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
        // Seed cut boundaries at the clip joins, force the editing gesture ON, and
        // surface the pins to the a11y tree for this test only.
        app.launchEnvironment["AISS_FORCE_NLE_MULTICLIP_FIXTURE"] = "1"
        app.launchEnvironment["AISS_TIMELINE_RULER_CUT_BOUNDARY_EDITING"] = "1"
        app.launchEnvironment["AISS_EXPOSE_CUT_BOUNDARY_PIN_A11Y"] = "1"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        installSystemDialogAllowMonitor()
        app.launch()
        return app
    }

    private func cutBoundaryModelFrames(_ app: XCUIApplication) -> [Int] {
        let state = app.descendants(matching: .any)[modelStateIdentifier].firstMatch
        guard state.exists else { return [] }
        return parseFramesValue(state.value)
    }

    private func activeRulerGesture(_ app: XCUIApplication) -> XCUIElement {
        let query = app.descendants(matching: .any).matching(identifier: rulerGestureIdentifier)
        var best = query.firstMatch
        var bestFrameCount = -1
        for index in 0..<query.count {
            let candidate = query.element(boundBy: index)
            if candidate.exists, candidate.isHittable, candidate.frame.width > 100 {
                let frameCount = parseFramesValue(candidate.value).count
                if frameCount >= bestFrameCount {
                    best = candidate
                    bestFrameCount = frameCount
                }
            }
        }
        return best
    }

    private func largestGlobalCanvas(_ app: XCUIApplication) -> XCUIElement {
        let query = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
        return query.allElementsBoundByIndex.max {
            ($0.frame.width * $0.frame.height) < ($1.frame.width * $1.frame.height)
        } ?? query.firstMatch
    }

    private func activeTimelineProjection(_ app: XCUIApplication) -> XCUIElement {
        let query = app.descendants(matching: .any)
            .matching(identifier: "diagnostic.timeline_projection.waveform_panel")
        return query.allElementsBoundByIndex.max {
            ($0.frame.width * $0.frame.height) < ($1.frame.width * $1.frame.height)
        } ?? query.firstMatch
    }

    private func timelineProjectionState(_ element: XCUIElement) -> String {
        "\(element.label)|\(String(describing: element.value))"
    }

    private func waitForProjectionChange(
        _ element: XCUIElement,
        from baseline: String,
        timeout: TimeInterval
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if timelineProjectionState(element) != baseline {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        } while Date() < deadline
        return timelineProjectionState(element) != baseline
    }

    private func parseFramesValue(_ rawValue: Any?) -> [Int] {
        String(describing: rawValue ?? "")
            .split(whereSeparator: { !$0.isNumber })
            .compactMap { Int($0) }
            .sorted()
    }

    private func waitForModelFrameCount(
        _ app: XCUIApplication,
        greaterThan baseline: Int,
        timeout: TimeInterval
    ) -> Int {
        let deadline = Date().addingTimeInterval(timeout)
        var latest = cutBoundaryModelFrames(app).count
        while Date() < deadline {
            latest = cutBoundaryModelFrames(app).count
            if latest > baseline { return latest }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return latest
    }

    private func waitForModelFramesChange(
        _ app: XCUIApplication,
        from beforeFrames: [Int],
        timeout: TimeInterval
    ) -> [Int] {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let current = cutBoundaryModelFrames(app)
            if current != beforeFrames { return current }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        return cutBoundaryModelFrames(app)
    }

    private func attach(_ screenshot: XCUIScreenshot, named name: String) {
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func attachDragGeometry(
        appFrame: CGRect,
        pinFrame: CGRect,
        startOffsetX: CGFloat,
        resolvedStartPoint: CGPoint,
        dragDeltaX: CGFloat,
        pinIsHittable: Bool
    ) {
        let payload: [String: Any] = [
            "app_frame": NSCoder.string(for: appFrame),
            "pin_frame": NSCoder.string(for: pinFrame),
            "pin_mid_x": pinFrame.midX,
            "start_offset_x": startOffsetX,
            "resolved_start_x": resolvedStartPoint.x,
            "resolved_start_y": resolvedStartPoint.y,
            "drag_delta_x": dragDeltaX,
            "pin_is_hittable": pinIsHittable,
            "drag_direction": dragDeltaX > 0 ? "right_inward" : "left_inward"
        ]
        guard let data = try? JSONSerialization.data(
            withJSONObject: payload,
            options: [.prettyPrinted, .sortedKeys]
        ) else { return }
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = "cut-boundary-drag-geometry"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func writeDragSeries(
        beforeFrame: Int,
        afterFrame: Int,
        pinCountBefore: Int,
        pinCountAfter: Int
    ) throws {
        let url = URL(fileURLWithPath: dragSeriesPath)
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let row: [String: Any] = [
            "event": "cut_boundary_drag_series",
            "timestamp": formatter.string(from: Date()),
            "test": "testCutBoundaryPinRealDragMovesBoundaryAndLongPressAdds",
            "owner_pain": "cut_boundary_pin_drag",
            "kpd": "KPD-199",
            "unit": "frame",
            "before_frame": beforeFrame,
            "after_frame": afterFrame,
            "moved": afterFrame != beforeFrame,
            "pin_count_before": pinCountBefore,
            "pin_count_after": pinCountAfter,
            "added": pinCountAfter > pinCountBefore
        ]
        let data = try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys])
        guard var line = String(data: data, encoding: .utf8) else { return }
        line.append("\n")
        if let existing = FileHandle(forWritingAtPath: dragSeriesPath) {
            existing.seekToEndOfFile()
            existing.write(Data(line.utf8))
            existing.closeFile()
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }

        let attachment = XCTAttachment(data: Data(line.utf8), uniformTypeIdentifier: "public.json")
        attachment.name = "cut-boundary-drag-series"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
