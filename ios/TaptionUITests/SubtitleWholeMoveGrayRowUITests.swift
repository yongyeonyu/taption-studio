import XCTest

/// Owner recurrence #4 ("자막 이동 시 두번째 줄 회색"): during a whole-subtitle
/// move every replacement line must be WHITE on the black moving body.
///
/// Three earlier fixes all corrected the line's own ink and all failed, because
/// the ink was never wrong. This lane exists because only a PHOTOGRAPH taken
/// while the finger is still down can settle it: it drives the real long-press
/// move on a booted simulator and holds the finger for `holdSeconds`, and the
/// host photographs the screen inside that window. The 2026-08-05 02:56 capture
/// measured line 0 at #FFFFFF and line 1 at #6C6C6C in the same tile while the
/// app's own layer audit reported every line white — i.e. the second line was
/// occluded, not repainted.
///
/// Fixture: repository multi-line SRT (`First subtitle line` /
/// `Second subtitle line`) over the 8 s silent sample, so "the second line" is
/// literally present.
final class SubtitleWholeMoveGrayRowUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    private func repositoryFixturePath(_ name: String) -> String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Reports/Fixtures/\(name)")
            .path
    }

    private func launchFixture(
        extraEnvironment: [String: String] = [:]
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] = "premium"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_PRELOAD_VIDEO_PATH"] =
            repositoryFixturePath("no_audio_fallback_8s.mp4")
        app.launchEnvironment["AISS_PRELOAD_SRT_PATH"] =
            repositoryFixturePath("multiline_shift_enter_preview.srt")
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        for (key, value) in extraEnvironment {
            app.launchEnvironment[key] = value
        }
        installSystemDialogAllowMonitor()
        app.launch()
        return app
    }

    private func largestGlobalCanvas(_ app: XCUIApplication) -> XCUIElement {
        let query = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
        return query.allElementsBoundByIndex.max {
            ($0.frame.width * $0.frame.height) < ($1.frame.width * $1.frame.height)
        } ?? query.firstMatch
    }

    private func waitForEditorReady(_ app: XCUIApplication) {
        let canvas = largestGlobalCanvas(app)
        XCTAssertTrue(
            canvas.waitForExistence(timeout: 40),
            "Harness precondition unmet — panel.global_canvas never appeared"
        )
    }

    private func subtitleTiles(_ app: XCUIApplication) -> [XCUIElement] {
        app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@",
                "tile.subtitle_segment."
            )
        ).allElementsBoundByIndex
    }

    /// Deep zoom through the product's own control so subtitle blocks carry
    /// text (the editing/zoom threshold) before any move is attempted.
    private func zoomToOneFrameScale(_ app: XCUIApplication) {
        let triangle = app.descendants(matching: .any)[
            "button.trackpad.one_frame_scale"
        ].firstMatch
        guard triangle.waitForExistence(timeout: 10) else { return }
        triangle.tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))
    }

    /// Long-press-drags `tile` horizontally and KEEPS THE FINGER DOWN for
    /// `holdSeconds`, which is the only window in which the moving body
    /// exists.
    ///
    /// The mid-move photograph is deliberately taken from the HOST
    /// (`xcrun simctl io <udid> screenshot`) rather than from inside the test:
    /// `press(forDuration:thenDragTo:withVelocity:thenHoldForDuration:)` blocks
    /// the test thread for the whole gesture, so an in-process capture would
    /// have to run on a background queue, and a `@Sendable` Dispatch closure
    /// cannot mutate captured test state. This method therefore only prints the
    /// exact hold window so the host capture loop can be correlated to it.
    private func moveTileHoldingFinger(
        _ tile: XCUIElement,
        dx: CGFloat,
        holdSeconds: TimeInterval,
        step: String
    ) {
        let origin = tile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let target = origin.withOffset(CGVector(dx: dx, dy: 0))
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        print("MIDMOVE_WINDOW_BEGIN step=\(step) at=\(formatter.string(from: Date()))")
        // 0.4 s is the product's long-press activation, 18 pt its allowable
        // travel, so the press must sit still first and only then drag.
        origin.press(
            forDuration: 0.7,
            thenDragTo: target,
            withVelocity: .slow,
            thenHoldForDuration: holdSeconds
        )
        print("MIDMOVE_WINDOW_END step=\(step) at=\(formatter.string(from: Date()))")
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        let released = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        released.name = "after-release-\(step)"
        released.lifetime = .keepAlways
        add(released)
    }

    /// Drives a real reorder of the multi-line first subtitle across its
    /// neighbour and holds it there. No editing session is involved: the
    /// 2026-08-05 capture reproduced the gray second line in exactly this
    /// plain arm, which is what ruled the editing-session cover out.
    @MainActor
    func testWholeSegmentMoveHoldsFingerForMidMoveCapture() throws {
        let app = launchFixture()
        waitForEditorReady(app)
        zoomToOneFrameScale(app)

        let tiles = subtitleTiles(app)
        XCTAssertFalse(
            tiles.isEmpty,
            "Harness precondition unmet — no tile.subtitle_segment.* after preload"
        )
        guard let tile = tiles.first(where: { $0.frame.width > 24 }) else {
            XCTFail("Harness precondition unmet — no movable subtitle tile")
            return
        }
        moveTileHoldingFinger(tile, dx: 160, holdSeconds: 2.4, step: "plain")
        XCTAssertFalse(
            subtitleTiles(app).isEmpty,
            "Subtitle tiles must survive a whole-segment move"
        )
    }

}
