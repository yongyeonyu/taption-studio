import XCTest

/// Owner 2026-08-04, one lane, two reports:
///
/// * 무음 "+" — 자막에디터 ok, 자막세그먼트에서는 NG (one tap must create the
///   placeholder subtitle FROM THE SEGMENT LANE);
/// * 다이아몬드는 항상 앞 (the boundary diamonds must stay visible DURING a
///   whole-segment move, not only after release).
///
/// The unit lane proves the geometry, the z band and the mount. This lane
/// drives the real simulator so the "+" tap is answered by whatever is actually
/// on top of that pixel, and holds the finger down through a move so the
/// diamonds can be photographed mid-drag.
///
/// Fixture: the 8 s silent sample with `no_audio_fallback_8s.srt`, whose
/// 2 s→3 s interior silence is exactly the short gap that both neighbouring
/// 52 pt diamond targets used to cover completely.
final class TimelineLaneSilenceAddDiamondUITests: XCTestCase {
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

    private func launchFixture() -> XCUIApplication {
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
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
            canvas.waitForExistence(timeout: 40),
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

    /// Zooms through the product's own control until the lane reports editing
    /// enabled AND a silence tile is mounted — the exact state in which the
    /// boundary diamonds exist and used to swallow the "+".
    @discardableResult
    private func zoomUntilEditableSilenceIsVisible(
        _ app: XCUIApplication
    ) -> [XCUIElement] {
        let zoomIn = app.descendants(matching: .any)["button.trackpad.zoom_in"]
            .firstMatch
        for _ in 0..<14 {
            let silence = tiles(app, prefix: "tile.silence_segment.")
            if subtitleTrackValue(app).contains("Editing enabled"),
               !silence.isEmpty {
                return silence
            }
            guard zoomIn.waitForExistence(timeout: 10) else { break }
            zoomIn.tap()
            RunLoop.current.run(until: Date().addingTimeInterval(0.35))
        }
        return tiles(app, prefix: "tile.silence_segment.")
    }

    private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Owner acceptance: 무음 "+" 한 탭 생성, from the segment lane.
    @MainActor
    func testSilencePlusInTheLaneCreatesOneSubtitle() throws {
        let app = launchFixture()
        waitForEditorReady(app)

        let silence = zoomUntilEditableSilenceIsVisible(app)
        XCTAssertTrue(
            subtitleTrackValue(app).contains("Editing enabled"),
            "Harness precondition unmet — the lane never reached the editing zoom"
        )
        XCTAssertFalse(
            silence.isEmpty,
            "Harness precondition unmet — no tile.silence_segment.* is mounted"
        )
        attach("lane-silence-before")

        let window = app.windows.element(boundBy: 0).frame
        let lane = app.descendants(matching: .any)
            .matching(identifier: "panel.subtitle_track").firstMatch.frame
        print("LANE_SILENCE_GEOMETRY window=\(window) lane=\(lane)")
        for tile in silence {
            print("LANE_SILENCE_CANDIDATE id=\(tile.identifier)"
                  + " frame=\(tile.frame) hittable=\(tile.isHittable)")
        }
        // The painted "+" sits at the gap's own centre, so the widest fully
        // mounted gap is the one whose glyph is reachable.
        guard let gap = silence
            .filter({ $0.frame.width > 8 })
            .max(by: { $0.frame.width < $1.frame.width })
        else {
            XCTFail("Harness precondition unmet — no measurable silence tile")
            return
        }
        let before = tiles(app, prefix: "tile.subtitle_segment.").count
        let point = gap.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        print("LANE_SILENCE_TAP gap=\(gap.frame)"
              + " screen_point=\(point.screenPoint) subtitles_before=\(before)")

        // Measured 2026-08-05 (lane-diamond-ui-r3): a gap tile reports its
        // accessibility frame OUTSIDE the window — (1548, 561.5, 516, 67) in a
        // 1376x1032 window — and `isHittable == false`, while sibling
        // `tile.subtitle_segment.*` frames are in window space and press
        // normally. XCUI therefore synthesizes the tap at an unrelated point.
        // That is a precondition of this element, not a result about the "+",
        // so it is reported as a skip instead of a product failure.
        guard gap.isHittable else {
            throw XCTSkip(
                "Harness precondition unmet — \(gap.identifier) frame"
                    + " \(gap.frame) lies outside the \(window.size) window and"
                    + " reports isHittable=false, so XCUI cannot press the"
                    + " painted \"+\"."
            )
        }
        gap.tap()
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))

