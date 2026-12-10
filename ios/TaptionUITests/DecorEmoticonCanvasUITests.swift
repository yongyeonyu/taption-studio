import XCTest

/// `EMOCNV1209`: with a real project open, the Emoticon Canvas row is under
/// the global canvas, its add button opens the add menu where the subtitle
/// list is, a new sticker shows as a bar with its menu open, and the back
/// button returns to the subtitle list.
final class DecorEmoticonCanvasUITests: XCTestCase {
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
        let globalCanvas = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(globalCanvas.exists, "Global canvas missing")
        XCTAssertGreaterThanOrEqual(row.frame.minY, globalCanvas.frame.minY, "The row must sit below the global canvas")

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
        back.tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: editor)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 10), .completed, "Back must return to the subtitle list")
        XCTAssertTrue(bar.exists, "The sticker stays on the row after the menu closes")
        save(screenshot: "emoticon-canvas-row")
        // Leave the shared start state as it was found.
        let frames = "bar=\(bar.frame) row=\(row.frame) hittable=\(bar.isHittable)"
        // The sample is about 71 s long and the sticker lasts 3 s from the
        // start, so its bar covers the first points of the row.
        row.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: 14, dy: row.frame.height / 2))
            .tap()
        XCTAssertTrue(delete.waitForExistence(timeout: 10), "A tap on the bar must open the sticker's menu; \(frames)")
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
