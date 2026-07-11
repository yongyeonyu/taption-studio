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
///   1. reads the anchored frame of the first ruler cut-boundary pin,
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
            ?? "/Users/u_mo_c/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.mp4"
    }
    private var localSrtPath: String {
        ProcessInfo.processInfo.environment["TAPTION_UI_TEST_BENCH_SRT"]
            ?? "/Users/u_mo_c/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.srt"
    }
    private var dragSeriesPath: String {
        ProcessInfo.processInfo.environment["AISS_CUT_BOUNDARY_DRAG_SERIES_PATH"]
            ?? (NSTemporaryDirectory() as NSString).appendingPathComponent("cut_boundary_drag_series.jsonl")
    }

    private let pinIdentifierPrefix = "handle.cut_boundary_pin."

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    @MainActor
    func testCutBoundaryPinRealDragMovesBoundaryAndLongPressAdds() throws {
        let app = launchFixture()

        // DEX-203: `screen.editor` is a `.contain` container that does not
        // reliably surface as a queryable element; its child `panel.global_canvas`
        // does, so use it as the editor-ready seam.
        let editorReady = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(editorReady.waitForExistence(timeout: 15), "Editor not ready: panel.global_canvas missing")

        let firstPin = app.descendants(matching: .any)[pinIdentifierPrefix + "0"].firstMatch
        XCTAssertTrue(
            firstPin.waitForExistence(timeout: 10),
            "Missing ruler cut-boundary pin (expose flag off, or the multi-clip fixture seeded no boundaries)"
        )

        let beforeFrame = parseFrame(String(describing: firstPin.value ?? ""))
        XCTAssertNotNil(beforeFrame, "Could not read the pin's anchored frame from its a11y value")

        let beforeScreenshot = XCUIScreen.main.screenshot()
        attach(beforeScreenshot, named: "cut-boundary-drag-before")

        let pinCountBefore = cutBoundaryPinCount(app)
        XCTAssertGreaterThanOrEqual(pinCountBefore, 1, "Expected at least one seeded cut boundary")

        // Real gesture: press-and-drag the pin to the right. A brief press (not a
        // stationary long-press) commits a MOVE through the ruler's drag gesture.
        // DEX-206: the earlier short drag left the frame unchanged (100->100).
        // Arm with a longer press, drag farther, and HOLD at the end so the
        // SwiftUI DragGesture.onEnded fires with the moved location (a bare
        // thenDragTo can end before the tracked move commits).
        let start = firstPin.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let dragTarget = start.withOffset(CGVector(dx: 140, dy: 0))
        start.press(
            forDuration: 0.25,
            thenDragTo: dragTarget,
            withVelocity: .default,
            thenHoldForDuration: 0.3
        )

        // Assert the boundary MOVED: the first pin's anchored frame changed.
        let afterFrame = waitForPinFrameChange(firstPin, from: beforeFrame, timeout: 5)
        XCTAssertNotNil(afterFrame, "Cut-boundary pin frame did not change after a real drag (boundary stuck)")
        if let before = beforeFrame, let after = afterFrame {
            XCTAssertGreaterThan(
                after,
                before,
                "Dragging the pin right should increase its anchored frame (before=\(before) after=\(after))"
            )
        }

        let afterScreenshot = XCUIScreen.main.screenshot()
        attach(afterScreenshot, named: "cut-boundary-drag-after")

        // Real gesture: long-press an empty stretch of the ruler to ADD a boundary.
        let addAnchor = firstPin.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .withOffset(CGVector(dx: 150, dy: 0))
        addAnchor.press(forDuration: 0.7)

        let pinCountAfter = waitForPinCount(app, greaterThan: pinCountBefore, timeout: 5)
        attach(XCUIScreen.main.screenshot(), named: "cut-boundary-after-add")
        XCTAssertGreaterThan(
            pinCountAfter,
            pinCountBefore,
            "Long-press on empty ruler did not add a cut boundary (before=\(pinCountBefore) after=\(pinCountAfter))"
        )

        try writeDragSeries(
            beforeFrame: beforeFrame ?? -1,
            afterFrame: afterFrame ?? (beforeFrame ?? -1),
            pinCountBefore: pinCountBefore,
            pinCountAfter: pinCountAfter
        )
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

    private func cutBoundaryPinCount(_ app: XCUIApplication) -> Int {
        let predicate = NSPredicate(format: "identifier BEGINSWITH %@", pinIdentifierPrefix)
        return app.descendants(matching: .any).matching(predicate).count
    }

    private func waitForPinCount(
        _ app: XCUIApplication,
        greaterThan baseline: Int,
        timeout: TimeInterval
    ) -> Int {
        let deadline = Date().addingTimeInterval(timeout)
        var latest = cutBoundaryPinCount(app)
        while Date() < deadline {
            latest = cutBoundaryPinCount(app)
            if latest > baseline { return latest }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return latest
    }

    private func waitForPinFrameChange(
        _ pin: XCUIElement,
        from beforeFrame: Int?,
        timeout: TimeInterval
    ) -> Int? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if pin.exists, let current = parseFrame(String(describing: pin.value ?? "")) {
                if current != beforeFrame { return current }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        if pin.exists { return parseFrame(String(describing: pin.value ?? "")) }
        return nil
    }

    /// Extracts the first integer from a "frame <n> kind <k>" a11y value.
    private func parseFrame(_ value: String) -> Int? {
        let digits = value.drop { !$0.isNumber }.prefix { $0.isNumber }
        return Int(digits)
    }

    private func attach(_ screenshot: XCUIScreenshot, named name: String) {
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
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