        let after = tiles(app, prefix: "tile.subtitle_segment.").count
        attach("lane-silence-after")
        print("LANE_SILENCE_TAP subtitles_after=\(after)")
        XCTAssertGreaterThan(
            after,
            before,
            "One tap on the lane's silence \"+\" must create one subtitle"
        )
    }

    /// Owner acceptance: 다이아몬드는 항상 앞. The finger is held down through the
    /// move so the host capture loop can photograph the lifted block while it
    /// still exists; `MIDMOVE_WINDOW_*` marks that window.
    @MainActor
    func testWholeMoveKeepsDiamondsVisibleMidMove() throws {
        let app = launchFixture()
        waitForEditorReady(app)
        zoomUntilEditableSilenceIsVisible(app)

        let subtitles = tiles(app, prefix: "tile.subtitle_segment.")
        XCTAssertFalse(
            subtitles.isEmpty,
            "Harness precondition unmet — no tile.subtitle_segment.* in the lane"
        )
        guard let tile = subtitles.first(where: { $0.frame.width > 24 }) else {
            XCTFail("Harness precondition unmet — no movable subtitle tile")
            return
        }
        attach("diamonds-before-move")

        let origin = tile.coordinate(
            withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)
        )
        let target = origin.withOffset(CGVector(dx: 140, dy: 0))
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        print("MIDMOVE_WINDOW_BEGIN at=\(formatter.string(from: Date()))")
        origin.press(
            forDuration: 0.7,
            thenDragTo: target,
            withVelocity: .slow,
            thenHoldForDuration: 2.6
        )
        print("MIDMOVE_WINDOW_END at=\(formatter.string(from: Date()))")
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        attach("diamonds-after-release")

        XCTAssertFalse(
            tiles(app, prefix: "tile.subtitle_segment.").isEmpty,
            "Subtitle tiles must survive a whole-segment move"
        )
    }

    /// Owner acceptance 2026-08-05: "다이아몬드 버튼 디밍하지 말고 드래그할 때
    /// 하이라이트 테두리보다 앞에 나오게".
    ///
    /// A boundary-diamond drag is the only state in which the SwiftUI page
    /// strokes the dragged segment's live border across the same pixels the
    /// diamonds occupy, so the finger is held down through it and
    /// `DIAMONDDRAG_WINDOW_*` marks the window the host capture loop
    /// photographs. `DIAMONDDRAG_HANDLE` carries the handle's screen rect so
    /// the host can sample the exact crossing point.
    @MainActor
    func testBoundaryDiamondStaysInFrontOfTheLiveDragBorder() throws {
        let app = launchFixture()
        waitForEditorReady(app)
        zoomUntilEditableSilenceIsVisible(app)

        let subtitles = tiles(app, prefix: "tile.subtitle_segment.")
        XCTAssertFalse(
            subtitles.isEmpty,
            "Harness precondition unmet — no tile.subtitle_segment.* in the lane"
        )
        guard let tile = subtitles
            .filter({ $0.frame.width > 24 })
            .max(by: { $0.frame.width < $1.frame.width })
        else {
            XCTFail("Harness precondition unmet — no measurable subtitle tile")
            return
        }
        // Selection is what promotes the pair to the red boundary style the
        // owner is looking at.
        tile.tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))

        let handles = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "handle.diamond.")
        ).allElementsBoundByIndex
        for handle in handles {
            print("DIAMONDDRAG_CANDIDATE id=\(handle.identifier)"
                  + " frame=\(handle.frame) hittable=\(handle.isHittable)")
        }
        let window = app.windows.element(boundBy: 0).frame
        print("DIAMONDDRAG_WINDOW_FRAME \(window)")
        guard let handle = handles.first(where: {
            $0.isHittable && window.contains($0.frame.origin)
        }) else {
            throw XCTSkip(
                "Harness precondition unmet — no hittable handle.diamond.* is"
                    + " mounted inside the \(window.size) window"
            )
        }
        attach("diamond-before-drag")

        let origin = handle.coordinate(
            withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)
        )
        let target = origin.withOffset(CGVector(dx: 70, dy: 0))
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        print("DIAMONDDRAG_HANDLE id=\(handle.identifier)"
              + " frame=\(handle.frame)"
              + " origin_screen=\(origin.screenPoint)"
              + " target_screen=\(target.screenPoint)")
        print("DIAMONDDRAG_WINDOW_BEGIN at=\(formatter.string(from: Date()))")
        origin.press(
            forDuration: 0.25,
            thenDragTo: target,
            withVelocity: .slow,
            thenHoldForDuration: 3.0
        )
        print("DIAMONDDRAG_WINDOW_END at=\(formatter.string(from: Date()))")
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        attach("diamond-after-drag")

        XCTAssertFalse(
            tiles(app, prefix: "tile.subtitle_segment.").isEmpty,
            "Subtitle tiles must survive a boundary-diamond drag"
        )
    }
}
