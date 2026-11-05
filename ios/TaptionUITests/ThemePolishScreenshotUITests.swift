import XCTest

/// FEAT-001 (`THMPOL1104`) visual evidence: the populated `start-ch2` editor
/// and the newest popups, in the default theme plus one light and one other
/// dark theme, on whichever simulator runs the test. PNGs land in
/// `TEST_RUNNER_THEME_SHOT_OUT_DIR` (forwarded by xcodebuild); without that
/// variable the test only checks that every scene opens.
final class ThemePolishScreenshotUITests: XCTestCase {
    private static let themes: [(id: String, light: Bool)] = [
        ("blue", false),
        ("hanji-warm-light", true),
        ("velvet-signal-dark", false)
    ]

    private var outDirectory: URL? {
        guard let path = ProcessInfo.processInfo.environment["THEME_SHOT_OUT_DIR"], !path.isEmpty else {
            return nil
        }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    func testEditorAndPopupsRenderInTheDefaultTheme() throws {
        try capture(Self.themes[0])
    }

    func testEditorAndPopupsRenderInALightTheme() throws {
        try capture(Self.themes[1])
    }

    func testEditorAndPopupsRenderInAnotherDarkTheme() throws {
        try capture(Self.themes[2])
    }

    private func capture(_ theme: (id: String, light: Bool)) throws {
        continueAfterFailure = false
        let idiom = UIDevice.current.userInterfaceIdiom == .phone ? "iphone" : "ipad"
        do {
            let app = XCUIApplication()
            app.applyTaptionTestDefaults()
            app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
            app.launchEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] = "premium"
            app.launchEnvironment["TAPTION_HELP_SHOT"] = "guide-capture"
            app.launchEnvironment["AISS_HELP_START_STATE"] = "start-ch2"
            app.launchEnvironment["AISS_HELP_START_STATE_BUILD"] = "0"
            app.launchEnvironment["AISS_FORCE_EDITOR_INTERFACE_SETTINGS_JSON"] =
                #"{"accentTheme":"\#(theme.id)","whiteModeEnabled":\#(theme.light)}"#
            app.launch()
            let session = HelpCaptureSession(app: app, test: self)
            XCTAssertTrue(session.waitReady(timeout: 120), "\(theme.id): start-ch2 never became ready")
            session.settle(seconds: 1.5)
            // Opening a project applies the package's own embedded interface
            // settings, so the forced launch JSON cannot pick the theme. Use
            // the Settings popup's theme gallery, the shipped selection seam.
            if theme.id != "blue" {
                selectTheme(app, theme.id, idiom: idiom)
                session.settle(seconds: 1.5)
            }
            save(session, "\(idiom)-\(theme.id)-editor")

            // Project menu (iPad) or More sheet (iPhone).
            let menu = openMenu(app)
            save(session, "\(idiom)-\(theme.id)-menu")

            // Media Manager popup.
            tapRow(menu, idiom == "iphone" ? "button.phone_more_menu.media_manager" : "button.project_menu.media_manager")
            let media = app.descendants(matching: .any)["popup.finalier_media_manager"].firstMatch
            XCTAssertTrue(media.waitForExistence(timeout: 15), "\(theme.id): Media Manager did not open")
            session.settle(seconds: 1.0)
            save(session, "\(idiom)-\(theme.id)-media-manager")
            close(app, "button.finalier_media_manager.close")

            // Review package popup.
            let menu2 = openMenu(app)
            tapRow(menu2, idiom == "iphone" ? "button.phone_more_menu.review_package" : "button.project_menu.review_package")
            let review = app.descendants(matching: .any)["popup.review_package"].firstMatch
            XCTAssertTrue(review.waitForExistence(timeout: 15), "\(theme.id): Review package did not open")
            session.settle(seconds: 1.0)
            save(session, "\(idiom)-\(theme.id)-review-package")
            close(app, "button.review_package.close")

            // Avatar pack manager popup.
            let menu3 = openMenu(app)
            tapRow(menu3, idiom == "iphone" ? "button.phone_more_menu.avatar_packs" : "button.project_menu.avatar_packs")
            let avatar = app.descendants(matching: .any)["popup.avatar_pack_manager"].firstMatch
            XCTAssertTrue(avatar.waitForExistence(timeout: 15), "\(theme.id): Avatar pack manager did not open")
            session.settle(seconds: 1.0)
            save(session, "\(idiom)-\(theme.id)-avatar-packs")
            close(app, "button.avatar_pack_manager.close")

            // The bottom tabs whose popups PHNCHR1105 reshaped.
            if idiom == "iphone" {
                for (name, identifier) in [("auto", "button.phone.tab.stt"), ("style", "button.phone.tab.style")] {
                    let tab = app.descendants(matching: .any)[identifier].firstMatch
                    XCTAssertTrue(tab.waitForExistence(timeout: 10), "Missing \(identifier)")
                    tab.tap()
                    session.settle(seconds: 1.5)
                    save(session, "\(idiom)-\(theme.id)-\(name)")
                    // The tab toggles its own popup.
                    tab.tap()
                    session.settle(seconds: 1.0)
                }
            }

            app.terminate()
        }
    }

