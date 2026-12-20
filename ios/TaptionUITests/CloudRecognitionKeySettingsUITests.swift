import XCTest

/// ELB1212A01: Settings > AI shows where the user enters their own
/// Cartesia and ElevenLabs keys, without the DEBUG AI-tab preview flag.
final class CloudRecognitionKeySettingsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testAISettingsShowCloudRecognitionKeyFields() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .phone, "Settings opens through the iPad toolbar here")
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launch()
        defer { app.terminate() }

        let settings = element("button.settings", in: app)
        XCTAssertTrue(settings.waitForExistence(timeout: 45), "Settings button not found")
        settings.tap()
        let ai = element("button.settings.category.ai", in: app)
        XCTAssertTrue(ai.waitForExistence(timeout: 10), "AI category not found")
        ai.tap()
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        attach("ai-tab", app)

        let scroll = element("panel.settings", in: app).descendants(matching: .scrollView).firstMatch
        var heights: [CGFloat] = []
        for identifier in [
            "field.settings.cloud_recognition.key",
            "field.settings.cloud_recognition.key.elevenlabs"
        ] {
            let field = element(identifier, in: app)
            for _ in 0..<10 where !(field.exists && field.isHittable) {
                if scroll.exists { scroll.swipeUp() } else { element("panel.settings", in: app).swipeUp() }
            }
            XCTAssertTrue(field.waitForExistence(timeout: 5), "\(identifier) not found in Settings > AI")
            heights.append(field.frame.height)
            let suffix = identifier.hasSuffix(".elevenlabs") ? ".elevenlabs" : ""
            XCTAssertTrue(element("button.settings.cloud_recognition.open_keys"+suffix, in: app).exists)
            XCTAssertTrue(app.staticTexts[suffix.isEmpty ? "Cartesia Ink API" : "Eleven Labs Scribe API"].exists)
            let save = element(
                identifier.replacingOccurrences(of: "field.", with: "button.")
                    .replacingOccurrences(of: ".key", with: ".save_key"),
                in: app
            )
            XCTAssertTrue(save.exists, "Save button missing beside \(identifier)")
            attach(identifier, app)
        }
        XCTAssertEqual(heights.first, heights.last)
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func attach(_ name: String, _ app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
