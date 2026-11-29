import XCTest

/// `KAO1125A01` / `ART1125A01`: on the example project (start-ch2), the smiley
/// on the software-keyboard toolbar opens the picker; a text art goes into the
/// subtitle being typed with its indentation kept, a kaomoji goes in at the
/// caret, and the keyboard stays up. Runs against `Taption Tests` on a device.
final class KaomojiArtPickerUITests: XCTestCase {
    /// `FeaturePhoneArt.json` "모나": two lines start with spaces or brackets
    /// that must survive insertion.
    private static let artName = "모나"
    private static let artText = "  ∧_∧\n( ´∀`)\n( つ⊂)"

    @MainActor
    func testTextArtAndKaomojiGoIntoTheSubtitleBeingTyped() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = try hostApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] = "premium"
        // `Taption Tests` shows its test console unless asked for the editor root.
        app.launchEnvironment["TAPTION_XCUI_EDITOR_HOST"] = "1"
        app.launchEnvironment["TAPTION_HELP_SHOT"] = "guide-capture"
        app.launchEnvironment["AISS_HELP_START_STATE"] = "start-ch2"
        app.launchEnvironment["AISS_HELP_START_STATE_BUILD"] = "0"
        // A stored toolbar position (KBF1127A01) must not decide this test: a
        // non-data value in the argument domain reads as "docked at home".
        app.launchArguments.append(contentsOf: ["-editor.subtitleKeyboardToolbar.placement.v1", "home"])
        app.launch()
        defer { app.terminate() }
        // The playing preview never reports idle; each step would wait 60 s.
        app.setValue(false, forKey: "idleAnimationWaitEnabled")

        // The example project's first caption; its text button starts typing.
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Subtitle 2,")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 120), "No subtitle row appeared")
        let smiley = app.buttons["button.subtitle_keyboard.kaomoji"].firstMatch
        row.tap()
        if !smiley.waitForExistence(timeout: 8) {
            app.buttons["button.video.editSubtitle"].firstMatch.tap()
            _ = smiley.waitForExistence(timeout: 8)
        }
        attach("kaomoji-01-editing")
        XCTAssertTrue(smiley.exists,
                      "Precondition: no keyboard toolbar (software keyboard shown? \(app.keyboards.count > 0))")
        let field = app.textViews.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "field.")).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "No text field in the edit session")

        // Text art.
        smiley.tap()
        let popup = app.descendants(matching: .any)["popup.kaomoji_picker"].firstMatch
        XCTAssertTrue(popup.waitForExistence(timeout: 10), "Picker did not open")
        app.buttons["button.kaomoji_picker.mode.art"].firstMatch.tap()
        attach("kaomoji-02-art-tab")
        // "Text art: name, tags": a bare name would also match the tag chip.
        let art = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Text art: \(Self.artName),")).firstMatch
        // Over the keyboard the grid shows about one row: the tag brings the
        // art into it.
        let tag = app.buttons["button.kaomoji_picker.tag.2ch"].firstMatch
        XCTAssertTrue(tag.waitForExistence(timeout: 10), "Tag chip missing")
        tag.tap()
        XCTAssertTrue(art.waitForExistence(timeout: 10), "Art \(Self.artName) not listed")
        attach("kaomoji-02b-art-found")
        art.tap()
        XCTAssertTrue(waitUntilGone(popup), "Picker must close after a pick")
        XCTAssertTrue(waitForValue(of: field, containing: Self.artText),
                      "Art or its indentation missing: \(String(describing: field.value))")
        XCTAssertGreaterThan(app.keyboards.count, 0, "The keyboard must stay up")
        attach("kaomoji-03-art-inserted")

        // Kaomoji, in the same edit session.
        let before = field.value as? String ?? ""
        XCTAssertTrue(smiley.waitForExistence(timeout: 5), "Toolbar gone after the art")
        smiley.tap()
        XCTAssertTrue(popup.waitForExistence(timeout: 10), "Picker did not reopen")
        let kaomojiTab = app.buttons["button.kaomoji_picker.mode.kaomoji"].firstMatch
        kaomojiTab.tap()
        let item = app.descendants(matching: .any)["grid.kaomoji_picker.items"].buttons.firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10), "No kaomoji listed")
        attach("kaomoji-04-kaomoji-tab")
        item.tap()
        XCTAssertTrue(waitUntilGone(popup), "Picker must close after a pick")
        let changed = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in (field.value as? String ?? "").count > before.count }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 5), .completed, "Kaomoji was not inserted")
        XCTAssertTrue((field.value as? String ?? "").contains(Self.artText), "The art changed")
        XCTAssertGreaterThan(app.keyboards.count, 0, "The keyboard must stay up")
        attach("kaomoji-05-kaomoji-inserted")
    }

    // MARK: - Harness

    /// On a device this must drive `Taption Tests`, never the owner's app.
    private func hostApplication() throws -> XCUIApplication {
        let raw = ProcessInfo.processInfo.environment["UI_TEST_HOST_BUNDLE_ID"]?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        #if targetEnvironment(simulator)
        return raw.isEmpty ? XCUIApplication() : XCUIApplication(bundleIdentifier: raw)
        #else
        guard !raw.isEmpty else {
            throw XCTSkip("Device run without TEST_RUNNER_UI_TEST_HOST_BUNDLE_ID: refusing to launch the owner's app")
        }
        return XCUIApplication(bundleIdentifier: raw)
        #endif
    }

    private func waitUntilGone(_ element: XCUIElement) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter.wait(for: [gone], timeout: 10) == .completed
    }

    private func waitForValue(of element: XCUIElement, containing text: String) -> Bool {
        let found = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in (element.value as? String ?? "").contains(text) }, object: nil)
        return XCTWaiter.wait(for: [found], timeout: 10) == .completed
    }

    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