    private func selectTheme(_ app: XCUIApplication, _ themeID: String, idiom: String) {
        if idiom == "iphone" {
            let menu = openMenu(app)
            tapRow(menu, "button.phone_more_menu.settings")
        } else {
            let settings = app.descendants(matching: .any)["button.settings"].firstMatch
            XCTAssertTrue(settings.waitForExistence(timeout: 20), "Missing settings button")
            settings.tap()
        }
        let display = app.descendants(matching: .any)["button.settings.category.display"].firstMatch
        XCTAssertTrue(display.waitForExistence(timeout: 10), "Missing Display settings category")
        display.tap()
        let cell = app.descendants(matching: .any)["button.settings.accent_theme.\(themeID)"].firstMatch
        // The gallery is a lazy grid inside the popup's scroll view: a cell
        // below the fold does not exist until it scrolls in.
        let scrolls = app.descendants(matching: .scrollView).allElementsBoundByIndex
        for _ in 0..<12 where !cell.exists {
            scrolls.last?.swipeUp()
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        XCTAssertTrue(cell.waitForExistence(timeout: 5), "Missing theme cell \(themeID)")
        if !cell.isHittable {
            // One nudge brings a partly covered cell into view without
            // scrolling it away (a hidden cell loops above; a covered one
            // only needs a small move).
            scrolls.last?.swipeUp()
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        cell.tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        close(app, "button.settings.close")
        // A changed draft asks "Save changes?" on close; confirm it so the
        // theme is applied and the popup leaves.
        let confirm = app.descendants(matching: .any)["button.settings.save_changes.confirm"].firstMatch
        if confirm.waitForExistence(timeout: 3) {
            confirm.tap()
            RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        }
        let popup = app.descendants(matching: .any)["button.settings.category.display"].firstMatch
        XCTAssertTrue(!popup.exists || popup.waitForNonExistence(timeout: 5), "Settings popup did not close")
    }

    private func openMenu(_ app: XCUIApplication) -> XCUIElement {
        if UIDevice.current.userInterfaceIdiom == .phone {
            let more = app.descendants(matching: .any)["button.phone.tab.more"].firstMatch
            XCTAssertTrue(more.waitForExistence(timeout: 20), "Missing phone More tab")
            more.tap()
            let sheet = app.descendants(matching: .any)["popup.phone_more_menu"].firstMatch
            XCTAssertTrue(sheet.waitForExistence(timeout: 5), "Phone More menu did not open")
            RunLoop.current.run(until: Date().addingTimeInterval(0.8))
            return sheet
        }
        let projectMenu = app.descendants(matching: .any)["button.project_menu"].firstMatch
        XCTAssertTrue(projectMenu.waitForExistence(timeout: 20), "Missing project button")
        projectMenu.tap()
        let popup = app.descendants(matching: .any)["popup.project_menu"].firstMatch
        XCTAssertTrue(popup.waitForExistence(timeout: 5), "Project menu did not open")
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        return popup
    }

    private func tapRow(_ container: XCUIElement, _ identifier: String) {
        let row = container.descendants(matching: .any)[identifier].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Missing \(identifier)")
        let scroll = container.descendants(matching: .scrollView).firstMatch
        for _ in 0..<8 where !row.isHittable && scroll.exists {
            scroll.swipeUp()
        }
        row.tap()
    }

    private func close(_ app: XCUIApplication, _ identifier: String) {
        let button = app.descendants(matching: .any)[identifier].firstMatch
        if button.waitForExistence(timeout: 5) {
            button.tap()
        } else {
            XCTFail("Missing \(identifier)")
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
    }

    private func save(_ session: HelpCaptureSession, _ name: String) {
        guard let outDirectory else { return }
        do {
            try session.save(session.screenshotPNG(), to: outDirectory.appendingPathComponent("\(name).png"))
        } catch {
            XCTFail("Could not save \(name): \(error)")
        }
    }
}
