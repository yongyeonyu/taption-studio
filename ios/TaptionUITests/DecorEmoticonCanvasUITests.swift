import XCTest

/// `EMOCNV1209`: with a real project open, the Emoticon Canvas row is under
/// the global canvas, its add button opens the add menu where the subtitle
/// list is, a new sticker shows as a bar with its menu open, and the back
/// button returns through the add menu to the subtitle list.
final class DecorEmoticonCanvasUITests: XCTestCase {
    @MainActor
    func testGridMenuTogglesWithoutStartingPlayback() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["TAPTION_HELP_SHOT"] = "guide-capture"
        app.launchEnvironment["AISS_HELP_START_STATE"] = "start-ch2"
        app.launchEnvironment["AISS_HELP_START_STATE_BUILD"] = "0"
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(HelpCaptureSession(app: app, test: self).waitReady(timeout: 90), "start-ch2 never became ready")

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
        continueAfterFailure = false
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["TAPTION_HELP_SHOT"] = "guide-capture"
        app.launchEnvironment["AISS_HELP_START_STATE"] = "start-ch2"
        app.launchEnvironment["AISS_HELP_START_STATE_BUILD"] = "0"
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(HelpCaptureSession(app: app, test: self).waitReady(timeout: 90), "start-ch2 never became ready")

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
        // Simulator evidence only; it does not replace the iPad check.
        let directory = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Reports/EMOCNV1209")
        try? screenshot.pngRepresentation.write(to: directory.appendingPathComponent("\(name).png"))
    }
}
