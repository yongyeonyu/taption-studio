import XCTest

/// Owner (build 38, device): "자막 분할모드에서 더블탭 확인 [works]. 싱글탭 취소 안됨.
/// 터치위젯 부분에서".
///
/// The routing gate that gives the pad's taps their split meaning was already
/// correct and unit-proved; what the unit lane could not see is that the pad
/// never produced a tap to route. `forceTrackpadPlayheadMovementMode` is true
/// for the whole 자막 분할 dialog, so every one-finger touch locked precise-scrub
/// mode on touch-DOWN and the pad's tap classifier — which only ran for
/// `.pan` / `.singleFingerPending` — dropped it. The owner's build-38 session
/// log shows exactly that: six one-finger touches inside the dialog window, all
/// `playhead_drag`, zero `single_tap` / `double_tap` rows.
///
/// This suite is the missing REAL-TOUCH proof for that seam:
/// - one tap on the touch widget dismisses the dialog and commits nothing;
/// - two taps on the same spot commit the split (확인 wins inside the window).
///
/// Failure wording contract: "Harness precondition unmet — …" marks an unmet
/// precondition; every other failure text describes a product defect.
final class SubtitleSplitTrackpadTapUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    // MARK: - 1. 한 번 탭 = 취소 (dismiss, commit nothing)

    @MainActor
    func testSingleTapOnTouchWidgetCancelsSubtitleSplitWithoutCommitting() throws {
        let app = launchFixture()
        waitForEditorReady(app)
        movePlayheadIntoASubtitle(app)

        // Baseline AFTER the playhead move: the move scrolls the timeline, so a
        // count taken before it would compare two different viewports.
        let tilesBeforeSplit = subtitleTileQuery(app).count
        let popup = try openSubtitleSplitPopup(app)
        let tapPoint = try trackpadTapPoint(app, avoiding: popup)

        tapPoint.tap()

        // The single tap deliberately waits out the double-tap window before it
        // resolves, so allow that window plus scheduling slack.
        let cancelled = waitForCondition(timeout: 4) { !popup.exists }
        XCTAssertTrue(
            cancelled,
            "One touch-widget tap must dismiss 자막 분할 (popup.subtitle_split still present)"
        )
        // Cancel commits nothing: the visible segment set returns to its
        // pre-dialog size (the dialog's live preview segment is gone with it).
        let settled = waitForCondition(timeout: 3) {
            self.subtitleTileQuery(app).count == tilesBeforeSplit
        }
        XCTAssertTrue(
            settled,
            "Cancelled split must leave the document untouched "
                + "(before=\(tilesBeforeSplit) after=\(subtitleTileQuery(app).count))"
        )
    }

    // MARK: - 2. 두 번 탭 = 확인 (commit the split)

    @MainActor
    func testDoubleTapOnTouchWidgetConfirmsSubtitleSplit() throws {
        let app = launchFixture()
        waitForEditorReady(app)
        movePlayheadIntoASubtitle(app)

        let tilesBeforeSplit = subtitleTileQuery(app).count
        let popup = try openSubtitleSplitPopup(app)
        let tapPoint = try trackpadTapPoint(app, avoiding: popup)

        tapPoint.doubleTap()

        let confirmed = waitForCondition(timeout: 4) { !popup.exists }
        XCTAssertTrue(
            confirmed,
            "Two touch-widget taps must resolve 자막 분할 (popup.subtitle_split still present)"
        )
        // 확인 must win inside the window: the split is committed, so the
        // visible segment set grew instead of returning to its previous size.
        let committed = waitForCondition(timeout: 4) {
            self.subtitleTileQuery(app).count > tilesBeforeSplit
        }
        XCTAssertTrue(
            committed,
            "Double tap must commit the split "
                + "(before=\(tilesBeforeSplit) after=\(subtitleTileQuery(app).count))"
        )
    }

    // MARK: - Split dialog

    /// Puts the playhead inside a real subtitle and selects that row, so the
    /// scissors has a splittable target. Same idiom as the physical coverage
    /// lane: one trackpad drag, then tap the second row.
    @MainActor
    private func movePlayheadIntoASubtitle(_ app: XCUIApplication) {
        let trackpad = trackpadElement(app)
        guard trackpad.waitForExistence(timeout: 10) else { return }
        trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.58, dy: 0.52))
            .press(
                forDuration: 0.05,
                thenDragTo: trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.52))
            )
        let secondRow = app.descendants(matching: .any)["row.subtitle_segment.2"].firstMatch
        if secondRow.waitForExistence(timeout: 8) {
            secondRow.tap()
        }
    }

    /// Opens 자막 분할 through the shipped scissors control, exactly like the
    /// physical coverage lane does.
    @MainActor
    private func openSubtitleSplitPopup(_ app: XCUIApplication) throws -> XCUIElement {
        let slice = app.buttons["button.video.slice"].firstMatch
        guard slice.waitForExistence(timeout: 15) else {
            throw XCTSkip("Harness precondition unmet — missing scissors transport control")
        }
        _ = waitForCondition(timeout: 5) { slice.isEnabled }
        let popup = app.descendants(matching: .any)["popup.subtitle_split"].firstMatch
        slice.tap()
        if !popup.waitForExistence(timeout: 4) {
            // Persisted clip target: toggle once (real long-press route) and retry.
            slice.press(forDuration: 0.8)
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
            slice.tap()
            guard popup.waitForExistence(timeout: 5) else {
                throw XCTSkip(
                    "Harness precondition unmet — scissors did not open popup.subtitle_split "
                        + "(no splittable subtitle under the playhead)"
                )
            }
        }
        return popup
    }

    /// A point on the touch widget that the split dialog does not cover, so the
    /// tap reaches the pad instead of the popup's own chrome.
    @MainActor
    private func trackpadTapPoint(
        _ app: XCUIApplication,
        avoiding popup: XCUIElement
    ) throws -> XCUICoordinate {
        let trackpad = trackpadElement(app)
        guard trackpad.waitForExistence(timeout: 10) else {
            throw XCTSkip("Harness precondition unmet — trackpad.timeline missing")
        }
        let padFrame = trackpad.frame
        let popupFrame = popup.exists ? popup.frame : .null
        // Prefer the pad's lower band: the dialog is centered in the editor's
        // available rect, and the pad's zoom/special card owns its top corner.
        let candidates: [CGVector] = [
            CGVector(dx: 0.5, dy: 0.92),
            CGVector(dx: 0.3, dy: 0.92),
            CGVector(dx: 0.7, dy: 0.92),
            CGVector(dx: 0.5, dy: 0.08),
            CGVector(dx: 0.3, dy: 0.5)
        ]
        for offset in candidates {
            let point = CGPoint(
                x: padFrame.minX + padFrame.width * offset.dx,
                y: padFrame.minY + padFrame.height * offset.dy
            )
            guard !popupFrame.contains(point) else { continue }
            return trackpad.coordinate(withNormalizedOffset: offset)
        }
        throw XCTSkip(
            "Harness precondition unmet — the split dialog covers the whole touch widget "
                + "(pad=\(padFrame) popup=\(popupFrame))"
        )
    }

    // MARK: - Seam accessors

    @MainActor
    private func trackpadElement(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier == %@ OR label == %@",
                "trackpad.timeline",
                "Timeline Trackpad"
            )
        ).firstMatch
    }

    @MainActor
    private func subtitleTileQuery(_ app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "tile.subtitle_segment.")
        )
    }

    @MainActor
    private func largestGlobalCanvas(_ app: XCUIApplication) -> XCUIElement {
        let query = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
        return query.allElementsBoundByIndex.max {
            ($0.frame.width * $0.frame.height) < ($1.frame.width * $1.frame.height)
        } ?? query.firstMatch
    }

    @MainActor
    private func waitForEditorReady(_ app: XCUIApplication) {
        let canvas = largestGlobalCanvas(app)
        XCTAssertTrue(
            waitForCondition(timeout: 40) { canvas.exists },
            "Harness precondition unmet — editor not ready: panel.global_canvas missing"
        )
        XCTAssertTrue(
            trackpadElement(app).waitForExistence(timeout: 15),
            "Harness precondition unmet — trackpad.timeline missing after editor became ready"
        )
    }

    @MainActor
    @discardableResult
    private func waitForCondition(
        timeout: TimeInterval,
        poll: TimeInterval = 0.25,
        _ condition: () -> Bool
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(poll))
        }
        return condition()
    }

    // MARK: - Fixture plumbing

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

    @MainActor
    private func launchFixture() -> XCUIApplication {
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] = "premium"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_MAX_PRELOAD_SEGMENTS"] = "40"
        app.launchEnvironment["AISS_PRELOAD_VIDEO_PATH"] = localVideoPath
        app.launchEnvironment["AISS_PRELOAD_SRT_PATH"] = localSrtPath
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["AISS_FORCE_NLE_MULTICLIP_FIXTURE"] = "1"
        installSystemDialogAllowMonitor()
        app.launch()
        return app
    }
}
