import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest

/// `AVTPCK1104`: with a real project open, the Avatar Packs popup opens from the
/// Project menu (iPad) or the phone More menu, imports an arbitrary-square sheet
/// through the automation seam, shows its 5-by-5 preview and diagnostics,
/// takes an adjustment and a reset, saves to the library and lists the new pack.
/// Every query is scoped to the popup container.
final class AvatarPackManagerUITests: XCTestCase {
    /// Device-only proof, run by selector after copying a pack named `Legacy Fixture` to
    /// `Application Support/FINALiER/AvatarPacks`, where earlier builds kept packs. Removes it through the UI.
    @MainActor
    func testAPackInTheLegacyFolderIsListedAndDeletes() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("Physical device only: a simulator volume cannot hold the second folder spelling")
        #else
        continueAfterFailure = false
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["TAPTION_HELP_SHOT"] = "guide-capture"
        app.launchEnvironment["AISS_HELP_START_STATE"] = "start-ch2"
        app.launchEnvironment["AISS_HELP_START_STATE_BUILD"] = "0"
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(HelpCaptureSession(app: app, test: self).waitReady(timeout: 120), "start-ch2 never became ready")
        let more = app.descendants(matching: .any)["button.phone.tab.more"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 20), "Missing phone More tab")
        more.tap()
        let sheet = app.descendants(matching: .any)["popup.phone_more_menu"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5), "Phone More menu did not open")
        let row = sheet.descendants(matching: .any)["button.phone_more_menu.avatar_packs"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Avatar Packs row missing")
        let scroll = sheet.descendants(matching: .scrollView).firstMatch
        for _ in 0..<8 where !row.isHittable && scroll.exists {
            scroll.swipeUp()
        }
        row.tap()
        let popup = app.descendants(matching: .any)["popup.avatar_pack_manager"].firstMatch
        XCTAssertTrue(popup.waitForExistence(timeout: 10), "Avatar Packs popup did not open")
        let legacy = popup.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@", "Legacy Fixture")
        ).firstMatch
        let listed = legacy.waitForExistence(timeout: 15)
        let listShot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        listShot.name = listed ? "legacy-pack-listed" : "legacy-pack-missing"
        listShot.lifetime = .keepAlways
        add(listShot)
        XCTAssertTrue(listed, "The pack in the legacy folder is not listed:\n\(popup.debugDescription.prefix(2_000))")

        let fixtureRow = popup.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "row.avatar_pack_manager.image-sheet-ec7d684010b155cf")
        ).firstMatch
        XCTAssertTrue(fixtureRow.exists, "Fixture row missing")
        fixtureRow.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "button.avatar_pack_manager.delete.")
        ).firstMatch.tap()
        let confirm = popup.descendants(matching: .any)["button.avatar_pack_manager.confirm_delete"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Delete confirmation missing")
        confirm.tap()
        XCTAssertTrue(legacy.waitForNonExistence(timeout: 10), "The fixture is still listed after delete")
        #endif
    }

    @MainActor
    func testImportsAnArbitrarySquareSheetAdjustsAndSavesItToTheLibrary() throws {
        continueAfterFailure = false
        let sheetURL = try makeSquareSheet(side: 1_000)
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["TAPTION_HELP_SHOT"] = "guide-capture"
        app.launchEnvironment["AISS_HELP_START_STATE"] = "start-ch2"
        app.launchEnvironment["AISS_HELP_START_STATE_BUILD"] = "0"
        app.launchEnvironment["TAPTION_AVATAR_IMPORT_SHEET_PATH"] = sheetURL.path
        app.launchEnvironment["AISS_AUTOMATION_LOG_PATH"] = automationLogPath
        try? FileManager.default.removeItem(atPath: automationLogPath)
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(HelpCaptureSession(app: app, test: self).waitReady(timeout: 90), "start-ch2 never became ready")

        if UIDevice.current.userInterfaceIdiom == .phone {
            let more = app.descendants(matching: .any)["button.phone.tab.more"].firstMatch
            XCTAssertTrue(more.waitForExistence(timeout: 20), "Missing phone More tab")
            more.tap()
            let sheet = app.descendants(matching: .any)["popup.phone_more_menu"].firstMatch
            XCTAssertTrue(sheet.waitForExistence(timeout: 5), "Phone More menu did not open")
            let row = sheet.descendants(matching: .any)["button.phone_more_menu.avatar_packs"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5), "Avatar Packs row missing from the phone More menu")
            let scroll = sheet.descendants(matching: .scrollView).firstMatch
            for _ in 0..<8 where !row.isHittable && scroll.exists {
                scroll.swipeUp()
            }
            row.tap()
        } else {
            let projectMenu = app.descendants(matching: .any)["button.project_menu"].firstMatch
            XCTAssertTrue(projectMenu.waitForExistence(timeout: 20), "Missing project button")
            projectMenu.tap()
            let projectPopup = app.descendants(matching: .any)["popup.project_menu"].firstMatch
            XCTAssertTrue(projectPopup.waitForExistence(timeout: 10), "Project menu popup did not open")
            let row = projectPopup.descendants(matching: .any)["button.project_menu.avatar_packs"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10), "Avatar Packs row missing from the Project menu")
            row.tap()
            let projectMenuGone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: projectPopup)
            XCTAssertEqual(XCTWaiter.wait(for: [projectMenuGone], timeout: 5), .completed,
                           "Project menu must close when Avatar Packs opens")
        }

        let popup = app.descendants(matching: .any)["popup.avatar_pack_manager"].firstMatch
        XCTAssertTrue(popup.waitForExistence(timeout: 10), "Avatar Packs popup did not open")
        let title = popup.descendants(matching: .any)["label.avatar_pack_manager.title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "Title missing inside the popup")
        XCTAssertEqual(title.label, "Avatar Packs")
        let window = app.windows.firstMatch.frame
        XCTAssertTrue(popup.frame.width <= window.width, "Popup wider than the window: \(popup.frame) in \(window)")
        XCTAssertTrue(popup.frame.height <= window.height, "Popup taller than the window: \(popup.frame) in \(window)")
        let rowsBefore = popup.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "row.avatar_pack_manager.")
        ).count
        attach(screenshot: "avatar-packs-open")

        // Import: the seam loads the square sheet in place of the file picker.
        let importSheet = popup.descendants(matching: .any)["button.avatar_pack_manager.import_sheet"].firstMatch
        XCTAssertTrue(importSheet.exists, "Import Sheet button missing")
        importSheet.tap()
        let preview = popup.descendants(matching: .any)["preview.avatar_pack.draft"].firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 20), "Draft preview did not appear:\n\(popup.debugDescription.prefix(2_000))")
        let summary = popup.descendants(matching: .any)["label.avatar_pack.draft.summary"].firstMatch
        let rendered = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", "25 tiles filled"), object: summary)
        XCTAssertEqual(XCTWaiter.wait(for: [rendered], timeout: 30), .completed,
                       "Diagnostics did not report 25 filled tiles: \(summary.label)")
        let source = popup.descendants(matching: .any)["label.avatar_pack.draft.source"].firstMatch
        XCTAssertTrue(source.label.contains("1000"), "Source line must name the 1,000 pixel source: \(source.label)")
        XCTAssertTrue(popup.frame.width <= window.width, "Draft wider than the window: \(popup.frame) in \(window)")
        XCTAssertTrue(popup.frame.height <= window.height, "Draft taller than the window: \(popup.frame) in \(window)")
        attach(screenshot: "avatar-packs-draft")

        // Adjust: the full left-and-right offset pushes every circle onto the
        // tile edge, the summary follows, Reset brings the clean state back.
        let offsetX = popup.descendants(matching: .any)["slider.avatar_pack.draft.offset_x"].firstMatch
        XCTAssertTrue(offsetX.exists, "Left and right slider missing")
        reveal(offsetX, in: popup)
        offsetX.adjust(toNormalizedSliderPosition: 1.0)
        let flagged = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", "need attention"), object: summary)
        XCTAssertEqual(XCTWaiter.wait(for: [flagged], timeout: 30), .completed,
                       "The full offset must flag tiles: \(summary.label)")
        let save = popup.descendants(matching: .any)["button.avatar_pack.draft.save"].firstMatch
        XCTAssertFalse(save.isEnabled, "Save must be refused while tiles need attention")
        attach(screenshot: "avatar-packs-draft-flagged")

        let tile1 = popup.descendants(matching: .any)["button.avatar_pack.draft.tile.1"].firstMatch
        XCTAssertTrue(tile1.exists, "Tile 1 control missing")
        reveal(tile1, in: popup)
        tile1.tap()
        let tileStatus = popup.descendants(matching: .any)["label.avatar_pack.draft.tile_status"].firstMatch
        XCTAssertTrue(tileStatus.waitForExistence(timeout: 5), "Tile status missing after focusing tile 1")
        XCTAssertTrue(tileStatus.label.hasPrefix("Tile 1"), "Tile status names the tile: \(tileStatus.label)")

        let reset = popup.descendants(matching: .any)["button.avatar_pack.draft.reset"].firstMatch
        XCTAssertTrue(reset.isEnabled, "Reset must be enabled after an adjustment")
        reveal(reset, in: popup)
        reset.tap()
        let clean = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", "all inside the safe circle"), object: summary)
        XCTAssertEqual(XCTWaiter.wait(for: [clean], timeout: 30), .completed,
                       "Reset must restore the clean diagnostics: \(summary.label)")
        XCTAssertFalse(reset.isEnabled, "Reset is idle at identity")

        // Name and save; the list then shows the new pack row with its name.
        let name = popup.descendants(matching: .any)["field.avatar_pack.draft.name"].firstMatch
        XCTAssertTrue(name.exists, "Name field missing")
        reveal(name, in: popup)
        let packName = "Square \(Int(Date().timeIntervalSince1970) % 100_000)"
        name.tap()
        if let current = name.value as? String, !current.isEmpty {
            name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 4))
        }
        name.typeText(packName)
        app.descendants(matching: .any)["label.avatar_pack_manager.title"].firstMatch.tap()
        let saveEnabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: save)
        XCTAssertEqual(XCTWaiter.wait(for: [saveEnabled], timeout: 10), .completed, "Save stayed disabled for a clean sheet")
        save.tap()

        let saved = popup.descendants(matching: .any)["label.avatar_pack_manager.message"].firstMatch
        let savedShown = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", "saved to the library"), object: saved)
        XCTAssertEqual(XCTWaiter.wait(for: [savedShown], timeout: 60), .completed,
                       "Save did not report success: \(saved.exists ? saved.label : "no message")")
        let newRow = popup.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "label.avatar_pack_manager.name.", packName)
        ).firstMatch
        XCTAssertTrue(newRow.waitForExistence(timeout: 15), "The saved pack is not listed:\n\(popup.debugDescription.prefix(3_000))")
        let rowsAfter = popup.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "row.avatar_pack_manager.")
        ).count
        XCTAssertEqual(rowsAfter, rowsBefore + 1, "Exactly one pack row was added")
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        attach(screenshot: "avatar-packs-populated")

        let close = popup.descendants(matching: .any)["button.avatar_pack_manager.close"].firstMatch
        XCTAssertTrue(close.exists, "Close control missing inside the popup")
        close.tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: popup)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 10), .completed, "Popup must close from its own close control")
    }

    // MARK: - Harness

    /// A transparent 1,000-pixel square with one circle per logical cell.
    private func makeSquareSheet(side: Int) throws -> URL {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ))
        context.clear(CGRect(x: 0, y: 0, width: side, height: side))
        let cell = Double(side) / 5
        for tile in 0..<25 {
            let column = tile % 5
            let row = 4 - tile / 5
            context.setFillColor(CGColor(red: 0.95, green: 0.55 + Double(column) * 0.08, blue: 0.3 + Double(row) * 0.1, alpha: 1))
            let radius = cell * 0.22
            context.fillEllipse(in: CGRect(
                x: (Double(column) + 0.5) * cell - radius, y: (Double(row) + 0.5) * cell - radius,
                width: radius * 2, height: radius * 2
            ))
        }
        let image = try XCTUnwrap(context.makeImage())
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let directory = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Reports/AVTPCK1104/fixtures", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("square-\(side).png")
        try (data as Data).write(to: url, options: .atomic)
        return url
    }

    /// Scrolls the popup's content until `element` sits inside the scrollable
    /// region (above the footer). `isHittable` is unreliable for overlay
    /// controls here, so the frames decide.
    private func reveal(_ element: XCUIElement, in popup: XCUIElement) {
        let scroll = popup.descendants(matching: .scrollView).firstMatch
        guard scroll.exists else { return }
        for _ in 0..<8 {
            let visible = scroll.frame.insetBy(dx: 0, dy: 8)
            let frame = element.frame
            if frame.minY >= visible.minY, frame.maxY <= visible.maxY { return }
            if frame.minY < visible.minY {
                scroll.swipeDown()
            } else {
                scroll.swipeUp()
            }
        }
    }

    private func attach(screenshot name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private var automationLogPath: String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Reports/AVTPCK1104/ui-automation.jsonl")
            .path
    }
}
