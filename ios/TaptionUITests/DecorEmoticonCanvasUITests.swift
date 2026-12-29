import XCTest

/// `EMOCNV1209`: with a real project open, the Emoticon Canvas row is under
/// the global canvas, its add button opens the add menu where the subtitle
/// list is, a new sticker shows as a bar with its menu open, and the back
/// button returns through the add menu to the subtitle list.
final class DecorEmoticonCanvasUITests: XCTestCase {
    @MainActor
    private func openSample() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["TAPTION_HELP_SHOT"] = "guide-capture"
        app.launchEnvironment["AISS_HELP_START_STATE"] = "start-ch2"
        app.launchEnvironment["AISS_HELP_START_STATE_BUILD"] = "0"
        app.launch()
        XCTAssertTrue(HelpCaptureSession(app: app, test: self).waitReady(timeout: 90), "start-ch2 never became ready")

        return app
    }

    @MainActor
    private func dismissKeyboardIfShown(_ app: XCUIApplication) {
        let keyboard = app.keyboards.firstMatch
        // A hardware keyboard can leave a zero-height keyboard node and a
        // "Hide keyboard" button below the window in the accessibility tree.
        let window = app.frame
        func isVisible() -> Bool {
            keyboard.exists && !keyboard.frame.intersection(window).isEmpty
        }
        guard isVisible() else { return }
        let hide = app.buttons.matching(NSPredicate(
            format: "label IN %@", ["Hide keyboard", "Hide Keyboard", "키보드 가리기", "키보드 숨기기"]
        )).firstMatch
        XCTAssertTrue(hide.waitForExistence(timeout: 5))
        hide.tap()
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 8) || !isVisible())
    }

    @MainActor
    func testPlaceSearchFiltersAndInsertsOnlyTheSelectedLandmark() throws {
        let app = openSample()
        defer { app.terminate() }
        func element(_ identifier: String) -> XCUIElement {
            app.descendants(matching: .any)[identifier].firstMatch
        }
        let add = element("button.emoticon_canvas.add")
        XCTAssertTrue(add.waitForExistence(timeout: 15))
        add.tap()
        let places = element("button.decor.emoji_category.places")
        XCTAssertTrue(places.waitForExistence(timeout: 10))
        places.tap()
        XCTAssertTrue(places.isSelected)
        let region = element("picker.decor.places.region")
        XCTAssertTrue(region.waitForExistence(timeout: 5))
        region.tap()
        let seoul = app.buttons.matching(NSPredicate(format: "label IN %@", ["서울", "Seoul"])).firstMatch
        XCTAssertTrue(seoul.waitForExistence(timeout: 5))
        seoul.tap()
        let palace = element("button.decor.add.builtin.studio.place_kr_gyeongbokgung")
        let tower = element("button.decor.add.builtin.studio.place_kr_namsan")
        XCTAssertTrue(tower.waitForExistence(timeout: 5))
        let search = element("field.decor.places.search")
        search.tap()
        let query = "Gyeongbokgung"
        search.typeText(query)
        // The keyboard can finish synthesizing input before the app has
        // delivered every character to the SwiftUI text field.
        let typed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", query), object: search
        )
        XCTAssertEqual(XCTWaiter.wait(for: [typed], timeout: 30), .completed)
        dismissKeyboardIfShown(app)
        XCTAssertEqual(search.value as? String, query)
        XCTAssertTrue(palace.waitForExistence(timeout: 8))
        XCTAssertTrue(tower.waitForNonExistence(timeout: 5))
        // The lazy grid can report no AX hit point after filtering. Use
        // the visible tile itself and verify the resulting editor state.
        XCTAssertTrue(palace.label.contains(query) || palace.label.contains("경복궁"))
        let tile = palace.frame
        XCTAssertFalse(tile.isEmpty)
        XCTAssertTrue(app.frame.contains(CGPoint(x: tile.midX, y: tile.midY)))
        palace.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(element("bar.emoticon_canvas.0").waitForExistence(timeout: 10))
        XCTAssertTrue(element("button.decor.delete").exists)
        save(screenshot: "landmark-insertion")
    }

    @MainActor
    func testBubbleEditsKeepTheTextWhenChangingFontAndSize() throws {
        let app = openSample()
        defer { app.terminate() }
        func element(_ identifier: String) -> XCUIElement {
            app.descendants(matching: .any)[identifier].firstMatch
        }
        let add = element("button.emoticon_canvas.add")
        XCTAssertTrue(add.waitForExistence(timeout: 15))
        add.tap()
        let text = element("tab.decor.add.text")
        XCTAssertTrue(text.waitForExistence(timeout: 10))
        text.tap()
        let bubble = element("button.decor.add.builtin.text.bubbles_whisper")
        XCTAssertTrue(bubble.waitForExistence(timeout: 8))
        bubble.tap()
        let field = element("field.decor.text")
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        let original = try XCTUnwrap(field.value as? String)
        let type = app.descendants(matching: .any).matching(
            NSPredicate(format: "label IN %@", ["글꼴과 간격", "Typography"])
        ).firstMatch
        XCTAssertTrue(type.waitForExistence(timeout: 5))
        type.tap()
        let size = element("slider.decor.type_size")
        XCTAssertTrue(size.waitForExistence(timeout: 5))
        size.adjust(toNormalizedSliderPosition: 0.21)
        let small = try XCTUnwrap(size.value as? String)
        size.adjust(toNormalizedSliderPosition: 0.61)
        XCTAssertNotEqual(size.value as? String, small)
        let font = element("picker.decor.font")
        font.tap()
        // The menu lists installed families, not individual typefaces.
        let choice = app.buttons["Arial"].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.tap()
        XCTAssertTrue(font.label.contains("Arial"))
        XCTAssertEqual(field.value as? String, original)
        field.tap()
        field.typeText("2026")
        dismissKeyboardIfShown(app)
        XCTAssertTrue((field.value as? String)?.contains("2026") == true)
        XCTAssertTrue(element("bar.emoticon_canvas.0").exists)
        save(screenshot: "bubble-font-and-size")
    }

    @MainActor
    func testGridMenuTogglesWithoutStartingPlayback() throws {
        let app = openSample()
        defer { app.terminate() }
        let grid = app.buttons["button.video.decor_grid"].firstMatch
        let play = app.buttons["button.video.playPause"].firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout: 10))
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        let initialPlayback = play.label
        for (row, expected) in [(2, true), (0, false), (1, true), (3, true), (0, false)] {
            grid.tap()
            let menu = app.collectionViews.allElementsBoundByIndex.first { $0.cells.count == 4 }
            let option = try XCTUnwrap(menu).cells.element(boundBy: row)
            // Exercise the lower part of the menu over the video.
            option.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.8)).tap()
            XCTAssertEqual(grid.isSelected, expected)
            XCTAssertEqual(play.label, initialPlayback)
        }
    }

    @MainActor
    func testAddAStickerFromTheEmoticonCanvasAndReturnToSubtitles() throws {
        let app = openSample()
        defer { app.terminate() }
        let row = app.descendants(matching: .any)["panel.emoticon_canvas"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), "Emoticon Canvas row missing")
        // Several hidden 1 pt sentinels share the identifier; the canvas is the tallest.
        let globalCanvas = app.descendants(matching: .any).matching(identifier: "panel.global_canvas")
            .allElementsBoundByIndex.max { $0.frame.height < $1.frame.height }
            ?? app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(globalCanvas.exists, "Global canvas missing")
        // EMOSEG1213: the row sits directly under the subtitle segments, above
        // the global canvas box, and the box carries the emoticon lane.
        let subtitleTrack = app.descendants(matching: .any)["timeline.surface.subtitle_frame_track"].firstMatch
        XCTAssertTrue(subtitleTrack.exists, "Subtitle segment lane missing")
        XCTAssertGreaterThanOrEqual(row.frame.minY, subtitleTrack.frame.maxY - 1, "The row must sit under the subtitle segments")
        XCTAssertLessThanOrEqual(row.frame.maxY, globalCanvas.frame.minY + 1, "The row must sit above the global canvas")
        let lane = app.descendants(matching: .any)["panel.global_canvas.emoticon_lane"].firstMatch
        XCTAssertTrue(lane.exists, "The global canvas box has no emoticon lane")
        // The lane is inside the global canvas (and its white visible-window
        // box), not a separate strip under it.
        XCTAssertGreaterThanOrEqual(lane.frame.minY, globalCanvas.frame.minY, "Lane above the global canvas box")
        XCTAssertLessThanOrEqual(lane.frame.maxY, globalCanvas.frame.maxY + 0.5, "Lane below the global canvas box")
        XCTAssertGreaterThan(lane.frame.minY, globalCanvas.frame.midY, "The lane is the bottom of the box")

        let editor = app.descendants(matching: .any)["panel.emoticon_canvas.editor"].firstMatch
        XCTAssertFalse(editor.exists, "No menu before anything is selected")

        let add = app.descendants(matching: .any)["button.emoticon_canvas.add"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5), "Add button missing")
        add.tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 10), "Add menu did not open")
        let firstSticker = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "button.decor.add.")
        ).firstMatch
        XCTAssertTrue(firstSticker.waitForExistence(timeout: 10), "No sticker to add")
        save(screenshot: "emoticon-canvas-add-menu")
        firstSticker.tap()

        let bar = app.descendants(matching: .any)["bar.emoticon_canvas.0"].firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 10), "The new sticker has no bar on the row")
        let delete = app.descendants(matching: .any)["button.decor.delete"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 10), "The new sticker's menu did not open")
        XCTAssertFalse(firstSticker.exists, "The add menu must give way to the sticker's menu")
        save(screenshot: "emoticon-canvas-edit-menu")

        let back = app.descendants(matching: .any)["button.emoticon_canvas.back"].firstMatch
        XCTAssertTrue(back.exists, "Back button missing")
        back.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5)).tap()
        XCTAssertTrue(firstSticker.waitForExistence(timeout: 5))
        XCTAssertTrue(editor.exists && bar.exists && !delete.exists)
        XCTAssertFalse(app.alerts["panel.emoticon_canvas.editor"].exists)
        back.tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: editor)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 10), .completed, "Back must return to the subtitle list")
        XCTAssertTrue(bar.exists, "The sticker stays on the row after the menu closes")
        save(screenshot: "emoticon-canvas-row")
        // Leave the shared start state as it was found.
        let frames = "bar=\(bar.frame) row=\(row.frame) hittable=\(bar.isHittable)"
        // EMOSEG1213: the row is on the zoomed timeline; the new sticker
        // starts at the playhead, so tap its bar where it is drawn.
        bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(delete.waitForExistence(timeout: 10), "A tap on the bar must open the sticker's menu; \(frames)")
        back.tap()
        XCTAssertTrue(firstSticker.waitForExistence(timeout: 5))
        XCTAssertTrue(bar.exists && !delete.exists)
        bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        // A locked duplicate is in front. Edit and remove the original behind it.
        let lock = app.buttons["button.decor.lock"]
        let unlockedLabel = lock.label
        app.buttons["button.decor.duplicate"].tap()
        let duplicate = app.descendants(matching: .any)["bar.emoticon_canvas.1"].firstMatch
        XCTAssertTrue(duplicate.waitForExistence(timeout: 5))
        lock.tap()
        let lockedLabel = lock.label
        XCTAssertNotEqual(lockedLabel, unlockedLabel)
        back.tap()
        XCTAssertTrue(firstSticker.waitForExistence(timeout: 5))
        let middle = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        middle.tap()
        let editBehind = app.buttons["decor.overlap.edit.1"]
        let deleteFront = app.buttons["decor.overlap.delete.0"]
        let deleteBehind = app.buttons["decor.overlap.delete.1"]
        XCTAssertTrue(editBehind.waitForExistence(timeout: 5))
        XCTAssertFalse(deleteFront.isEnabled)
        XCTAssertTrue(deleteBehind.isEnabled)
        save(screenshot: "emoticon-overlap-actions")
        editBehind.tap()
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        XCTAssertFalse(editBehind.exists)
        XCTAssertEqual(lock.label, unlockedLabel)
        back.tap()
        XCTAssertTrue(firstSticker.waitForExistence(timeout: 5))
        middle.tap()
        XCTAssertTrue(deleteBehind.waitForExistence(timeout: 5))
        XCTAssertFalse(deleteFront.isEnabled)
        deleteBehind.tap()
        XCTAssertTrue(duplicate.waitForNonExistence(timeout: 5))
        XCTAssertTrue(bar.exists)
        XCTAssertFalse(deleteBehind.exists)
        middle.tap()
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        XCTAssertEqual(lock.label, lockedLabel)
        lock.tap()
        delete.tap()
        let barGone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: bar)
        XCTAssertEqual(XCTWaiter.wait(for: [barGone], timeout: 10), .completed, "Delete must remove the bar")
    }

    @MainActor
    private func save(screenshot name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
