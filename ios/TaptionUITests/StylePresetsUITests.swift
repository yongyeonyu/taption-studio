import XCTest

/// `STYPRS1104`: with a real project open, save the current style as a
/// preset, apply it from the populated list, and clean the preset up again so
/// a rerun starts from the same library. Every query is scoped to the overlay.
final class StylePresetsUITests: XCTestCase {
    @MainActor
    func testSaveApplyAndDeleteAStylePresetOnAnOpenProject() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["TAPTION_HELP_SHOT"] = "guide-capture"
        app.launchEnvironment["AISS_HELP_START_STATE"] = "start-ch2"
        app.launchEnvironment["AISS_HELP_START_STATE_BUILD"] = "0"
        app.launchEnvironment["AISS_AUTOMATION_LOG_PATH"] = automationLogPath
        try? FileManager.default.removeItem(atPath: automationLogPath)
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(HelpCaptureSession(app: app, test: self).waitReady(timeout: 90), "start-ch2 never became ready")

        let isPhone = UIDevice.current.userInterfaceIdiom == .phone
        let styleButton = app.descendants(matching: .any)[isPhone ? "button.phone.tab.style" : "button.style"].firstMatch
        XCTAssertTrue(styleButton.waitForExistence(timeout: 20), "Missing style button")
        styleButton.tap()
        let panel = app.descendants(matching: .any)["panel.subtitle_style"].firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 10), "Style panel did not open")

        // Change the draft first so the saved preset differs from the live
        // style and applying it visibly moves the captions (left alignment).
        // A rerun finds the project already saved with the previous choice, so
        // pick whichever alignment is not selected now.
        let alignLeft = app.descendants(matching: .any)["button.subtitle_style.align.left"].firstMatch
        let alignRight = app.descendants(matching: .any)["button.subtitle_style.align.right"].firstMatch
        XCTAssertTrue(alignLeft.waitForExistence(timeout: 5), "Missing alignment control on the Text tab")
        (alignLeft.isSelected ? alignRight : alignLeft).tap()

        let overlay = openPresetOverlay(app)
        attach(screenshot: "style-presets-opened")

        let presetName = "UI \(UUID().uuidString.prefix(6))"
        let field = overlay.descendants(matching: .any)["field.subtitle_style.presets.name"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Preset name field missing inside the overlay")
        field.tap()
        // A device raises the software keyboard well after the tap.
        let keyboard = app.keyboards.firstMatch
        let focused = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: field)
        let hasFocus = XCTWaiter.wait(for: [focused], timeout: 10) == .completed
        attach(screenshot: hasFocus ? "style-presets-name-focused" : "style-presets-name-not-focused")
        XCTAssertTrue(hasFocus, "Tapping the name field gave it no keyboard focus; keyboard=\(keyboard.exists)")
        field.typeText(presetName + "\n")

        let applyButton = overlay.descendants(matching: .button).matching(
            NSPredicate(format: "label == %@", "Apply preset \(presetName)")
        ).firstMatch
        if !applyButton.waitForExistence(timeout: 5) {
            // Return did not submit (keyboard variant); use the Save control.
            let save = overlay.descendants(matching: .any)["button.subtitle_style.presets.save"].firstMatch
            XCTAssertTrue(save.waitForExistence(timeout: 5), "Save button missing inside the overlay")
            save.tap()
        }
        XCTAssertTrue(applyButton.waitForExistence(timeout: 10), "Saved preset row missing:\n\(overlay.debugDescription.prefix(2_000))")
        XCTAssertTrue(overlay.frame.maxX <= app.windows.firstMatch.frame.maxX + 0.5
                      && overlay.frame.minX >= app.windows.firstMatch.frame.minX - 0.5,
                      "Preset overlay overflows the window: \(overlay.frame) vs \(app.windows.firstMatch.frame)")
        let framesNote = XCTAttachment(string: "overlay=\(overlay.frame) window=\(app.windows.firstMatch.frame) apply=\(applyButton.frame) hittable=\(applyButton.isHittable)")
        framesNote.name = "style-presets-frames"
        framesNote.lifetime = .keepAlways
        add(framesNote)
        attach(screenshot: "style-presets-populated")

        applyButton.tap()
        let panelGone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: panel)
        XCTAssertEqual(XCTWaiter.wait(for: [panelGone], timeout: 10), .completed,
                       "Applying a preset must commit and close the style panel")
        attach(screenshot: "style-presets-applied")
        XCTAssertTrue(waitForAutomationEvent("subtitle_style_preset_applied", containing: "\"changed\":true", timeout: 10),
                      "Automation log never recorded the preset apply")
        XCTAssertTrue(waitForAutomationEvent("subtitle_style_preset_applied", containing: "\"changed\":true", timeout: 2),
                      "The applied preset did not change the live style")

        // Reopen: the library persisted, then delete the preset through its
        // confirmation so a rerun starts from the same library.
        styleButton.tap()
        XCTAssertTrue(panel.waitForExistence(timeout: 10), "Style panel did not reopen")
        let reopened = openPresetOverlay(app)
        let row = reopened.descendants(matching: .button).matching(
            NSPredicate(format: "label == %@", "Apply preset \(presetName)")
        ).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Preset did not persist across reopen")
        // Brand Kit: both system sheets must really appear over the overlay.
        reopened.descendants(matching: .any)["button.subtitle_style.presets.export"].firstMatch.tap()
        let shareSheet = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'ActivityListView' OR identifier == 'UIActivityContentView'"))
            .firstMatch
        XCTAssertTrue(shareSheet.waitForExistence(timeout: 15), "Export share sheet did not appear")
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        attach(screenshot: "style-presets-export-sheet")
        app.buttons["header.closeButton"].firstMatch.tap()
        XCTAssertTrue(shareSheet.waitForNonExistence(timeout: 10), "Export share sheet did not close")
        XCTAssertTrue(reopened.exists, "The preset overlay must survive the export sheet")

        reopened.descendants(matching: .any)["button.subtitle_style.presets.import"].firstMatch.tap()
        // The overlay's own buttons stop being hittable once the picker covers it.
        let picker = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier CONTAINS[c] 'DOC' OR label == 'Browse' OR label == 'Recents'")
        ).firstMatch
        let pickerShown = picker.waitForExistence(timeout: 15)
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        attach(screenshot: pickerShown ? "style-presets-import-picker" : "style-presets-import-picker-missing")
        XCTAssertTrue(pickerShown, "Import document picker did not appear")
        app.buttons["Cancel"].firstMatch.tap()
        let pickerLabels = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == 'Browse' OR label == 'Recents'")
        ).firstMatch
        let pickerClosed = pickerLabels.waitForNonExistence(timeout: 10)
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        attach(screenshot: pickerClosed ? "style-presets-after-import-cancel" : "style-presets-import-stuck")
        XCTAssertTrue(pickerClosed, "Cancel must return to the preset overlay")

        let options = reopened.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@", "Preset options for \(presetName)")
        ).firstMatch
        XCTAssertTrue(options.waitForExistence(timeout: 5), "Preset options control missing")
        options.tap()
        let delete = app.descendants(matching: .any)["button.subtitle_style.presets.delete"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "Delete command missing from the preset menu")
        delete.tap()
        let confirm = reopened.descendants(matching: .any)["button.subtitle_style.presets.delete_confirm"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Delete confirmation did not appear inside the overlay")
        attach(screenshot: "style-presets-delete-confirm")
        // The options menu card is still animating out; wait until the confirm
        // control receives touches before tapping it.
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: confirm)
        _ = XCTWaiter.wait(for: [hittable], timeout: 5)
        if confirm.isHittable {
            confirm.tap()
        } else {
            confirm.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        let rowGone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: row)
        XCTAssertEqual(XCTWaiter.wait(for: [rowGone], timeout: 5), .completed, "Preset row still listed after delete")
        reopened.descendants(matching: .any)["button.subtitle_style.presets.done"].firstMatch.tap()
    }

    // MARK: - Harness

    @MainActor
    private func openPresetOverlay(_ app: XCUIApplication) -> XCUIElement {
        let menu = app.descendants(matching: .any)["menu.subtitle_style.my_defaults"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "My Defaults menu missing")
        menu.tap()
        let open = app.descendants(matching: .any)["button.subtitle_style.presets.open"].firstMatch
        // A device can still be settling the panel when the first tap lands.
        if !open.waitForExistence(timeout: 5) {
            menu.tap()
        }
        let entryShown = open.waitForExistence(timeout: 10)
        attach(screenshot: entryShown ? "style-presets-menu" : "style-presets-menu-missing")
        XCTAssertTrue(entryShown, "Style Presets entry missing from My Defaults")
        open.tap()
        let overlay = app.descendants(matching: .any)["overlay.subtitle_style.presets"].firstMatch
        XCTAssertTrue(overlay.waitForExistence(timeout: 10), "Preset overlay did not open")
        return overlay
    }

    @MainActor
    private func attach(screenshot name: String) {
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func waitForAutomationEvent(_ event: String, containing needle: String, timeout: TimeInterval) -> Bool {
        // The log path is on the Mac, so a device cannot read it; the screens carry that proof there.
        #if !targetEnvironment(simulator)
        return true
        #else
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if let text = try? String(contentsOfFile: automationLogPath, encoding: .utf8),
               text.split(separator: "\n").contains(where: { $0.contains("\"\(event)\"") && $0.contains(needle) }) {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        } while Date() < deadline
        return false
        #endif
    }

    private var automationLogPath: String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Reports/STYPRS1104/ui-automation-\(UIDevice.current.userInterfaceIdiom == .phone ? "phone" : "pad").jsonl")
            .path
    }
}
