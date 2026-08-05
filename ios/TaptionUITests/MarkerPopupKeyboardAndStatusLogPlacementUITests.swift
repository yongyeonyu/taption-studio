import XCTest

/// Owner batch 2026-08-04, two placement directives proved on a booted
/// simulator with real media and subtitles:
///
/// 1. "편집모드에서 마커 추가 창이 키보드 때문에 가림. 위로 올려줘" — the 마커 추가
///    surfaces (플레이헤드 동작 popup opened by a trackpad double tap, and the
///    Marker & Memo card it opens) must sit fully ABOVE the software keyboard
///    while the editor is in edit mode, including while the memo field is
///    focused.
/// 2. "하단 로그를 원래 있던 메뉴 부분 가운데 아래로 이동" — the status log strip is
///    back inside the bottom-menu band, horizontally centered and anchored to
///    that band's bottom edge, clear of the menu buttons.
final class MarkerPopupKeyboardAndStatusLogPlacementUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    // MARK: - 1. Marker popups above the edit-mode keyboard

    @MainActor
    func testMarkerPopupsStayAboveTheKeyboardInEditMode() throws {
        let app = launchEditorFixture(
            extraEnvironment: ["AISS_FORCE_TIMELINE_INLINE_EDIT": "1"]
        )
        waitForEditorReady(app)

        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(
            keyboard.waitForExistence(timeout: 40),
            "Harness precondition unmet — edit mode never raised the software keyboard"
        )
        // Captured while the edit-mode keyboard is up. Re-querying `keyboard`
        // later can race the app's own focus churn, so the measured rect is
        // cached and every later comparison reports which rect it used.
        let editModeKeyboard = keyboard.frame

        // 플레이헤드 동작 (the 마커 추가 entry point) — one-finger double tap on
        // the touch widget, exactly the owner's route.
        let trackpad = app.descendants(matching: .any)["trackpad.timeline"].firstMatch
        XCTAssertTrue(
            trackpad.waitForExistence(timeout: 20),
            "Harness precondition unmet — trackpad.timeline missing"
        )
        let knobPopup = app.descendants(matching: .any)["popup.playhead_knob_action"].firstMatch
        trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleTap()
        XCTAssertTrue(
            knobPopup.waitForExistence(timeout: 10),
            "Trackpad double tap did not open the 플레이헤드 동작 / 마커 추가 popup"
        )
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        attach(XCUIScreen.main.screenshot(), named: "01-playhead-knob-popup-above-keyboard")
        guard let knobFrame = popupCardFrame(knobPopup) else {
            XCTFail("플레이헤드 동작 popup published no measurable card content")
            return
        }
        let knobKeyboard = liveKeyboardFrame(app) ?? editModeKeyboard
        attachMeasurement(
            "playhead_knob_popup",
            lines: [
                "app=\(rectDescription(app.frame))",
                "popup=\(rectDescription(knobFrame))",
                "edit_mode_keyboard=\(rectDescription(editModeKeyboard))",
                "compared_keyboard=\(rectDescription(knobKeyboard))",
                "keyboard_live=\(liveKeyboardFrame(app) != nil)",
                "clearance=\(knobKeyboard.minY - knobFrame.maxY)"
            ]
        )
        XCTAssertTrue(
            knobFrame.maxY <= knobKeyboard.minY,
            "플레이헤드 동작 popup runs under the keyboard: popup.maxY=\(knobFrame.maxY) keyboard.minY=\(knobKeyboard.minY)"
        )
        XCTAssertTrue(
            knobFrame.minY >= app.frame.minY,
            "플레이헤드 동작 popup was pushed off the top of the canvas: \(rectDescription(knobFrame))"
        )

        // 마커 추가/메모 -> the Marker & Memo card.
        let markerMemoButton = app.descendants(matching: .any)["button.playhead_knob.marker_memo"].firstMatch
        XCTAssertTrue(
            markerMemoButton.waitForExistence(timeout: 10),
            "플레이헤드 동작 popup is missing its 마커 추가/메모 action"
        )
        markerMemoButton.tap()

        let memoPopup = app.descendants(matching: .any)["popup.timeline_marker.memo"].firstMatch
        XCTAssertTrue(
            memoPopup.waitForExistence(timeout: 10),
            "마커 추가/메모 did not open the Marker & Memo popup"
        )

        // Focus the memo field and type — the field has to stay visible.
        let memoField = app.descendants(matching: .any)["field.timeline_marker.memo"].firstMatch
        let memoFieldExists = memoField.waitForExistence(timeout: 10)
        XCTAssertTrue(memoFieldExists, "Marker & Memo popup is missing its memo text field")
        memoField.tap()
        var memoKeyboardUp = waitFor(timeout: 10) { self.liveKeyboardFrame(app) != nil }
        if !memoKeyboardUp {
            memoField.tap()
            memoKeyboardUp = waitFor(timeout: 10) { self.liveKeyboardFrame(app) != nil }
        }
        XCTAssertTrue(
            memoKeyboardUp,
            "Tapping the memo field did not raise the software keyboard"
        )
        // Let the popup re-place itself against the newly measured keyboard.
        RunLoop.current.run(until: Date().addingTimeInterval(1.0))
        app.typeText("owner memo")
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))

        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 10),
            "Typing into the memo field did not keep a software keyboard up"
        )
        let memoKeyboard = liveKeyboardFrame(app) ?? editModeKeyboard
        guard let memoFrame = popupCardFrame(memoPopup) else {
            XCTFail("Marker & Memo popup published no measurable card content")
            return
        }
        let fieldFrame = memoField.frame
        attach(XCUIScreen.main.screenshot(), named: "02-marker-memo-popup-above-keyboard-while-typing")
        let liveKeyboardTop = memoKeyboard.minY
        attachMeasurement(
            "marker_memo_popup",
            lines: [
                "app=\(rectDescription(app.frame))",
                "popup=\(rectDescription(memoFrame))",
                "memo_field=\(rectDescription(fieldFrame))",
                "compared_keyboard=\(rectDescription(memoKeyboard))",
                "keyboard_live=\(liveKeyboardFrame(app) != nil)",
                "popup_clearance=\(liveKeyboardTop - memoFrame.maxY)",
                "field_clearance=\(liveKeyboardTop - fieldFrame.maxY)"
            ]
        )

        XCTAssertTrue(
            memoFrame.maxY <= liveKeyboardTop,
            "Marker & Memo popup runs under the keyboard: popup.maxY=\(memoFrame.maxY) keyboard.minY=\(liveKeyboardTop)"
        )
        XCTAssertTrue(
            memoFrame.minY >= app.frame.minY,
            "Marker & Memo popup was pushed off the top of the canvas: \(rectDescription(memoFrame))"
        )
        XCTAssertTrue(
            fieldFrame.maxY <= liveKeyboardTop,
            "Focused memo field is behind the keyboard: field.maxY=\(fieldFrame.maxY) keyboard.minY=\(liveKeyboardTop)"
        )

        let cancel = app.descendants(matching: .any)["button.timeline_marker.memo.cancel"].firstMatch
        if cancel.exists { cancel.tap() }
    }

    // MARK: - 2. Status log centered at the bottom-menu band bottom

    @MainActor
    func testStatusLogSitsCenteredAtTheBottomMenuBandBottomWithAPopupOpen() throws {
        let app = launchEditorFixture()
        waitForEditorReady(app)

        // A save publishes a status message, so the log has visible entries.
        let save = app.descendants(matching: .any)["button.save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 30), "Missing bottom-menu Save button")
        save.tap()

        // The container is `children: .contain`, so its frame is the union of
        // the rendered rows — it is empty until an entry exists.
        let statusLog = app.descendants(matching: .any)["label.status_log"].firstMatch
        let logRendered = waitFor(timeout: 20) {
            statusLog.exists && statusLog.frame.height > 1
        }
        XCTAssertTrue(logRendered, "Status log strip never rendered an entry after a save")

        // A popup rising from the bottom bar — the surface the owner said used
        // to swallow the log.
        let projectMenu = app.descendants(matching: .any)["button.project_menu"].firstMatch
        XCTAssertTrue(projectMenu.waitForExistence(timeout: 15), "Missing bottom-menu project button")
        projectMenu.tap()
        let projectPopup = app.descendants(matching: .any)["popup.project_menu"].firstMatch
        XCTAssertTrue(
            projectPopup.waitForExistence(timeout: 10),
            "Project menu popup did not open"
        )
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))

        let logFrame = statusLog.frame
        let appFrame = app.frame
        attach(XCUIScreen.main.screenshot(), named: "03-status-log-centered-at-band-bottom-with-popup")

        var menuFrames: [(String, CGRect)] = []
        for identifier in [
            "button.exit", "button.openFiles", "button.openVideo", "button.project_menu",
            "button.save", "button.voice", "button.youtube_chapters", "button.style",
            "button.stt_recognition", "button.settings", "button.help"
        ] {
            let element = app.descendants(matching: .any)[identifier].firstMatch
            guard element.exists else { continue }
            menuFrames.append((identifier, element.frame))
        }
        guard let menuRow = menuFrames.first(where: { $0.0 == "button.settings" })?.1
            ?? menuFrames.first?.1 else {
            XCTFail("Harness precondition unmet — no bottom-menu buttons resolved")
            return
        }
        // The menu row is centered in the footer band and the band's bottom edge
        // is the canvas bottom, so the band follows from the row's own center.
        let bandBottom = appFrame.maxY
        let bandTop = 2 * menuRow.midY - bandBottom
        let bottomMargin = bandBottom - logFrame.maxY
        let topMargin = logFrame.minY - bandTop

        attachMeasurement(
            "status_log_strip",
            lines: [
                "app=\(rectDescription(appFrame))",
                "status_log=\(rectDescription(logFrame))",
                "band=(\(bandTop) ... \(bandBottom))",
                "top_margin=\(topMargin) bottom_margin=\(bottomMargin)",
                "center_offset_x=\(logFrame.midX - appFrame.midX)"
            ] + menuFrames.map { "\($0.0)=\(rectDescription($0.1))" }
        )

        // 가운데: horizontally centered in the band.
        XCTAssertLessThanOrEqual(
            abs(logFrame.midX - appFrame.midX),
            2,
            "Status log is not horizontally centered: log.midX=\(logFrame.midX) app.midX=\(appFrame.midX)"
        )
        // Back INSIDE the bottom-menu band — build 36 floated it above the band.
        XCTAssertGreaterThanOrEqual(
            logFrame.minY,
            bandTop - 0.5,
            "Status log is above the bottom-menu band: log=\(rectDescription(logFrame)) bandTop=\(bandTop)"
        )
        XCTAssertLessThanOrEqual(
            logFrame.maxY,
            bandBottom + 0.5,
            "Status log runs past the band bottom: log=\(rectDescription(logFrame)) bandBottom=\(bandBottom)"
        )
        // 아래: anchored to the band's bottom edge, so the bottom margin is the
        // smaller of the two.
        XCTAssertLessThanOrEqual(
            bottomMargin,
            topMargin,
            "Status log is not bottom-anchored in the band: top=\(topMargin) bottom=\(bottomMargin)"
        )
        // Clear of the menu buttons themselves: the centered column is the
        // bar's own empty gap between the left and right label groups.
        for (identifier, frame) in menuFrames {
            XCTAssertFalse(
                frame.intersects(logFrame),
                "Status log overlaps \(identifier): log=\(rectDescription(logFrame)) button=\(rectDescription(frame))"
            )
        }

        let close = app.descendants(matching: .any)["button.project_menu.close"].firstMatch
        if close.exists { close.tap() }
    }

    // MARK: - Harness

    private func launchEditorFixture(
        extraEnvironment: [String: String] = [:]
    ) -> XCUIApplication {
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
        for (key, value) in extraEnvironment {
            app.launchEnvironment[key] = value
        }
        app.launch()
        // This simulator also hosts unrelated apps; make sure Taption owns the
        // foreground before any geometry is read.
        app.activate()
        _ = waitFor(timeout: 20) { app.state == .runningForeground }
        return app
    }

    /// The visible card inside a full-canvas popup root.
    ///
    /// Both marker popups own a screen-filling scrim, so the popup element's own
    /// frame is the whole canvas and says nothing about placement. The card is
    /// measured as the union of the popup's rendered content elements, which is
    /// the rect a user actually sees (its 16pt card padding sits outside it).
    private func popupCardFrame(_ popup: XCUIElement) -> CGRect? {
        let rootFrame = popup.frame
        var union: CGRect?
        for element in popup.descendants(matching: .any).allElementsBoundByIndex {
            let frame = element.frame
            guard frame.width > 1, frame.height > 1 else { continue }
            guard frame.width < rootFrame.width * 0.9 else { continue }
            union = union.map { $0.union(frame) } ?? frame
        }
        return union
    }

    private func liveKeyboardFrame(_ app: XCUIApplication) -> CGRect? {
        let keyboard = app.keyboards.firstMatch
        guard keyboard.exists else { return nil }
        let frame = keyboard.frame
        guard frame.height > 1 else { return nil }
        return frame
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

    private func waitForEditorReady(_ app: XCUIApplication) {
        let canvas = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(
            canvas.waitForExistence(timeout: 60),
            "Harness precondition unmet — editor not ready (panel.global_canvas missing)"
        )
        let trackpad = app.descendants(matching: .any)["trackpad.timeline"].firstMatch
        XCTAssertTrue(
            trackpad.waitForExistence(timeout: 20),
            "Harness precondition unmet — trackpad.timeline missing after the editor became ready"
        )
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
