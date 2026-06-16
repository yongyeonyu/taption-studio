//
//  TaptionUITests.swift
//  TaptionUITests
//
//  Created by 소설가유모씨 on 5/17/26.
//

import XCTest

final class TaptionUITests: XCTestCase {
    private let localVideoPath = "/Users/u_mo_c/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.mp4"
    private let localSrtPath = "/Users/u_mo_c/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.srt"
    private let longScrollbarSrtPath = "/Users/u_mo_c/Documents/taption/ios/Reports/Fixtures/subtitle_editor_scrollbar_long.srt"
    private let firstSubtitleText = "감사합니다"
    private let openFileTitle = "File"
    private let videoTitle = "Video"
    private let voiceLiveVADTitle = "Live VAD"
    private let voiceMarkStartTitle = "Mark Start"
    private let saveTitle = "Save"
    private let settingsTitle = "Settings"
    private let addRowTitle = "Row"
    private let addSubTitle = "Cap"
    private let captionTitle = "Caption"
    private let helpTitle = "Help"
    private let exitTitle = "Exit"
    private let seekZeroTitle = "Zero"

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.

        // In UI tests it is usually best to stop immediately when a failure occurs.
        continueAfterFailure = false

        // In UI tests it’s important to set the initial state - such as interface orientation - required for your tests before they run. The setUp method is a good place to do this.
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    private func launchAppWithLocalFixture(
        forceKeyboardLayout: Bool = false,
        forceHelpScreen: Bool = false,
        maxPreloadSegments: String = "40",
        extraEnvironment: [String: String] = [:]
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["AISS_MAX_PRELOAD_SEGMENTS"] = maxPreloadSegments
        app.launchEnvironment["AISS_PRELOAD_VIDEO_PATH"] = localVideoPath
        app.launchEnvironment["AISS_PRELOAD_SRT_PATH"] = localSrtPath
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        app.launchEnvironment["AISS_ENABLE_KEYBOARD_HIDE_DEBUG"] = "1"
        for (key, value) in extraEnvironment {
            app.launchEnvironment[key] = value
        }
        if forceKeyboardLayout {
            app.launchEnvironment["AISS_FORCE_KEYBOARD_LAYOUT"] = "1"
        }
        if forceHelpScreen {
            app.launchEnvironment["AISS_FORCE_HELP_SCREEN"] = "1"
        }
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        app.launch()
        return app
    }

    private func openHelpScreen(in app: XCUIApplication) {
        XCTAssertTrue(app.buttons[helpTitle].waitForExistence(timeout: 5), "Missing Help button")
        app.buttons[helpTitle].tap()
        XCTAssertTrue(app.descendants(matching: .any)["screen.help"].waitForExistence(timeout: 5), "Missing Help screen")
    }

    private func keyboardNavigationDebugSummary(_ app: XCUIApplication) -> String {
        let textInputs = app.textViews.allElementsBoundByIndex.prefix(6).map { element in
            "\(element.identifier):exists=\(element.exists),hittable=\(element.isHittable)"
        }.joined(separator: ";")
        let previousButton = specialElement(app, id: "button.trackpad.special.previous")
        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        let cursorRightButton = specialElement(app, id: "button.trackpad.special.cursor_right")
        let editorValue = app.descendants(matching: .any)["screen.editor"].value as? String ?? "nil"
        return [
            "keyboard=\(app.keyboards.firstMatch.exists)",
            "previous=\(previousButton.exists)/\(previousButton.isHittable)",
            "next=\(nextButton.exists)/\(nextButton.isHittable)",
            "cursorLeft=\(cursorLeftButton.exists)/\(cursorLeftButton.isHittable)",
            "cursorRight=\(cursorRightButton.exists)/\(cursorRightButton.isHittable)",
            "editorValue=\(editorValue)",
            "textInputs=[\(textInputs)]"
        ].joined(separator: " ")
    }

    private func specialElement(_ app: XCUIApplication, id: String) -> XCUIElement {
        app.descendants(matching: .any)[id]
    }

    private func keyboardHideCount(_ app: XCUIApplication) -> Int {
        let editorValue = app.descendants(matching: .any)["screen.editor"].value as? String ?? ""
        let pattern = #"keyboardHide\s+(\d+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: editorValue, range: NSRange(editorValue.startIndex..., in: editorValue)),
              let range = Range(match.range(at: 1), in: editorValue),
              let count = Int(editorValue[range]) else {
            return 0
        }
        return count
    }

    private func attachKeyboardAuditSnapshot(_ app: XCUIApplication, name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)

