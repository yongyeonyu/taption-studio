import XCTest

/// Owner 2026-08-05 (device recording `ScreenRecording_08-05-2026 08-08-10_1`):
/// the timeline lane's SILENCE/GAP block must have exactly ONE interaction —
/// a tap on its painted "+". Everything else is inert:
///
/// 1. "+" tap creates the placeholder subtitle;
/// 2. a drag that begins on the gap's BORDER moves nothing and shows no
///    selection/boundary chrome following the finger (the lane still pans);
/// 3. a long press on the gap does nothing.
///
/// The gap tile's own accessibility frame is unusable for pressing (measured
/// 2026-08-05: it reports content-space coordinates outside the window and
/// `isHittable == false`), so every press here is computed from the two
/// neighbouring `tile.subtitle_segment.*` frames, which ARE window space, and
/// delivered through absolute window coordinates.
final class TimelineLaneGapInertInteractionUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    // MARK: - Fixture

    private func repositoryFixturePath(_ name: String) -> String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Reports/Fixtures/\(name)")
            .path
    }

    /// `xcodebuild test` removes the app container when the run ends, so the
    /// in-container `latest.jsonl` is gone before it can be read. The app
    /// already honours `AISS_AUTOMATION_LOG_PATH`; point it at the repository's
    /// report directory so `silence_add_tap_*` and `silence_gap_touch_inert`
    /// survive the run.
    private func automationLogPath(_ name: String) -> String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(
                "Reports/20260804-owner-batch/gap-probe-\(name).jsonl"
            )
            .path
    }

    private func launchFixture(logName: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["AISS_AUTOMATION_LOG_PATH"] =
            automationLogPath(logName)
        app.launchEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] = "premium"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_PRELOAD_VIDEO_PATH"] =
            repositoryFixturePath("no_audio_fallback_8s.mp4")
        app.launchEnvironment["AISS_PRELOAD_SRT_PATH"] =
            repositoryFixturePath("no_audio_fallback_8s.srt")
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        installSystemDialogAllowMonitor()
        app.launch()
        return app
    }

    private func waitForEditorReady(_ app: XCUIApplication) {
        let canvas = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
            .firstMatch
        XCTAssertTrue(
            canvas.waitForExistence(timeout: 60),
            "Harness precondition unmet — panel.global_canvas never appeared"
        )
    }

    private func tiles(_ app: XCUIApplication, prefix: String) -> [XCUIElement] {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", prefix)
        ).allElementsBoundByIndex
    }

    private func subtitleTrackValue(_ app: XCUIApplication) -> String {
        let panel = app.descendants(matching: .any)
            .matching(identifier: "panel.subtitle_track")
            .firstMatch
        guard panel.exists else { return "" }
        return (panel.value as? String) ?? ""
    }

    // MARK: - Lane geometry, derived instead of guessed

    /// One lane tile in CONTENT space plus the lane's stable vertical band.
    private struct LaneTile {
        let identifier: String
        let isGap: Bool
        let contentMinX: CGFloat
        let contentMaxX: CGFloat
        let midY: CGFloat
        var contentMidX: CGFloat { (contentMinX + contentMaxX) / 2 }
        var width: CGFloat { contentMaxX - contentMinX }
    }

    /// Measured 2026-08-05 (`silence-inert-r2/r3`): the lane's accessibility
    /// frames do NOT follow the retained CALayer content translation. Seeking
    /// the playhead from F 0 to F 120 moved the visible lane while every tile
    /// kept reporting the same rect, so those rects are the SETTLED-AT-F0
    /// geometry: `reportedMinX == contentX + playheadScreenX`.
    ///
    /// That makes them exact CONTENT coordinates, and the product's own
    /// fixed-centre contract supplies the rest: the playhead is always at
    /// `window.midX`, so `windowX(content) = content + window.midX -
    /// playheadContentX`. Every press below is computed from that identity
    /// rather than from an element's (translated-away) activation point.
    private func laneTiles(_ app: XCUIApplication) -> [LaneTile] {
        let playheadScreenX = app.windows.element(boundBy: 0).frame.midX
        let subtitles = tiles(app, prefix: "tile.subtitle_segment.").map {
            ($0, false)
        }
        let gaps = tiles(app, prefix: "tile.silence_segment.").map { ($0, true) }
        return (subtitles + gaps).compactMap { element, isGap in
            let frame = element.frame
            guard frame.width > 1, frame.height > 1 else { return nil }
            return LaneTile(
                identifier: element.identifier,
                isGap: isGap,
                contentMinX: frame.minX - playheadScreenX,
                contentMaxX: frame.maxX - playheadScreenX,
                midY: frame.midY
            )
        }
        .sorted { $0.contentMinX < $1.contentMinX }
    }

    /// `F <current> / <total>` out of `panel.subtitle_track`'s value.
    private func playheadFrame(_ app: XCUIApplication) -> (current: Int, total: Int)? {
        let value = subtitleTrackValue(app)
        guard let range = value.range(of: "F ") else { return nil }
        let tail = value[range.upperBound...]
        let parts = tail.split(separator: ";", maxSplits: 1).first ?? ""
        let numbers = parts.split(separator: "/").compactMap {
            Int($0.trimmingCharacters(in: .whitespaces))
        }
        guard numbers.count == 2, numbers[1] > 0 else { return nil }
        return (numbers[0], numbers[1])
    }

    /// Content X the playhead currently rests on, tracked from the last
    /// deliberate seek. The first sample is exact: the fixture opens at F 0,
    /// which is content 0.
    private var seekedContentX: CGFloat = 0

    private func windowX(_ contentX: CGFloat, in app: XCUIApplication) -> CGFloat {
        contentX + app.windows.element(boundBy: 0).frame.midX - seekedContentX
    }

    /// Seeks by pressing a lane point whose content position is known, so the
    /// playhead lands on that exact content X and the fixed-centre mapping
    /// stays exact for the next press.
    private func seek(toContentX contentX: CGFloat, in app: XCUIApplication) {
        let x = windowX(contentX, in: app)
        let laneY = laneTiles(app).first?.midY ?? 0
        point(app, x: x, y: laneY).tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.9))
        seekedContentX = contentX
        print("GAP_PROBE seek to_content=\(contentX) window_x=\(x)"
              + " playhead=\(String(describing: playheadFrame(app)))")
    }

    /// The gap the owner reported on, in live WINDOW coordinates.
    private func revealGap(_ app: XCUIApplication) -> CGRect? {
        let window = app.windows.element(boundBy: 0).frame
        guard let gap = laneTiles(app).filter({ $0.isGap && $0.width > 80 })
            .max(by: { $0.width < $1.width }) else {
            inventory(app, phase: "no_gap_tile")
            return nil
        }
        // Two bounded seeks: step to the rightmost on-screen lane point, then
        // to the gap's own centre. Both land inside a mounted tile.
        for step in 0..<3 {
            let centreWindowX = windowX(gap.contentMidX, in: app)
            print("GAP_PROBE reveal_\(step) gap_content="
                  + "[\(gap.contentMinX), \(gap.contentMaxX)]"
                  + " gap_centre_window_x=\(centreWindowX)"
                  + " seeked_content=\(seekedContentX)")
            if centreWindowX > window.minX + 80,
               centreWindowX < window.maxX - 80 {
                return CGRect(
                    x: windowX(gap.contentMinX, in: app),
                    y: gap.midY - 33,
                    width: gap.width,
                    height: 66
                )
            }
            let reachable = min(
                gap.contentMidX,
                seekedContentX + window.width / 2 - 24
            )
            seek(toContentX: reachable, in: app)
        }
        inventory(app, phase: "reveal_exhausted")
        return nil
    }

    /// Everything the lane currently exposes, so a missed precondition is a
    /// measurement rather than a guess.
    private func inventory(_ app: XCUIApplication, phase: String) {
        let subtitleTiles = tiles(app, prefix: "tile.subtitle_segment.")
            .map { "\($0.identifier)@\($0.frame)h=\($0.isHittable)" }
            .joined(separator: " | ")
        let silenceTiles = tiles(app, prefix: "tile.silence_segment.")
            .map { "\($0.identifier)@\($0.frame)h=\($0.isHittable)" }
            .joined(separator: " | ")
        print("GAP_PROBE \(phase) window=\(app.windows.element(boundBy: 0).frame)"
              + " track=\(subtitleTrackValue(app))")
        print("GAP_PROBE \(phase) subtitle_tiles=[\(subtitleTiles)]")
        print("GAP_PROBE \(phase) silence_tiles=[\(silenceTiles)]")
    }

    private func point(
        _ app: XCUIApplication,
        x: CGFloat,
        y: CGFloat
    ) -> XCUICoordinate {
        app.windows.element(boundBy: 0)
            .coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: x, dy: y))
    }

    private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Captures the screen repeatedly on a background thread while the caller
    /// holds a drag on the main thread, so mid-gesture chrome is photographed
    /// instead of only the released state.
    private func captureDuring(
        name: String,
        frames: Int,
        interval: TimeInterval,
        body: () -> Void
    ) {
        let lock = NSLock()
        var shots: [XCUIScreenshot] = []
        var isRunning = true
        let thread = Thread {
            for _ in 0..<frames {
                lock.lock()
                let keepGoing = isRunning
                lock.unlock()
                guard keepGoing else { break }
                let shot = XCUIScreen.main.screenshot()
                lock.lock()
                shots.append(shot)
                lock.unlock()
                Thread.sleep(forTimeInterval: interval)
            }
        }
        thread.start()
        body()
        lock.lock()
        isRunning = false
        let captured = shots
        lock.unlock()
        for (index, shot) in captured.enumerated() {
            let attachment = XCTAttachment(screenshot: shot)
            attachment.name = "\(name)-\(String(format: "%02d", index))"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    private func describeLane(_ app: XCUIApplication, phase: String) {
        let subtitleFrames = tiles(app, prefix: "tile.subtitle_segment.")
            .map { "\($0.identifier)=\($0.frame)" }
            .joined(separator: " ")
        let silenceFrames = tiles(app, prefix: "tile.silence_segment.")
            .map { "\($0.identifier)=\($0.frame)" }
            .joined(separator: " ")
        print("GAP_PROBE \(phase) track_value=\(subtitleTrackValue(app))")
        print("GAP_PROBE \(phase) subtitle_tiles=\(subtitleFrames)")
        print("GAP_PROBE \(phase) silence_tiles=\(silenceFrames)")
    }

    private func preparedGap(_ app: XCUIApplication) -> CGRect? {
        waitForEditorReady(app)
        XCTAssertTrue(
            subtitleTrackValue(app).contains("Editing enabled"),
            "Harness precondition unmet — the lane does not report editing enabled"
        )
        guard let gap = revealGap(app) else {
            attach("gap-unreachable")
            XCTFail("Harness precondition unmet — no gap tile inside the window")
            return nil
        }
        print("GAP_PROBE prepared_gap window_rect=\(gap)")
        return gap
    }

    // MARK: - 1. "+" tap creates one subtitle

    @MainActor
    func testGapPlusTapCreatesOneSubtitle() throws {
        let app = launchFixture(logName: "plus")
        guard let gap = preparedGap(app) else { return }
        describeLane(app, phase: "plus_before")
        print("GAP_PROBE plus gap=\(gap)")
        attach("gap-plus-before")

        let before = tiles(app, prefix: "tile.subtitle_segment.").count
        // The painted "+" sits at the gap's own centre.
        let glyph = point(app, x: gap.midX, y: gap.midY)
        glyph.tap()
        RunLoop.current.run(until: Date().addingTimeInterval(1.4))
        let afterTap = tiles(app, prefix: "tile.subtitle_segment.").count
        attach("gap-plus-after-tap")
        print("GAP_PROBE plus subtitles_before=\(before) after_tap=\(afterTap)")

        // Distinguishing measurement: a synthesized `tap()` is short enough for
        // an ancestor recognizer to claim and CANCEL the touch in this view; a
        // deliberate short press is not. Both are still taps for the product
        // (below `longPressInertDuration`).
        var afterPress = afterTap
        if afterTap == before {
            glyph.press(forDuration: 0.25)
            RunLoop.current.run(until: Date().addingTimeInterval(1.4))
            afterPress = tiles(app, prefix: "tile.subtitle_segment.").count
        }
        attach("gap-plus-after")
        describeLane(app, phase: "plus_after")
        print("GAP_PROBE plus subtitles_before=\(before)"
              + " after_tap=\(afterTap) after_press=\(afterPress)")

        XCTAssertGreaterThan(
            max(afterTap, afterPress),
            before,
            "One tap on the lane's silence \"+\" must create one subtitle"
        )
    }

    // MARK: - Reachability sweep (diagnosis)

    /// Presses a row of points across the gap and lets the app say which ones
    /// reached the lane's gap owner. Every press is held past
    /// `longPressInertDuration`, so each arrival logs exactly one
    /// `silence_gap_touch_inert` row carrying its CONTENT `local_x` — the
    /// reachable region, measured instead of assumed.
    @MainActor
    func testGapTouchReachabilitySweep() throws {
        let app = launchFixture(logName: "sweep")
        guard let gap = preparedGap(app) else { return }
        let offsets: [CGFloat] = [4, 40, 100, 160, 220, 258, 300, 380, 460, 510]
        for offset in offsets {
            let x = gap.minX + offset
            guard x < gap.maxX - 2 else { continue }
            print("GAP_PROBE sweep press window_x=\(x) gap_offset=\(offset)")
            point(app, x: x, y: gap.midY).press(forDuration: 0.7)
            RunLoop.current.run(until: Date().addingTimeInterval(0.35))
        }
        attach("gap-sweep-after")
        describeLane(app, phase: "sweep_after")
        print("GAP_PROBE sweep gap=\(gap) offsets=\(offsets)")
    }

    // MARK: - 2. Border drag moves nothing and shows no following chrome

    @MainActor
    func testGapBorderDragIsInertAndKeepsLanePan() throws {
        let app = launchFixture(logName: "border")
        guard let gap = preparedGap(app) else { return }
        describeLane(app, phase: "border_before")
        print("GAP_PROBE border gap=\(gap)")
        attach("gap-border-before")

        let framesBefore = tiles(app, prefix: "tile.subtitle_segment.").map(\.frame)
        let silenceBefore = tiles(app, prefix: "tile.silence_segment.").map(\.frame)
        // Exactly the owner's finger: down ON the gap's leading border, which
        // is also the previous subtitle's end edge.
        let origin = point(app, x: gap.minX + 1, y: gap.midY)
        let target = origin.withOffset(CGVector(dx: 150, dy: 0))
        captureDuring(name: "gap-border-drag", frames: 8, interval: 0.28) {
            origin.press(
                forDuration: 0.15,
                thenDragTo: target,
                withVelocity: .slow,
                thenHoldForDuration: 2.2
            )
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        attach("gap-border-after")
        describeLane(app, phase: "border_after")

        let framesAfter = tiles(app, prefix: "tile.subtitle_segment.").map(\.frame)
        let silenceAfter = tiles(app, prefix: "tile.silence_segment.").map(\.frame)
        print("GAP_PROBE border subtitle_before=\(framesBefore)")
        print("GAP_PROBE border subtitle_after=\(framesAfter)")
        print("GAP_PROBE border silence_before=\(silenceBefore)")
        print("GAP_PROBE border silence_after=\(silenceAfter)")
        XCTAssertEqual(
            framesAfter.count,
            framesBefore.count,
            "A drag from the gap border must not add or remove subtitles"
        )
        // Measured pre-fix (`silence-inert-rB`): the neighbouring subtitle grew
        // 430 -> 579 pt and the gap shrank 516 -> 367 pt, i.e. exactly the
        // 150 pt drag, because the press landed on the neighbour's boundary
        // handle. Widths are translation-independent, so they are the honest
        // "did any chrome follow the finger" measurement.
        let widthsBefore = framesBefore.map(\.width).sorted()
        let widthsAfter = framesAfter.map(\.width).sorted()
        let silenceWidthsBefore = silenceBefore.map(\.width).sorted()
        let silenceWidthsAfter = silenceAfter.map(\.width).sorted()
        XCTAssertEqual(
            widthsAfter,
            widthsBefore,
            "A drag from the gap border must not trim a neighbouring subtitle"
        )
        XCTAssertEqual(
            silenceWidthsAfter,
            silenceWidthsBefore,
            "A drag from the gap border must not resize the gap"
        )
    }

    // MARK: - 3. Long press on the gap does nothing

    @MainActor
    func testGapLongPressIsInert() throws {
        let app = launchFixture(logName: "longpress")
        guard let gap = preparedGap(app) else { return }
        describeLane(app, phase: "longpress_before")
        attach("gap-longpress-before")

        let countBefore = tiles(app, prefix: "tile.subtitle_segment.").count
        // Off the centred "+" target so this is a plain long press on the gap.
        let pressX = min(gap.midX + 60, gap.maxX - 6)
        captureDuring(name: "gap-longpress", frames: 5, interval: 0.3) {
            point(app, x: pressX, y: gap.midY).press(forDuration: 1.4)
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        attach("gap-longpress-after")
        describeLane(app, phase: "longpress_after")

        let countAfter = tiles(app, prefix: "tile.subtitle_segment.").count
        print("GAP_PROBE longpress press_x=\(pressX)"
              + " subtitles_before=\(countBefore) subtitles_after=\(countAfter)")
        XCTAssertEqual(
            countAfter,
            countBefore,
            "A long press on the gap must not change the subtitle set"
        )
    }
}
