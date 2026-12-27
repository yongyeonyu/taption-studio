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

    private var interactionLogURL: URL?

    override func setUpWithError() throws {
        // launchFixture() opens the target app, which on a device is the owner's
        // FINALiER, not the Taption Tests host (2026-12-04: it was terminated).
        #if !targetEnvironment(simulator)
        throw XCTSkip("Simulator only: this suite would launch the owner's app on a device")
        #endif
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    // MARK: - 1. 한 번 탭 = 취소 (dismiss, commit nothing)

    @MainActor
    func testTransportFollowsTappedLaneAndIgnoresHolds() throws {
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["TAPTION_HELP_SHOT"] = "guide-capture"
        app.launchEnvironment["AISS_HELP_START_STATE"] = "start-ch2"
        app.launchEnvironment["AISS_HELP_START_STATE_BUILD"] = "0"
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(HelpCaptureSession(app: app, test: self).waitReady(timeout: 90))
        let scissors = app.descendants(matching: .any)["button.video.slice"].firstMatch
        let erase = app.descendants(matching: .any)["button.video.erase"].firstMatch
        let clip = app.buttons["button.nle_clip.help-example-clip"]
        let subtitles = app.descendants(matching: .any)["timeline.surface.subtitle_frame_track"].firstMatch
        XCTAssertTrue(clip.waitForExistence(timeout: 10))
        XCTAssertTrue(subtitles.exists)
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let x = app.frame.midX + min(170, app.frame.width * 0.14)
        origin.withOffset(CGVector(dx: x, dy: clip.frame.midY)).tap()
        let clipCut = settledScreenshot(scissors)
        let clipErase = settledScreenshot(erase)
        origin.withOffset(CGVector(dx: x, dy: subtitles.frame.midY)).tap()
        let subtitleCut = settledScreenshot(scissors)
        let subtitleErase = settledScreenshot(erase)
        attachModePNG(clipCut, name: "clip-cut")
        attachModePNG(subtitleCut, name: "subtitle-cut")
        XCTAssertNotEqual(clipCut, subtitleCut)
        XCTAssertNotEqual(clipErase, subtitleErase)
        scissors.press(forDuration: 0.8)
        erase.press(forDuration: 0.8)
        XCTAssertFalse(app.descendants(matching: .any)["popup.subtitle_split"].firstMatch.exists)
        XCTAssertEqual(settledScreenshot(scissors), subtitleCut)
        XCTAssertEqual(settledScreenshot(erase), subtitleErase)
        origin.withOffset(CGVector(dx: x, dy: clip.frame.midY)).tap()
        XCTAssertEqual(settledScreenshot(erase), clipErase)
        XCTAssertEqual(settledScreenshot(scissors), clipCut)
    }

    /// A short ruler tap adds a marker; a ruler drag only scrubs.
    @MainActor
    func testRulerTapAddsMarkerAndRulerDragDoesNot() throws {
        let app = launchFixture(forceEnglish: true)
        waitForEditorReady(app)
        app.setValue(false, forKey: "idleAnimationWaitEnabled")
        let ruler = app.descendants(matching: .any)["gesture.timeline_markers"].firstMatch
        XCTAssertTrue(ruler.waitForExistence(timeout: 10), "Harness precondition unmet — ruler missing")
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let start = CGVector(dx: app.frame.midX + 300, dy: ruler.frame.midY)
        let point = origin.withOffset(start)
        let popup = app.descendants(matching: .any)["popup.timeline_marker.memo"].firstMatch

        point.press(
            forDuration: 0.05,
            thenDragTo: origin.withOffset(CGVector(dx: start.dx - 120, dy: start.dy))
        )
        XCTAssertFalse(popup.waitForExistence(timeout: 2), "A ruler drag must not add a marker")

        point.tap()
        XCTAssertTrue(popup.waitForExistence(timeout: 5), "A short ruler tap must add a marker")
        attachModePNG(app.screenshot().pngRepresentation, name: "ruler-marker-added")
    }

    /// The glyph cross-fades after a toggle; compare it once it stops changing.
    @MainActor
    private func settledScreenshot(_ element: XCUIElement) -> Data {
        var current = element.screenshot().pngRepresentation
        let deadline = Date().addingTimeInterval(8)
        var stableReads = 0
        while stableReads < 3, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
            let next = element.screenshot().pngRepresentation
            stableReads = next == current ? stableReads + 1 : 0
            current = next
        }
        return current
    }

    private func attachModePNG(_ data: Data, name: String) {
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.png")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testSingleTapOnTouchWidgetCancelsSubtitleSplitWithoutCommitting() throws {
        let app = launchFixture()
        waitForEditorReady(app)
        movePlayheadIntoASubtitle(app)

        // Baseline AFTER the playhead move: the move scrolls the timeline, so a
        // count taken before it would compare two different viewports.
        let subtitlesBeforeSplit = try XCTUnwrap(
            latestEditorSubtitleCount(),
            "Harness precondition unmet — editor subtitle count missing before split"
        )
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
            self.latestEditorSubtitleCount() == subtitlesBeforeSplit
        }
        XCTAssertTrue(
            settled,
            "Cancelled split must leave the document untouched "
                + "(before=\(subtitlesBeforeSplit) "
                + "after=\(latestEditorSubtitleCount() ?? -1))"
        )
    }

    // MARK: - 2. 두 번 탭 = 확인 (commit the split)

    @MainActor
    func testDoubleTapOnTouchWidgetConfirmsSubtitleSplit() throws {
        let app = launchFixture()
        waitForEditorReady(app)
        movePlayheadIntoASubtitle(app)

        let subtitlesBeforeSplit = try XCTUnwrap(
            latestEditorSubtitleCount(),
            "Harness precondition unmet — editor subtitle count missing before split"
        )
        let popup = try openSubtitleSplitPopup(app)
        let tapPoint = try trackpadTapPoint(app, avoiding: popup)

        tapPoint.doubleTap()

        let confirmed = waitForCondition(timeout: 4) { !popup.exists }
        XCTAssertTrue(
            confirmed,
            "Two touch-widget taps must resolve 자막 분할 (popup.subtitle_split still present)"
        )
        // 확인 must win inside the window. Read the model-backed diagnostic
        // count because the retained timeline intentionally materializes only
        // the current viewport, so its visible tile count need not grow.
        let committed = waitForCondition(timeout: 4) {
            guard let current = self.latestEditorSubtitleCount() else { return false }
            return current > subtitlesBeforeSplit
        }
        XCTAssertTrue(
            committed,
            "Double tap must commit the split "
                + "(before=\(subtitlesBeforeSplit) "
                + "after=\(latestEditorSubtitleCount() ?? -1))"
        )
    }

    // MARK: - 3. 팝업 밖 한 번 탭 = 취소 (trackpad contracts remain separate)

    @MainActor
    func testSingleTapOutsideSubtitleSplitPopupCancelsWithoutCommitting() throws {
        let app = launchFixture(forceSubtitleSplitPopup: true)
        waitForEditorReady(app)
        let popup = try openSubtitleSplitPopup(app)

        let subtitlesBeforeSplit = try XCTUnwrap(
            latestEditorSubtitleCount(),
            "Harness precondition unmet — editor subtitle count missing before split"
        )
        let tapPoint = try outsidePopupAndTrackpadPoint(app, popup: popup)

        popup.tap()
        XCTAssertTrue(
            popup.exists,
            "A tap inside the subtitle-split card must not dismiss popup.subtitle_split"
        )

        tapPoint.tap()

        XCTAssertTrue(
            waitForCondition(timeout: 3) { !popup.exists },
            "One tap outside 자막 분할 must dismiss popup.subtitle_split"
        )
        XCTAssertTrue(
            waitForCondition(timeout: 3) {
                self.latestEditorSubtitleCount() == subtitlesBeforeSplit
            },
            "Outside-tap cancellation must not commit a subtitle split "
                + "(before=\(subtitlesBeforeSplit) "
                + "after=\(latestEditorSubtitleCount() ?? -1))"
        )
    }

    // MARK: - Split dialog

    /// Puts the playhead inside the first fixture subtitle and selects that
    /// row, so the scissors has a deterministic splittable target. Frame-step
    /// input avoids the fit-scale trackpad displacement varying with fixture
    /// duration.
    @MainActor
    private func movePlayheadIntoASubtitle(_ app: XCUIApplication) {
        let nextFrame = app.descendants(matching: .any)["button.video.nextFrame"].firstMatch
        guard nextFrame.waitForExistence(timeout: 8) else { return }
        for _ in 0..<8 {
            nextFrame.tap()
        }
        let firstRow = app.descendants(matching: .any)["row.subtitle_segment.1"].firstMatch
        if firstRow.waitForExistence(timeout: 8) {
            firstRow.tap()
        }
    }

    /// Uses the deterministic forced split fixture for this routing suite and
    /// keeps the shipped scissors route as a fallback precondition.
    @MainActor
    private func openSubtitleSplitPopup(_ app: XCUIApplication) throws -> XCUIElement {
        let popup = app.descendants(matching: .any)["popup.subtitle_split"].firstMatch
        if popup.waitForExistence(timeout: 5) {
            return popup
        }
        let slice = app.descendants(matching: .any)["button.video.slice"].firstMatch
        guard slice.waitForExistence(timeout: 15) else {
            throw XCTSkip("Harness precondition unmet — missing scissors transport control")
        }
        _ = waitForCondition(timeout: 5) { slice.isEnabled }
        app.selectTransportLane(clip: false)
        slice.tap()
        XCTAssertTrue(popup.waitForExistence(timeout: 5))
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
        let measuredPopupFrame = subtitleSplitPopupFrame(app, landmark: popup)
        let popupFrame = popup.exists && measuredPopupFrame.width < app.frame.width * 0.9
            ? measuredPopupFrame
            : .null
        // Prefer the pad's lower band: the dialog is centered in the editor's
        // available rect, and the pad's zoom/special card owns its top corner.
        let candidates: [CGVector] = [
            CGVector(dx: 0.05, dy: 0.92),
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

    @MainActor
    private func outsidePopupAndTrackpadPoint(
        _ app: XCUIApplication,
        popup: XCUIElement
    ) throws -> XCUICoordinate {
        let trackpad = trackpadElement(app)
        guard trackpad.waitForExistence(timeout: 10) else {
            throw XCTSkip("Harness precondition unmet — trackpad.timeline missing")
        }
        let appFrame = app.frame
        let measuredPopupFrame = subtitleSplitPopupFrame(app, landmark: popup)
        let popupFrame = measuredPopupFrame.width < appFrame.width * 0.9
            ? measuredPopupFrame
            : .null
        let trackpadFrame = trackpad.frame
        let candidates: [CGVector] = [
            CGVector(dx: 0.05, dy: 0.08),
            CGVector(dx: 0.50, dy: 0.08),
            CGVector(dx: 0.08, dy: 0.08),
            CGVector(dx: 0.92, dy: 0.08),
            CGVector(dx: 0.08, dy: 0.92)
        ]
        for offset in candidates {
            let point = CGPoint(
                x: appFrame.minX + appFrame.width * offset.dx,
                y: appFrame.minY + appFrame.height * offset.dy
            )
            guard !popupFrame.contains(point), !trackpadFrame.contains(point) else {
                continue
            }
            return app.coordinate(withNormalizedOffset: offset)
        }
        throw XCTSkip(
            "Harness precondition unmet — no point outside popup and trackpad "
                + "(popup=\(popupFrame) trackpad=\(trackpadFrame))"
        )
    }

    @MainActor
    private func subtitleSplitPopupFrame(
        _ app: XCUIApplication,
        landmark: XCUIElement
    ) -> CGRect {
        var frame = landmark.frame
        for identifier in ["button.subtitle_split.cancel", "button.subtitle_split.confirm"] {
            let control = app.descendants(matching: .any)[identifier].firstMatch
            if control.exists {
                frame = frame.union(control.frame)
            }
        }
        return frame.insetBy(dx: -24, dy: -24)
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

    private func latestEditorSubtitleCount() -> Int? {
        guard let interactionLogURL,
              let text = try? String(contentsOf: interactionLogURL, encoding: .utf8) else {
            return nil
        }
        for line in text.split(separator: "\n").reversed() {
            guard let data = String(line).data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data),
                  let fields = object as? [String: Any],
                  fields["event"] as? String == "input_editor_trace",
                  let count = fields["editor_subtitle_count"] as? Int else {
                continue
            }
            return count
        }
        return nil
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
            ?? repositoryFixturePath("no_audio_fallback_8s.mp4")
    }

    private var localSrtPath: String {
        ProcessInfo.processInfo.environment["TAPTION_UI_TEST_BENCH_SRT"]
            ?? repositoryFixturePath("no_audio_fallback_8s.srt")
    }

    private func repositoryFixturePath(_ name: String) -> String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Reports/Fixtures/\(name)")
            .path
    }

    @MainActor
    private func launchFixture(forceSubtitleSplitPopup: Bool = false, forceEnglish: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        if forceEnglish {
            app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        }
        app.launchEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] = "premium"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_MAX_PRELOAD_SEGMENTS"] = "40"
        app.launchEnvironment["AISS_PRELOAD_VIDEO_PATH"] = localVideoPath
        app.launchEnvironment["AISS_PRELOAD_SRT_PATH"] = localSrtPath
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["AISS_FORCE_NLE_MULTICLIP_FIXTURE"] = "1"
        if forceSubtitleSplitPopup {
            app.launchEnvironment["AISS_FORCE_SUBTITLE_SPLIT_POPUP"] = "1"
        }
        let diagnosticsRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Reports/Automation/EXEC14A010", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(
            at: diagnosticsRoot,
            withIntermediateDirectories: true
        )
        let interactionLogURL = diagnosticsRoot.appendingPathComponent("input.jsonl")
        self.interactionLogURL = interactionLogURL
        app.launchEnvironment["AISS_INTERACTION_LOG_PATH"] = interactionLogURL.path
        installSystemDialogAllowMonitor()
        app.launch()
        return app
    }
}