        let summary = XCTAttachment(string: keyboardNavigationDebugSummary(app))
        summary.name = "\(name)-debug"
        summary.lifetime = .keepAlways
        add(summary)
    }

    private func assertKeyboardRemainsVisibleWithoutHideEvent(
        _ app: XCUIApplication,
        initialHideCount: Int,
        step: String
    ) {
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "\(step) should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "\(step) must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )
        attachKeyboardAuditSnapshot(app, name: step)
    }

    private func assertHelpTextContains(_ app: XCUIApplication, _ text: String, timeout: TimeInterval = 5) {
        let predicate = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", text, text)
        let element = app.descendants(matching: .any).matching(predicate).firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "Missing Help text containing: \(text)")
    }

    @MainActor
    func testEditorAutomationIdentifiersExist() throws {
        let app = launchAppWithLocalFixture()
        print("DEBUG HIERARCHY FOR TEST: \n\(app.debugDescription)")
        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 5), "Missing screen.editor")

        XCTAssertTrue(app.buttons[openFileTitle].waitForExistence(timeout: 5), "Missing Open File button")
        XCTAssertTrue(app.buttons[videoTitle].waitForExistence(timeout: 5), "Missing Video button")
        XCTAssertTrue(app.buttons[settingsTitle].waitForExistence(timeout: 5), "Missing Settings button")
        XCTAssertTrue(app.buttons[saveTitle].waitForExistence(timeout: 5), "Missing Save button")
        XCTAssertTrue(app.buttons[captionTitle].waitForExistence(timeout: 5), "Missing Caption button")
        XCTAssertFalse(app.buttons["button.subtitle_undo"].exists, "Undo bottom-menu button should be removed")
        XCTAssertFalse(app.buttons["button.subtitle_redo"].exists, "Redo bottom-menu button should be removed")
        XCTAssertTrue(app.buttons[helpTitle].waitForExistence(timeout: 5), "Missing Help button")
        XCTAssertTrue(app.buttons[exitTitle].waitForExistence(timeout: 5), "Missing Exit button")

        XCTAssertTrue(app.buttons["button.video.playPause"].firstMatch.waitForExistence(timeout: 5), "Missing play button")
        XCTAssertTrue(app.buttons[seekZeroTitle].waitForExistence(timeout: 5), "Missing seek-zero button")
        XCTAssertTrue(app.descendants(matching: .any)["label.video.filename"].waitForExistence(timeout: 15), "Missing video filename")
        XCTAssertTrue(app.descendants(matching: .any)["button.trackpad.zoom_in"].waitForExistence(timeout: 5), "Missing trackpad zoom-in button")
        XCTAssertTrue(app.descendants(matching: .any)["button.trackpad.special.playback"].waitForExistence(timeout: 5), "Missing trackpad special play/pause button")
        XCTAssertTrue(app.buttons["Del"].waitForExistence(timeout: 5), "Missing silence-row delete button")
        XCTAssertFalse(
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "button.silence_segment_add."))
                .firstMatch
                .exists,
            "Silence rows should not show the legacy plus icon button"
        )
        XCTAssertFalse(
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "button.subtitle_segment_delete."))
                .firstMatch
                .exists,
            "Subtitle editor rows should not show the legacy x delete icon"
        )

        let subtitleTextPredicate = NSPredicate(
            format: "label CONTAINS %@ OR value CONTAINS %@",
            firstSubtitleText,
            firstSubtitleText
        )
        let subtitleText = app.descendants(matching: .any).matching(subtitleTextPredicate).firstMatch
        XCTAssertTrue(subtitleText.waitForExistence(timeout: 5), "Loaded SRT text was not shown")
    }

    @MainActor
    func testSubtitleEditorRowsHideLegacyIconButtons() throws {
        let app = launchAppWithLocalFixture()

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing screen.editor")
        XCTAssertTrue(app.buttons["Del"].waitForExistence(timeout: 5), "Missing silence-row Del button")
        XCTAssertTrue(app.buttons[addRowTitle].waitForExistence(timeout: 5), "Missing silence-row Add button")
        XCTAssertTrue(app.buttons[addSubTitle].waitForExistence(timeout: 5), "Missing silence-row Sub button")

        XCTAssertFalse(
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "button.silence_segment_add."))
                .firstMatch
                .exists,
            "Silence rows should not show the legacy plus icon button"
        )
        XCTAssertFalse(
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "button.subtitle_segment_delete."))
                .firstMatch
                .exists,
            "Subtitle editor rows should not show the legacy x delete icon"
        )
    }

    @MainActor
    func testTouchingTimelineSubtitleSegmentSelectsIt() throws {
        let app = launchAppWithLocalFixture()

        let secondSegmentTile = app.descendants(matching: .any)["tile.subtitle_segment.2"]
        XCTAssertTrue(secondSegmentTile.waitForExistence(timeout: 8), "Missing second timeline subtitle segment tile")
        XCTAssertTrue(
            (secondSegmentTile.value as? String)?.contains("selected no") == true,
            "Second timeline subtitle segment should start unselected in the preload fixture"
        )

        secondSegmentTile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        let selectedPredicate = NSPredicate(format: "value CONTAINS %@", "selected yes")
        expectation(for: selectedPredicate, evaluatedWith: secondSegmentTile)
        waitForExpectations(timeout: 5)
    }

    @MainActor
    func testTimelineInlineEditShowsSegmentTextInput() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let timelineTextInput = app.textViews
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "field.subtitle_timeline_text."))
            .firstMatch
        XCTAssertTrue(
            timelineTextInput.waitForExistence(timeout: 8),
            "Timeline inline edit should show a timeline subtitle text input: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testNarrowVideoPlayerKeepsTruncatedFilenameVisible() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
                "AISS_FORCE_EDITOR_LAYOUT_PREFERENCE_JSON": "{\"subtitleWidthFraction\":0.78,\"topHeightFraction\":0.34}"
            ]
        )

        let truncatedFilename = app.descendants(matching: .any)["label.video.filename"]
        XCTAssertTrue(truncatedFilename.waitForExistence(timeout: 12), "Missing video filename label in narrow player layout")
        XCTAssertEqual(truncatedFilename.label, "subtitle_be...mp4", "Narrow player should keep a prefix-preserving truncated filename visible")

        XCTAssertFalse(app.descendants(matching: .any)["label.video.info"].exists, "Narrow player should drop the metadata line before hiding the filename")
    }

    @MainActor
    func testGlobalCanvasAccessibilityReportsOverlapCountForCulpritRowsOnly() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_GLOBAL_CANVAS_OVERLAP": "1"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")

        let overlapPredicate = NSPredicate(format: "identifier == %@ AND value CONTAINS %@", "screen.editor", "overlap 2")
        let overlapSummary = app.descendants(matching: .any).matching(overlapPredicate).firstMatch
        XCTAssertTrue(overlapSummary.waitForExistence(timeout: 5), "Forced overlap state should keep only the two culprit rows in the overlap summary")
    }

    @MainActor
    func testSettingsPanelShowsTrackpadThemeAndTextControls() throws {
        let app = launchAppWithLocalFixture()

        let settingsButton = app.buttons[settingsTitle]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 8), "Missing Settings button")
        settingsButton.tap()

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 3), "Editor should remain visible after opening Settings")
        XCTAssertTrue(app.buttons[helpTitle].exists, "Footer should remain mounted after opening Settings")
        XCTAssertFalse(app.buttons["button.settings.done"].exists, "Settings popup should not show a visible Done button")

        let outsideCoordinate = app.coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: 0.10))
        outsideCoordinate.tap()

        XCTAssertFalse(app.buttons["button.settings.text_size.decrease"].waitForExistence(timeout: 2), "Settings popup should dismiss when tapping outside")
    }

    @MainActor
    func testSubtitleStylePopupKeepsStableFrameAcrossTabsAndDismissesOutsideTap() throws {
        let app = launchAppWithLocalFixture()

        let styleButton = app.buttons["Caption"]
        XCTAssertTrue(styleButton.waitForExistence(timeout: 8), "Missing caption button")
        styleButton.tap()

        let applyButton = app.buttons["button.subtitle_style.apply"]
        let resetButton = app.buttons["button.subtitle_style.reset"]
        XCTAssertTrue(applyButton.waitForExistence(timeout: 8), "Missing subtitle style Apply button")
        XCTAssertTrue(resetButton.exists, "Missing subtitle style Reset button")
        XCTAssertFalse(app.buttons["button.subtitle_style.cancel"].exists, "Subtitle style popup should not show a visible Cancel button")

        let textTab = app.buttons["button.subtitle_style.tab.text"]
        let effectTab = app.buttons["button.subtitle_style.tab.effect"]
        let backgroundTab = app.buttons["button.subtitle_style.tab.background"]
        XCTAssertTrue(textTab.exists, "Missing Text tab")
        XCTAssertTrue(effectTab.exists, "Missing Effect tab")
        XCTAssertTrue(backgroundTab.exists, "Missing Background tab")

        let applyFrame = applyButton.frame
        let resetFrame = resetButton.frame

        effectTab.tap()
        let effectApplyFrame = applyButton.frame
        let effectResetFrame = resetButton.frame
        XCTAssertEqual(effectApplyFrame.minY, applyFrame.minY, accuracy: 0.5, "Effect tab should keep the popup footer height stable")
        XCTAssertEqual(effectApplyFrame.width, applyFrame.width, accuracy: 0.5, "Effect tab should keep the Apply button width stable")
        XCTAssertEqual(effectResetFrame.minY, resetFrame.minY, accuracy: 0.5, "Effect tab should keep the Reset button height stable")

        backgroundTab.tap()
        let backgroundApplyFrame = applyButton.frame
        let backgroundResetFrame = resetButton.frame
        XCTAssertEqual(backgroundApplyFrame.minY, applyFrame.minY, accuracy: 0.5, "Background tab should keep the popup footer height stable")
        XCTAssertEqual(backgroundApplyFrame.width, applyFrame.width, accuracy: 0.5, "Background tab should keep the Apply button width stable")
        XCTAssertEqual(backgroundResetFrame.minY, resetFrame.minY, accuracy: 0.5, "Background tab should keep the Reset button height stable")

        let outsideCoordinate = app.coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: 0.10))
        outsideCoordinate.tap()

        XCTAssertFalse(applyButton.waitForExistence(timeout: 2), "Subtitle style popup should dismiss when tapping outside")
    }

    @MainActor
    func testFloatingKeyboardNavigationOverlayAppearsForSubtitleEditorEdit() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let previousButton = specialElement(app, id: "button.trackpad.special.previous")
        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        let cursorRightButton = specialElement(app, id: "button.trackpad.special.cursor_right")

        XCTAssertTrue(previousButton.waitForExistence(timeout: 8), "Missing edit-mode special widget")
        XCTAssertTrue(nextButton.isEnabled, "Subtitle editor mode should enable the row-next button")
        XCTAssertTrue(cursorLeftButton.isEnabled, "Subtitle editor mode should enable the cursor-left button")
        XCTAssertTrue(cursorRightButton.isEnabled, "Subtitle editor mode should enable the cursor-right button")
    }

    @MainActor
    func testSubtitleEditorKeyboardNavigationKeepsKeyboardVisibleAcrossRows() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let previousButton = specialElement(app, id: "button.trackpad.special.previous")
        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        let cursorRightButton = specialElement(app, id: "button.trackpad.special.cursor_right")

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing edit-mode special widget")
        XCTAssertTrue(cursorLeftButton.exists, "Missing edit-mode cursor-left button")
        XCTAssertTrue(cursorRightButton.exists, "Missing edit-mode cursor-right button")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing software keyboard for subtitle editor edit")

        let initialHideCount = keyboardHideCount(app)
        nextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Moving to the next subtitle row should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "Moving to the next subtitle row must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )

        previousButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Moving back to the previous subtitle row should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "Moving back to the previous subtitle row must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )

        cursorLeftButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Cursor-left special button should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "Cursor-left special button must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )

        cursorLeftButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        cursorRightButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Cursor-right special button should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "Cursor-right special button must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testLandscapeEditModeKeyboardAuditKeepsKeyboardForSpecialButtonsAndTrackpad() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let previousButton = specialElement(app, id: "button.trackpad.special.previous")
        let trackpad = app.descendants(matching: .any)["trackpad.timeline"]

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing landscape edit-mode next button")
        XCTAssertTrue(previousButton.waitForExistence(timeout: 8), "Missing landscape edit-mode previous button")
        XCTAssertTrue(trackpad.waitForExistence(timeout: 8), "Missing landscape trackpad")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing landscape software keyboard")

        let initialHideCount = keyboardHideCount(app)
        attachKeyboardAuditSnapshot(app, name: "landscape-edit-initial")

        nextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "landscape-after-next"
        )

        previousButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "landscape-after-previous"
        )

        let trackpadStart = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.50))
        let trackpadEnd = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.50))
        trackpadStart.press(forDuration: 0.05, thenDragTo: trackpadEnd)
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "landscape-after-trackpad-drag"
        )
    }

    @MainActor
    func testSubtitleEditorKeyboardHideDismissesEditMode() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        XCTAssertTrue(cursorLeftButton.waitForExistence(timeout: 8), "Missing edit-mode special widget")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing software keyboard for subtitle editor edit")

        let hideButton = app.keyboards.firstMatch.buttons
            .matching(NSPredicate(format: "label CONTAINS[c] %@ OR identifier CONTAINS[c] %@", "hide", "hide"))
            .firstMatch
        XCTAssertTrue(hideButton.waitForExistence(timeout: 5), "Missing software keyboard hide button")

        hideButton.tap()

        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 1.5), "Keyboard hide should dismiss the software keyboard")
        XCTAssertFalse(cursorLeftButton.waitForExistence(timeout: 1.5), "Keyboard hide should leave subtitle edit mode")
    }

    @MainActor
    func testSubtitleEditorReturnEndsTextInput() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        XCTAssertTrue(cursorLeftButton.waitForExistence(timeout: 8), "Missing edit-mode special widget")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing software keyboard for subtitle editor edit")

        app.typeKey(.return, modifierFlags: [])

        XCTAssertFalse(cursorLeftButton.waitForExistence(timeout: 1.5), "Return should end subtitle text input")
    }

    @MainActor
    func testFloatingKeyboardNavigationOverlayShowsControlsForTimelineEdit() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_TIMELINE_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "timeline"
            ]
        )

        let previousButton = specialElement(app, id: "button.trackpad.special.previous")
        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        let cursorRightButton = specialElement(app, id: "button.trackpad.special.cursor_right")

        XCTAssertTrue(previousButton.waitForExistence(timeout: 8), "Missing timeline edit special widget")
        XCTAssertTrue(nextButton.isEnabled, "Timeline mode should keep the row-next button active")
        XCTAssertTrue(cursorLeftButton.isEnabled, "Timeline mode should keep the cursor-left button active")
        XCTAssertTrue(cursorRightButton.isEnabled, "Timeline mode should keep the cursor-right button active")
    }

    @MainActor
    func testPortraitEditorAutomationIdentifiersExist() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture()

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing screen.editor in portrait")
        XCTAssertTrue(app.buttons[openFileTitle].waitForExistence(timeout: 5), "Missing Open File button in portrait")
        XCTAssertTrue(app.buttons[videoTitle].waitForExistence(timeout: 5), "Missing Video button in portrait")
        XCTAssertTrue(app.buttons[saveTitle].waitForExistence(timeout: 5), "Missing Save button in portrait")
        XCTAssertTrue(app.buttons[captionTitle].waitForExistence(timeout: 5), "Missing Caption button in portrait")
        XCTAssertTrue(app.buttons[settingsTitle].waitForExistence(timeout: 5), "Missing Settings button in portrait")
        XCTAssertTrue(app.buttons[helpTitle].waitForExistence(timeout: 5), "Missing Help button in portrait")
        XCTAssertTrue(app.buttons[exitTitle].waitForExistence(timeout: 5), "Missing Exit button in portrait")
        XCTAssertTrue(specialElement(app, id: "button.trackpad.special.previous").waitForExistence(timeout: 5), "Missing portrait special previous button")
        XCTAssertTrue(specialElement(app, id: "button.trackpad.special.next").exists, "Missing portrait special next button")
        XCTAssertTrue(specialElement(app, id: "button.trackpad.special.playback").exists, "Missing portrait playback button")
        XCTAssertTrue(specialElement(app, id: "button.trackpad.special.repeat").exists, "Missing portrait repeat button")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Portrait normal mode should not auto-open the keyboard")
    }

    @MainActor
    func testPortraitSubtitleEditorSpecialButtonsKeepKeyboardVisibleAcrossRows() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let previousButton = specialElement(app, id: "button.trackpad.special.previous")
        let cursorLeftButton = specialElement(app, id: "button.trackpad.special.cursor_left")
        let cursorRightButton = specialElement(app, id: "button.trackpad.special.cursor_right")

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing portrait edit-mode special widget")
        XCTAssertTrue(cursorLeftButton.waitForExistence(timeout: 8), "Missing portrait cursor-left button")
        XCTAssertTrue(cursorRightButton.waitForExistence(timeout: 8), "Missing portrait cursor-right button")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing software keyboard for portrait subtitle editor edit")

        let initialHideCount = keyboardHideCount(app)
        nextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Portrait next-row navigation should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "Portrait next-row navigation must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )

        previousButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Portrait previous-row navigation should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "Portrait previous-row navigation must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )

        cursorLeftButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Portrait cursor-left special button should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "Portrait cursor-left special button must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )

        cursorLeftButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        cursorRightButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 2),
            "Portrait cursor-right special button should keep the keyboard visible: \(keyboardNavigationDebugSummary(app))"
        )
        XCTAssertEqual(
            keyboardHideCount(app),
            initialHideCount,
            "Portrait cursor-right special button must not trigger keyboard hide/recreate: \(keyboardNavigationDebugSummary(app))"
        )
    }

    @MainActor
    func testPortraitEditModeKeyboardAuditKeepsKeyboardForSpecialButtonsAndTrackpad() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let nextButton = specialElement(app, id: "button.trackpad.special.next")
        let previousButton = specialElement(app, id: "button.trackpad.special.previous")
        let trackpad = app.descendants(matching: .any)["trackpad.timeline"]

        XCTAssertTrue(nextButton.waitForExistence(timeout: 8), "Missing portrait edit-mode next button")
        XCTAssertTrue(previousButton.waitForExistence(timeout: 8), "Missing portrait edit-mode previous button")
        XCTAssertTrue(trackpad.waitForExistence(timeout: 8), "Missing portrait trackpad")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing portrait software keyboard")

        let initialHideCount = keyboardHideCount(app)
        attachKeyboardAuditSnapshot(app, name: "portrait-edit-initial")

        nextButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-after-next"
        )

        previousButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-after-previous"
        )

        let trackpadStart = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.50))
        let trackpadEnd = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.50))
        trackpadStart.press(forDuration: 0.05, thenDragTo: trackpadEnd)
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "portrait-after-trackpad-drag"
        )
    }

    @MainActor
    func testVideoWidgetTapKeepsSubtitleEditorKeyboardVisible() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1",
                "AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE": "subtitleEditor",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing editor screen")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), "Missing software keyboard for subtitle-editor edit")
        let videoPanel = app.descendants(matching: .any)["panel.video_player"]
        XCTAssertTrue(videoPanel.waitForExistence(timeout: 8), "Missing video panel")
        let playPauseButton = app.buttons["button.video.playPause"].firstMatch
        XCTAssertTrue(playPauseButton.waitForExistence(timeout: 8), "Missing footer play button")
        let initialHideCount = keyboardHideCount(app)

        videoPanel.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.50)).tap()
        assertKeyboardRemainsVisibleWithoutHideEvent(
            app,
            initialHideCount: initialHideCount,
            step: "landscape-after-video-widget-tap"
        )
        XCTAssertTrue(playPauseButton.exists, "The play button should remain available")
    }

    /*
    @MainActor
    func testVoiceBoundaryPanelCreatesTemporarySegment() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_VOICE_INPUT_PANEL": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 5), "Missing screen.editor")
        XCTAssertTrue(app.buttons[voiceMarkStartTitle].waitForExistence(timeout: 8), "Missing Mark Start button")
        XCTAssertTrue(app.descendants(matching: .any)["label.voice_input.current"].waitForExistence(timeout: 5), "Missing Voice current label")
    }
    */

    @MainActor
    func testVoiceSpeechPanelAppliesMockTranscriptToPlaceholder() throws {
        let transcript = "Mock voice line"
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_PRELOAD_VOICE_INPUT_PLACEHOLDER": "1",
                "AISS_FORCE_VOICE_SPEECH_PANEL": "1",
                "AISS_MOCK_VOICE_INPUT_TRANSCRIPT": transcript,
                "AISS_PRODUCT_SURFACE": "beta"
            ]
        )

        let recordButton = app.descendants(matching: .any)["button.trackpad.special.record"].firstMatch
        XCTAssertTrue(recordButton.waitForExistence(timeout: 8), "Missing Special Record button")
        recordButton.tap()

        XCTAssertTrue(recordButton.waitForExistence(timeout: 5), "Missing Special Record button to stop")
        recordButton.tap()

        let transcriptPredicate = NSPredicate(
            format: "label CONTAINS %@ OR value CONTAINS %@",
            transcript,
            transcript
        )
        let transcriptText = app.descendants(matching: .any).matching(transcriptPredicate).firstMatch
        XCTAssertTrue(transcriptText.waitForExistence(timeout: 5), "Mock transcript was not applied")
    }

    /*
    @MainActor
    func testVoiceLiveVADPanelAppliesMockDetectedSegments() throws {
        let firstLine = "First live voice line"
        let secondLine = "Second live voice line"
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_VOICE_INPUT_PANEL": "1",
                "AISS_MOCK_VOICE_LIVE_VAD_SEGMENTS": "2.2-3.0:\(firstLine)|3.4-4.2:\(secondLine)",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let boundaryLiveVADButton = app.buttons[voiceLiveVADTitle]
        XCTAssertTrue(boundaryLiveVADButton.waitForExistence(timeout: 8), "Missing Live VAD button in Voice panel")
        boundaryLiveVADButton.tap()

        XCTAssertTrue(app.buttons["button.voice_input.start_live_vad"].waitForExistence(timeout: 5), "Missing live VAD start button")

        app.buttons["button.voice_input.start_live_vad"].tap()
        XCTAssertTrue(app.buttons["button.voice_input.stop_live_vad"].waitForExistence(timeout: 5), "Missing live VAD stop button")
        app.buttons["button.voice_input.stop_live_vad"].tap()

        let firstLinePredicate = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", firstLine, firstLine)
        let firstLineElement = app.descendants(matching: .any).matching(firstLinePredicate).firstMatch
        XCTAssertTrue(firstLineElement.waitForExistence(timeout: 5), "First mock live VAD subtitle was not applied")
        let secondLinePredicate = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", secondLine, secondLine)
        let secondLineElement = app.descendants(matching: .any).matching(secondLinePredicate).firstMatch
        XCTAssertTrue(secondLineElement.waitForExistence(timeout: 5), "Second mock live VAD subtitle was not applied")
    }

    @MainActor
    func testVoiceLiveVADPanelCancelsWhenTappingOutsidePanel() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_FORCE_VOICE_LIVE_VAD_PANEL": "1",
                "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"
            ]
        )

        let panel = app.descendants(matching: .any)["panel.voice_input_live_vad"]
        XCTAssertTrue(panel.waitForExistence(timeout: 8), "Missing live VAD panel")

        let outsideCoordinate = app.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.18))
        outsideCoordinate.tap()

        XCTAssertFalse(panel.waitForExistence(timeout: 2), "Live VAD panel should dismiss after tapping outside")
        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].exists, "Editor should remain visible after outside-tap dismiss")
    }
    */

    @MainActor
    func testTimelineRenderingBenchmarkVariants() throws {
        let variants: [(name: String, environment: [String: String])] = [
            (
                "baseline_group_margin060_columnsBaseline",
                [
                    "AISS_SUBTITLE_SEGMENT_DRAWING_GROUP": "1",
                    "AISS_SUBTITLE_RENDER_MARGIN_FACTOR": "0.60",
                    "AISS_WAVEFORM_COLUMNS_MODE": "baseline"
                ]
            ),
            (
                "noGroup_margin060_columnsOptimized",
                [
                    "AISS_SUBTITLE_SEGMENT_DRAWING_GROUP": "0",
                    "AISS_SUBTITLE_RENDER_MARGIN_FACTOR": "0.60",
                    "AISS_WAVEFORM_COLUMNS_MODE": "optimized"
                ]
            ),
            (
                "noGroup_margin045_columnsOptimized",
                [
                    "AISS_SUBTITLE_SEGMENT_DRAWING_GROUP": "0",
                    "AISS_SUBTITLE_RENDER_MARGIN_FACTOR": "0.45",
                    "AISS_WAVEFORM_COLUMNS_MODE": "optimized"
                ]
            ),
            (
                "noGroup_margin035_columnsOptimized",
                [
                    "AISS_SUBTITLE_SEGMENT_DRAWING_GROUP": "0",
                    "AISS_SUBTITLE_RENDER_MARGIN_FACTOR": "0.35",
                    "AISS_WAVEFORM_COLUMNS_MODE": "optimized"
                ]
            )
        ]
        var results: [(name: String, averageMS: Double)] = []

        for variant in variants {
            var samples: [Double] = []
            for sampleIndex in 0..<3 {
                let start = CFAbsoluteTimeGetCurrent()
                let app = launchAppWithLocalFixture(
                    maxPreloadSegments: "160",
                    extraEnvironment: variant.environment
                )
                XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 8), "Missing screen.editor for \(variant.name)")
                XCTAssertTrue(app.staticTexts["subtitle_bench_60s_1080p.mp4"].waitForExistence(timeout: 8), "Missing fixture filename for \(variant.name)")
                let subtitleTextPredicate = NSPredicate(
                    format: "label CONTAINS %@ OR value CONTAINS %@",
                    firstSubtitleText,
                    firstSubtitleText
                )
                let subtitleText = app.descendants(matching: .any).matching(subtitleTextPredicate).firstMatch
                XCTAssertTrue(subtitleText.waitForExistence(timeout: 8), "Loaded SRT text was not shown for \(variant.name)")
                let elapsedMS = (CFAbsoluteTimeGetCurrent() - start) * 1_000
                samples.append(elapsedMS)
                print("BENCHMARK timeline_render variant=\(variant.name) sample=\(sampleIndex + 1) elapsed_ms=\(formattedBenchmark(elapsedMS))")
                app.terminate()
            }
            let average = samples.reduce(0, +) / Double(max(1, samples.count))
            results.append((variant.name, average))
            let sampleText = samples.map(formattedBenchmark).joined(separator: ",")
            print("BENCHMARK_RESULT timeline_render variant=\(variant.name) average_ms=\(formattedBenchmark(average)) samples=\(sampleText)")
        }

        guard let best = results.min(by: { $0.averageMS < $1.averageMS }) else {
            XCTFail("No benchmark result")
            return
        }
        print("BENCHMARK_BEST timeline_render variant=\(best.name) average_ms=\(formattedBenchmark(best.averageMS))")
        XCTAssertGreaterThan(best.averageMS, 0)
    }

    @MainActor
    func testKeyboardFocusedLayoutShowsWaveformEditBar() throws {
        let app = launchAppWithLocalFixture(forceKeyboardLayout: true)

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 5), "Missing screen.editor")
        XCTAssertTrue(app.staticTexts["Describe the edit..."].waitForExistence(timeout: 5), "Missing keyboard edit prompt")
        XCTAssertFalse(app.buttons[saveTitle].exists, "Bottom menu should be hidden in keyboard-focused layout")
        XCTAssertFalse(app.buttons[openFileTitle].exists, "Open File should be hidden in keyboard-focused layout")

        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "keyboard-focused-layout"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testSubtitleEditorSingleTapSelectsAndDoubleTapEdits() throws {
        let app = launchAppWithLocalFixture()

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 5), "Missing screen.editor")

        let textPredicate = NSPredicate(
            format: "identifier == %@ AND label CONTAINS %@",
            "row.subtitle_segment.1",
            firstSubtitleText
        )
        let subtitleText = app.staticTexts.matching(textPredicate).firstMatch
        XCTAssertTrue(subtitleText.waitForExistence(timeout: 5), "Missing first subtitle text")

        let textView = app.textViews.firstMatch
        XCTAssertFalse(textView.exists, "Subtitle text view should not be editing before a tap")

        subtitleText.tap()
        XCTAssertFalse(textView.waitForExistence(timeout: 0.8), "Single tap should select only and must not open the keyboard text field")

        subtitleText.doubleTap()
        XCTAssertTrue(textView.waitForExistence(timeout: 2), "Double tap should open subtitle editor text mode")
        XCTAssertTrue(app.buttons[saveTitle].waitForExistence(timeout: 1), "Subtitle editor edit mode should keep the bottom menu visible")
        XCTAssertTrue(app.buttons[seekZeroTitle].waitForExistence(timeout: 1), "Subtitle editor edit mode should keep the video player controls visible")

        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "subtitle-editor-double-tap-edit"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testSubtitleEditorScrollbarDragRevealsLowerRows() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: [
                "AISS_PRELOAD_SRT_PATH": longScrollbarSrtPath
            ]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 5), "Missing screen.editor")
        let firstRow = app.otherElements["row.subtitle_segment.1"]
        XCTAssertTrue(firstRow.waitForExistence(timeout: 5), "Missing first scrollbar fixture row")
        let lowerRow = app.otherElements["row.subtitle_segment.15"]
        XCTAssertTrue(lowerRow.waitForExistence(timeout: 5), "Missing lower scrollbar fixture row")
        XCTAssertFalse(lowerRow.isHittable, "Lower scrollbar fixture row should start offscreen")
        let initialLowerRowFrame = lowerRow.frame
        let scrollbar = app.descendants(matching: .any)["scrollbar.subtitle_editor"]
        XCTAssertTrue(scrollbar.waitForExistence(timeout: 5), "Missing subtitle editor scrollbar")
        let initialScrollbarValue = scrollbar.value as? String

        let start = scrollbar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.24))
        let end = scrollbar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.94))
        start.press(forDuration: 0.05, thenDragTo: end)
        let draggedScrollbarValue = scrollbar.value as? String

        XCTAssertNotEqual(initialScrollbarValue, draggedScrollbarValue, "Scrollbar drag should change the scroll progress")

        XCTAssertTrue(lowerRow.waitForExistence(timeout: 2), "Lower scrollbar fixture row disappeared unexpectedly")
        let draggedLowerRowFrame = lowerRow.frame
        XCTAssertLessThan(
            draggedLowerRowFrame.minY,
            initialLowerRowFrame.minY - 40,
            "Scrollbar drag should move lower rows upward"
        )

        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "subtitle-editor-scrollbar-drag"
        attachment.lifetime = .keepAlways
        add(attachment)

        let frameAttachment = XCTAttachment(
            string: "lower row frame before: \(initialLowerRowFrame) after: \(draggedLowerRowFrame)"
        )
        frameAttachment.name = "subtitle-editor-scrollbar-drag-frames"
        frameAttachment.lifetime = .keepAlways
        add(frameAttachment)
    }

    @MainActor
    func testExitButtonClosesLoadedSession() throws {
        let app = launchAppWithLocalFixture()

        XCTAssertTrue(app.buttons[exitTitle].waitForExistence(timeout: 5), "Missing Exit button")
        app.buttons[exitTitle].tap()

        XCTAssertTrue(app.staticTexts["No subtitles loaded."].waitForExistence(timeout: 5), "Exit did not close subtitle session")
        XCTAssertFalse(app.staticTexts["subtitle_bench_60s_1080p.mp4"].exists, "Exit did not clear loaded video filename")
    }

    @MainActor
    func testHelpButtonOpensHelpScreen() throws {
        let app = launchAppWithLocalFixture()

        openHelpScreen(in: app)

        XCTAssertTrue(app.descendants(matching: .any)["panel.help.topic_list"].waitForExistence(timeout: 5), "Missing Help topic list")
        XCTAssertTrue(app.descendants(matching: .any)["panel.help.topic_detail"].waitForExistence(timeout: 5), "Missing Help topic detail")
        XCTAssertTrue(app.staticTexts["Feature guide for the mobile subtitle editor."].waitForExistence(timeout: 5), "Missing Help subtitle")
        XCTAssertTrue(app.staticTexts["1. Open Files"].waitForExistence(timeout: 5), "Missing Open Files help topic")
        XCTAssertTrue(app.descendants(matching: .any)["label.help.version"].waitForExistence(timeout: 5), "Missing Help version label")

        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5), "Missing Help close button")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["screen.editor"].waitForExistence(timeout: 5), "Editor did not return after closing Help")
    }

    @MainActor
    func testHelpTopicSelectionChangesDetailContent() throws {
        let app = launchAppWithLocalFixture()

        openHelpScreen(in: app)

        let playheadTopic = app.buttons["button.help.topic.help-playhead"]
        XCTAssertTrue(playheadTopic.waitForExistence(timeout: 5), "Missing Playhead Help topic button")
        playheadTopic.tap()

        XCTAssertTrue(app.staticTexts["5. Playhead Features"].waitForExistence(timeout: 5), "Playhead Help topic did not become visible")
        assertHelpTextContains(app, "Drag the green vertical playhead")
        assertHelpTextContains(app, "Swipe the green playhead handle upward")
        assertHelpTextContains(app, "Swipe the green playhead handle downward")

        let touchTopic = app.buttons["button.help.topic.help-touch-widget"]
        XCTAssertTrue(touchTopic.waitForExistence(timeout: 5), "Missing Touch Widget Help topic button")
        touchTopic.tap()

        XCTAssertTrue(app.staticTexts["6. Touch Widget"].waitForExistence(timeout: 5), "Touch Widget Help topic did not become visible")
        assertHelpTextContains(app, "Pinch or spread two fingers")
        assertHelpTextContains(app, "Press and hold the touch widget")
    }

    @MainActor
    func testCompactHelpScreenUsesHorizontalTopicStrip() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = launchAppWithLocalFixture(
            forceHelpScreen: true,
            extraEnvironment: ["AISS_FORCE_COMPACT_HELP": "1"]
        )

        XCTAssertTrue(app.descendants(matching: .any)["screen.help"].waitForExistence(timeout: 5), "Missing compact Help screen")
        XCTAssertTrue(app.descendants(matching: .any)["panel.help.topic_list"].waitForExistence(timeout: 5), "Missing compact Help topic strip")
        XCTAssertTrue(app.buttons["button.help.topic.help-file-open"].waitForExistence(timeout: 5), "Missing compact Open Files topic")
        XCTAssertTrue(app.buttons["button.help.topic.help-video-player"].waitForExistence(timeout: 5), "Missing compact Video Player topic")
        XCTAssertFalse(app.staticTexts["Topics"].exists, "Compact Help should use a horizontal topic strip without the sidebar heading")

        let openFilesTopic = app.buttons["button.help.topic.help-file-open"]
        openFilesTopic.tap()
        if !app.staticTexts["1. Open Files"].waitForExistence(timeout: 1) {
            openFilesTopic.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        XCTAssertTrue(app.staticTexts["1. Open Files"].waitForExistence(timeout: 5), "Open Files Help topic did not become visible")
        assertHelpTextContains(app, "same-basename")
    }

    @MainActor
    func testHomeExitButtonTerminatesApp() throws {
        let app = XCUIApplication()
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        app.launch()

        XCTAssertTrue(app.buttons[exitTitle].waitForExistence(timeout: 5), "Missing Exit button on Home")
        app.buttons[exitTitle].tap()

        let terminated = NSPredicate(format: "state == %d", XCUIApplication.State.notRunning.rawValue)
        expectation(for: terminated, evaluatedWith: app)
        waitForExpectations(timeout: 5)
    }

    @MainActor
    func testFreshLaunchShowsOpenFileInsteadOfFolderPrompt() throws {
        let app = XCUIApplication()
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        app.launch()

        XCTAssertTrue(app.buttons[openFileTitle].waitForExistence(timeout: 5), "Missing Open File button on fresh launch")
        XCTAssertFalse(app.staticTexts["Allow Folder Access"].exists, "Startup folder prompt should not appear on fresh launch")
    }

    @MainActor
    func testPlayButtonAdvancesVideoClock() throws {
        let app = launchAppWithLocalFixture()

        let timeLabel = app.descendants(matching: .any)["label.video.time"]
        XCTAssertTrue(timeLabel.waitForExistence(timeout: 8), "Missing label.video.time")
        let startValue = timeLabel.label

        let playButton = app.descendants(matching: .any)["button.video.playPause"].firstMatch
        XCTAssertTrue(playButton.waitForExistence(timeout: 5), "Missing play button")
        playButton.tap()

        let advanced = NSPredicate(format: "label != %@", startValue)
        expectation(for: advanced, evaluatedWith: timeLabel)
        waitForExpectations(timeout: 5)
    }

    @MainActor
    func testTrackpadSpecialAreaWholeBoxTogglesPlaybackState() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: ["AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"]
        )

        let playbackButton = specialElement(app, id: "button.trackpad.special.playback")
        XCTAssertTrue(playbackButton.waitForExistence(timeout: 5), "Missing special playback button")
        playbackButton.tap()

        let footerPlayButton = app.buttons["button.video.playPause"].firstMatch
        XCTAssertTrue(footerPlayButton.waitForExistence(timeout: 5), "Missing footer play button")
        XCTAssertEqual(footerPlayButton.label, "Pause", "Footer play button did not switch to pause after tapping the special playback button")
    }

    @MainActor
    func testTrackpadDragKeepsMovedFrameAfterRelease() throws {
        let app = launchAppWithLocalFixture()

        let showTenSecondsButton = app.descendants(matching: .any)["button.trackpad.show_ten_seconds"]
        XCTAssertTrue(showTenSecondsButton.waitForExistence(timeout: 5), "Missing trackpad ten-second zoom button")
        showTenSecondsButton.tap()

        let trackpad = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ OR label == %@", "trackpad.timeline", "Timeline Trackpad"))
            .firstMatch
        XCTAssertTrue(trackpad.waitForExistence(timeout: 5), "Missing trackpad.timeline")

        let timeLabel = app.descendants(matching: .any)["label.video.time"]
        XCTAssertTrue(timeLabel.waitForExistence(timeout: 5), "Missing label.video.time")
        let startValue = timeLabel.label

        let dragStart = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5))
        let dragEnd = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5))
        dragStart.press(forDuration: 0.05, thenDragTo: dragEnd)

        let movedPredicate = NSPredicate(format: "label != %@", startValue)
        expectation(for: movedPredicate, evaluatedWith: timeLabel)
        waitForExpectations(timeout: 5)

        let settledValue = timeLabel.label
        RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        XCTAssertEqual(
            timeLabel.label,
            settledValue,
            "Trackpad release should keep the dragged frame instead of snapping after lift"
        )

        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "trackpad-edge-drag-settled-frame"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testVideoPanelVolumeSliderCanBeDragged() throws {
        let app = launchAppWithLocalFixture(
            extraEnvironment: ["AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"]
        )

        let filenameLabel = app.descendants(matching: .any)["label.video.filename"]
        XCTAssertTrue(filenameLabel.waitForExistence(timeout: 12), "Missing filename label (video loaded check)")


        let slider = app.descendants(matching: .any)["slider.video_panel.volume"]
        XCTAssertTrue(slider.waitForExistence(timeout: 10), "Missing volume slider on loaded video player")

        let sliderTop = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
        let sliderBottom = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        sliderTop.press(forDuration: 0.05, thenDragTo: sliderBottom)

        RunLoop.current.run(until: Date().addingTimeInterval(0.6))

        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "video-player-volume-slider-drag"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testRealVideoWaveformLoads() throws {
        let app = launchAppWithLocalFixture()

        let editorScreen = app.otherElements["screen.editor"].firstMatch
        XCTAssertTrue(editorScreen.waitForExistence(timeout: 8), "Missing screen.editor")

        let waveformPanel = app.otherElements.matching(NSPredicate(format: "label == %@", "Waveform")).firstMatch
        XCTAssertTrue(waveformPanel.waitForExistence(timeout: 8), "Missing waveform panel")
        XCTAssertFalse(
            app.staticTexts["No waveform loaded."].exists,
            "Waveform panel should not fall back to the empty state for the local fixture"
        )

        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "real-video-waveform-loaded"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func formattedBenchmark(_ value: Double) -> String {
        String(format: "%.3f", value)
    }

    @MainActor
    func testLaunchPerformance() throws {
        // This measures how long it takes to launch your application.
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
