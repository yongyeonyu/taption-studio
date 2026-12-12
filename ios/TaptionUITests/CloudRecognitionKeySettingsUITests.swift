import XCTest

/// ELB1212A01: Settings > System shows where the user enters their own
/// Cartesia and ElevenLabs keys, without the DEBUG AI-tab preview flag.
final class CloudRecognitionKeySettingsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testSystemSettingsShowCloudRecognitionKeyFields() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .phone, "Settings opens through the iPad toolbar here")
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launch()
        defer { app.terminate() }

        let settings = element("button.settings", in: app)
        XCTAssertTrue(settings.waitForExistence(timeout: 45), "Settings button not found")
        settings.tap()
        let system = element("button.settings.category.system", in: app)
        XCTAssertTrue(system.waitForExistence(timeout: 10), "System category not found")
        system.tap()
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        attach("system-tab", app)

        let scroll = element("panel.settings", in: app).descendants(matching: .scrollView).firstMatch
        for identifier in [
            "field.settings.cloud_recognition.key",
            "field.settings.cloud_recognition.key.elevenlabs"
        ] {
            let field = element(identifier, in: app)
            for _ in 0..<10 where !(field.exists && field.isHittable) {
                if scroll.exists { scroll.swipeUp() } else { element("panel.settings", in: app).swipeUp() }
            }
            XCTAssertTrue(field.waitForExistence(timeout: 5), "\(identifier) not found in Settings > System")
            let save = element(
                identifier.replacingOccurrences(of: "field.", with: "button.")
                    .replacingOccurrences(of: ".key", with: ".save_key"),
                in: app
            )
            XCTAssertTrue(save.exists, "Save button missing beside \(identifier)")
            attach(identifier, app)
        }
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
