import XCTest

/// OWNER (build 38, device): "캔버스 메뉴 팝업이 하단 잘림. 다 보이게 맞춰죠" — the
/// Canvas popup opened from the video player's top rail must show its WHOLE
/// card, including the last Fit-Method row ("Reset Adjust") and the pinned
/// Apply All footer, without the user scrolling inside it.
///
/// The card is anchored under the Canvas button inside the video widget, so its
/// placement is only correct when it is measured against the space the editor
/// canvas actually has, not against the video widget's own height. Both
/// orientations are pinned because the video widget is much shorter in one of
/// them.
final class VideoCanvasControlsPopupPlacementUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testCanvasPopupShowsItsWholeCardInLandscape() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        try assertCanvasPopupIsFullyVisible(orientationName: "landscape")
    }

    @MainActor
    func testCanvasPopupShowsItsWholeCardInPortrait() throws {
        XCUIDevice.shared.orientation = .portrait
        try assertCanvasPopupIsFullyVisible(orientationName: "portrait")
    }

    @MainActor
    func testCanvasPopupSlidersRemainInteractiveAndUpdateTheirValues() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = launchEditorFixture()
        waitForEditorReady(app)

        let canvasButton = app.descendants(matching: .any)["button.video.canvas_settings"].firstMatch
        XCTAssertTrue(
            canvasButton.waitForExistence(timeout: 30),
            "Harness precondition unmet — Canvas button missing"
        )
        canvasButton.tap()

        let panel = app.descendants(matching: .any)["panel.video.canvas_settings"].firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 10), "Canvas popup panel did not open")

        let identifiers = [
            "slider.video.canvas_resolution",
            "slider.video.canvas_aspect",
            "slider.video.canvas_fit_method"
        ]
        for identifier in identifiers {
            let slider = app.sliders[identifier].firstMatch
            XCTAssertTrue(slider.waitForExistence(timeout: 5), "Missing Canvas slider: \(identifier)")
            XCTAssertTrue(slider.isHittable, "Canvas slider is not interactive: \(identifier)")
            let initialValue = String(describing: slider.value)
            // Every fixture preset starts at the first detent, so the UISlider
            // thumb is at the far leading edge. Begin on that thumb rather
            // than tapping farther along the track (UISlider intentionally
            // ignores a drag that does not begin on its thumb).
            slider.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5))
                .press(
                    forDuration: 0.1,
                    thenDragTo: slider.coordinate(
                        withNormalizedOffset: CGVector(dx: 0.82, dy: 0.5)
                    )
                )
            XCTAssertTrue(
                waitFor(timeout: 3) {
                    String(describing: slider.value) != initialValue
                },
                "Canvas slider value did not change after a physical drag: "
                    + "\(identifier), value=\(initialValue)"
            )
            XCTAssertTrue(
                panel.exists,
                "Canvas popup dismissed while adjusting \(identifier)"
            )
        }

        attach(XCUIScreen.main.screenshot(), named: "canvas-popup-sliders-updated")
    }

    @MainActor
    func testCanvasPopupDismissesOnlyAfterAnOutsideTap() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = launchEditorFixture()
        waitForEditorReady(app)

        let canvasButton = app.descendants(matching: .any)["button.video.canvas_settings"].firstMatch
        XCTAssertTrue(
            canvasButton.waitForExistence(timeout: 30),
            "Harness precondition unmet — Canvas button missing"
        )
        canvasButton.tap()

        let panel = app.descendants(matching: .any)["panel.video.canvas_settings"].firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 10), "Canvas popup panel did not open")

        // The lower-left editor canvas is deliberately outside the card and
        // away from the transport cluster. This verifies that replacing the
        // old touch-stealing overlay did not remove the established outside-
        // tap dismissal behavior.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.72)).tap()
        XCTAssertFalse(
            panel.waitForExistence(timeout: 3),
            "Canvas popup remained open after a tap outside its interaction frame"
        )
    }

    @MainActor
    func testCanvasAdjustModePublishesItsLiveGuideSurface() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = launchEditorFixture()
        waitForEditorReady(app)

        let canvasButton = app.buttons["button.video.canvas_settings"].firstMatch
        XCTAssertTrue(
            canvasButton.waitForExistence(timeout: 30),
            "Harness precondition unmet — Canvas button missing"
        )
        canvasButton.tap()

        // The fixture is source-fit by default, which intentionally disables
        // adjustment because no pixels overflow. Select a portrait Fill setup
        // first so this test exercises the real crop-adjust surface.
        let aspectSlider = app.sliders["slider.video.canvas_aspect"].firstMatch
        let fitSlider = app.sliders["slider.video.canvas_fit_method"].firstMatch
        XCTAssertTrue(aspectSlider.waitForExistence(timeout: 5), "Missing aspect slider")
        XCTAssertTrue(fitSlider.waitForExistence(timeout: 5), "Missing fit slider")
        aspectSlider.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5))
            .press(
                forDuration: 0.1,
                thenDragTo: aspectSlider.coordinate(
                    withNormalizedOffset: CGVector(dx: 0.26, dy: 0.5)
                )
            )
        fitSlider.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5))
            .press(
                forDuration: 0.1,
                thenDragTo: fitSlider.coordinate(
                    withNormalizedOffset: CGVector(dx: 0.34, dy: 0.5)
                )
            )
        canvasButton.tap()

        let adjustButton = app.buttons["button.video.canvas_adjust"].firstMatch
        XCTAssertTrue(
            adjustButton.waitForExistence(timeout: 30),
            "Harness precondition unmet — Adjust button missing"
        )
        XCTAssertTrue(
            waitFor(timeout: 5) { adjustButton.isEnabled },
            "Fill setup did not enable canvas adjustment"
        )
        adjustButton.tap()

        let adjustmentSurface = app.descendants(matching: .any)[
            "overlay.video.canvas_adjust"
        ].firstMatch
        XCTAssertTrue(
            adjustmentSurface.waitForExistence(timeout: 5),
            "Canvas adjustment did not publish its live guide surface"
        )
        attach(XCUIScreen.main.screenshot(), named: "canvas-adjust-live-guide-surface")

        adjustButton.tap()
        XCTAssertFalse(
            adjustmentSurface.waitForExistence(timeout: 2),
            "Canvas adjustment surface remained after mode exit"
        )
    }

    // MARK: - Shared assertion

    @MainActor
    private func assertCanvasPopupIsFullyVisible(orientationName: String) throws {
        let app = launchEditorFixture()
        waitForEditorReady(app)

        let canvasButton = app.descendants(matching: .any)["button.video.canvas_settings"].firstMatch
        XCTAssertTrue(
            canvasButton.waitForExistence(timeout: 30),
            "Harness precondition unmet — Canvas button missing"
        )
        canvasButton.tap()

        let card = app.descendants(matching: .any)["card.video.canvas_settings"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10), "Canvas popup card did not open")
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))

        let scrollArea = app.descendants(matching: .any)["panel.video.canvas_settings"].firstMatch
        let applyAll = app.descendants(matching: .any)["button.video.canvas_apply_all"].firstMatch
        // The LAST row of the last section. If the card is cut at the bottom
        // this is the row the owner cannot see.
        let lastRow = app.descendants(matching: .any)["Reset Adjust"].firstMatch

        let cardFrame = card.frame
        let appFrame = app.frame
        attach(
            XCUIScreen.main.screenshot(),
            named: "canvas-popup-\(orientationName)"
        )
        attachMeasurement(
            "canvas_popup_\(orientationName)",
            lines: [
                "app=\(rectDescription(appFrame))",
                "card=\(rectDescription(cardFrame))",
                "scroll_area=\(rectDescription(scrollArea.frame))",
                "apply_all=\(rectDescription(applyAll.frame))",
                "last_row_exists=\(lastRow.exists)",
                "last_row=\(lastRow.exists ? rectDescription(lastRow.frame) : "none")",
                "last_row_hittable=\(lastRow.exists && lastRow.isHittable)",
                "card_bottom_clearance=\(appFrame.maxY - cardFrame.maxY)"
            ]
        )

        XCTAssertGreaterThanOrEqual(
            cardFrame.minY,
            appFrame.minY - 0.5,
            "Canvas popup card starts above the canvas: card=\(rectDescription(cardFrame))"
        )
        XCTAssertLessThanOrEqual(
            cardFrame.maxY,
            appFrame.maxY + 0.5,
            "Canvas popup card runs past the canvas bottom: card=\(rectDescription(cardFrame))"
        )
        XCTAssertTrue(
            applyAll.exists && applyAll.isHittable,
            "Apply All footer is not reachable: \(rectDescription(applyAll.frame))"
        )
        XCTAssertTrue(
            lastRow.exists,
            "The last Fit Method row (Reset Adjust) is missing from the canvas popup"
        )
        XCTAssertTrue(
            lastRow.isHittable,
            "The canvas popup is cut at the bottom — its last row is not visible without scrolling: "
                + "row=\(rectDescription(lastRow.frame)) card=\(rectDescription(cardFrame))"
        )
        XCTAssertLessThanOrEqual(
            lastRow.frame.maxY,
            cardFrame.maxY + 0.5,
            "The last row renders outside the card: row=\(rectDescription(lastRow.frame)) "
                + "card=\(rectDescription(cardFrame))"
        )
    }

    // MARK: - Harness

    @MainActor
    private func launchEditorFixture() -> XCUIApplication {
        let videoPath = fixturePath("no_audio_fallback_8s.mp4")
        let srtPath = fixturePath("no_audio_fallback_8s.srt")
        for path in [videoPath, srtPath] where !FileManager.default.fileExists(atPath: path) {
            XCTFail("Harness precondition unmet — missing repository fixture at \(path)")
        }

        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_PRELOAD_VIDEO_PATH"] = videoPath
        app.launchEnvironment["AISS_PRELOAD_SRT_PATH"] = srtPath
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["AISS_MAX_PRELOAD_SEGMENTS"] = "40"
        app.launchEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] = "premium"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        app.launch()
        app.activate()
        _ = waitFor(timeout: 20) { app.state == .runningForeground }
        return app
    }

    @MainActor
    private func waitForEditorReady(_ app: XCUIApplication) {
        let canvas = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(
            canvas.waitForExistence(timeout: 60),
            "Harness precondition unmet — editor not ready (panel.global_canvas missing)"
        )
    }

    @discardableResult
    private func waitFor(timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        return condition()
    }

    private func fixturePath(_ name: String) -> String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Reports/Fixtures/\(name)")
            .path
    }

    private func rectDescription(_ rect: CGRect) -> String {
        String(
            format: "(%.1f, %.1f, %.1fx%.1f)",
            rect.minX,
            rect.minY,
            rect.width,
            rect.height
        )
    }

    private func attach(_ screenshot: XCUIScreenshot, named name: String) {
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func attachMeasurement(_ name: String, lines: [String]) {
        let attachment = XCTAttachment(string: lines.joined(separator: "\n"))
        attachment.name = "measurement-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
