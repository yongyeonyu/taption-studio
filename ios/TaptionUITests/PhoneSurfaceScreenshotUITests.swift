import XCTest

/// iPhone chrome evidence (`PHNCHR1105`): the populated `start-ch2` editor,
/// each bottom tab's surface and the More sheet. PNGs land in
/// `TEST_RUNNER_PHONE_SHOT_OUT_DIR`. Each scene relaunches so one popup cannot
/// leak into the next.
final class PhoneSurfaceScreenshotUITests: XCTestCase {
    /// IPHNUX1107: the top bar and the category dock. Every category opens its
    /// tool row, and the main popups open from their tools and the top bar.
    func testEveryBottomTabSurfaceOpens() throws {
        continueAfterFailure = true
        guard UIDevice.current.userInterfaceIdiom == .phone else {
            throw XCTSkip("iPhone chrome only")
        }
        var (app, session) = launchEditor()
        for id in ["button.phone.top.home", "button.phone.top.undo", "button.phone.top.redo",
                   "button.phone.top.save", "button.phone.top.export"] {
            XCTAssertTrue(element(id, in: app).waitForExistence(timeout: 10), "Missing \(id)")
        }
        save(session, "editor")
        let tools = element("button.video.phoneTools", in: app)
        if tools.waitForExistence(timeout: 5) {
            tools.tap()
            session.settle(seconds: 0.8)
            save(session, "editor-expanded")
            tools.tap()
        }
        for category in ["edit", "subtitle", "auto", "style", "project"] {
            let button = element("button.phone.dock.\(category)", in: app)
            guard button.waitForExistence(timeout: 10) else {
                XCTFail("Missing dock category \(category)")
                continue
            }
            button.tap()
            let back = element("button.phone.dock.back", in: app)
            XCTAssertTrue(back.waitForExistence(timeout: 5), "\(category) did not open its tools")
            session.settle(seconds: 0.8)
            save(session, "dock-\(category)")
            back.tap()
            session.settle(seconds: 0.5)
        }
        app.terminate()

        let surfaces: [(name: String, category: String?, identifier: String)] = [
            ("auto-caption", "auto", "button.phone.tool.auto_caption"),
            ("style", "style", "button.phone.tool.subtitle_style"),
            ("chapters", "subtitle", "button.phone.tool.chapters"),
            ("search", "subtitle", "button.phone.tool.search"),
            ("files", "project", "button.phone.tool.open_files"),
            ("settings", "project", "button.phone.tool.settings"),
            ("export", nil, "button.phone.top.export"),
            ("video-info", nil, "label.phone.top.title"),
            ("project-export", "project", "button.phone.tool.project_export"),
            ("media-manager", "project", "button.phone.tool.media_manager"),
            ("review-package", "project", "button.phone.tool.review_package"),
            ("avatar-packs", "style", "button.phone.tool.avatar_packs")
        ]
        for surface in surfaces {
            (app, session) = launchEditor()
            if let category = surface.category {
                element("button.phone.dock.\(category)", in: app).tap()
                session.settle(seconds: 0.5)
            }
            let button = element(surface.identifier, in: app)
            if button.waitForExistence(timeout: 10) {
                button.tap()
                session.settle(seconds: 1.5)
                save(session, "tool-\(surface.name)")
                if surface.name == "video-info" {
                    XCTAssertTrue(element("popup.video.info", in: app).waitForExistence(timeout: 5),
                                  "The title did not open the video details")
                }
            } else {
                XCTFail("Missing \(surface.identifier)")
            }
            app.terminate()
        }
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    /// IPHNUX1107 phase 4: landscape uses the same top bar and dock as
    /// portrait; the old tab row (and its history icons) is gone in both.
    func testTabRowCarriesHistoryOnlyInLandscape() throws {
        guard UIDevice.current.userInterfaceIdiom == .phone else {
            throw XCTSkip("iPhone chrome only")
        }
        XCUIDevice.shared.orientation = .portrait
        let (app, session) = launchEditor()
        defer { XCUIDevice.shared.orientation = .portrait }
        XCTAssertFalse(element("button.phone.tab.undo", in: app).exists, "The old tab row came back")

        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(element("button.phone.top.undo", in: app).waitForExistence(timeout: 10), "Landscape lost undo")
        XCTAssertTrue(element("button.phone.top.redo", in: app).waitForExistence(timeout: 2), "Landscape lost redo")
        XCTAssertTrue(element("button.phone.dock.edit", in: app).waitForExistence(timeout: 2), "Landscape lost the dock")
        XCTAssertFalse(element("button.phone.tab.undo", in: app).exists, "Landscape kept the old tab row")
        session.settle(seconds: 1.0)
        save(session, "landscape-editor")
        element("button.phone.dock.edit", in: app).tap()
        session.settle(seconds: 0.8)
        save(session, "landscape-dock-edit")
        element("button.phone.dock.back", in: app).tap()
        element("button.phone.dock.style", in: app).tap()
        element("button.phone.tool.subtitle_style", in: app).tap()
        session.settle(seconds: 1.5)
        save(session, "landscape-style")
        XCUIDevice.shared.orientation = .portrait
        app.terminate()
    }

    func testPadMenusKeepTheirLayout() throws {
        continueAfterFailure = true
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            throw XCTSkip("iPad only")
        }
        var (app, session) = launchEditor()
        save(session, "ipad-editor")
        XCTAssertFalse(app.descendants(matching: .any)["button.phone.tab.undo"].firstMatch.exists)
        // IPHNUX1107 (owner 2026-11-08): only iPhone drops the key-column
        // history row; iPad keeps undo/redo there and has no phone top bar.
        XCTAssertTrue(
            app.descendants(matching: .any)["button.trackpad.history.undo"].firstMatch.waitForExistence(timeout: 10),
            "iPad key column lost undo"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["button.trackpad.history.redo"].firstMatch.exists,
            "iPad key column lost redo"
        )
        XCTAssertFalse(app.descendants(matching: .any)["bar.phone.top"].firstMatch.exists)

        let file = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier IN %@", ["button.openFiles", "File"]
        )).firstMatch
        XCTAssertTrue(file.waitForExistence(timeout: 20), "Missing Open Files")
        file.tap()
        session.settle(seconds: 1.5)
        save(session, "ipad-open-files")
        app.terminate()

        (app, session) = launchEditor()
        let projectMenu = app.descendants(matching: .any)["button.project_menu"].firstMatch
        XCTAssertTrue(projectMenu.waitForExistence(timeout: 20), "Missing project button")
        projectMenu.tap()
        session.settle(seconds: 1.5)
        save(session, "ipad-project-menu")
        app.terminate()

        (app, session) = launchEditor()
        let export = app.descendants(matching: .any)["button.subtitleExport"].firstMatch
        XCTAssertTrue(export.waitForExistence(timeout: 30), "Missing export action")
        export.tap()
        session.settle(seconds: 1.5)
        save(session, "ipad-video-export")
        app.terminate()
    }

    /// Korean copy on the tabs that can scroll, on the surfaces this work
    /// reshaped. The light theme is captured by `ThemePolishScreenshotUITests`.
    func testKoreanSurfaces() throws {
        continueAfterFailure = true
        guard UIDevice.current.userInterfaceIdiom == .phone else {
            throw XCTSkip("iPhone chrome only")
        }
        var (app, session) = launchEditor(korean: true)
        save(session, "ko-editor")
        for category in ["edit", "project"] {
            let button = element("button.phone.dock.\(category)", in: app)
            XCTAssertTrue(button.waitForExistence(timeout: 10), "Missing dock \(category)")
            button.tap()
            session.settle(seconds: 0.8)
            save(session, "ko-dock-\(category)")
            element("button.phone.dock.back", in: app).tap()
        }
        app.terminate()
        for tool in [("auto", "auto_caption"), ("style", "subtitle_style")] {
            (app, session) = launchEditor(korean: true)
            element("button.phone.dock.\(tool.0)", in: app).tap()
            let button = element("button.phone.tool.\(tool.1)", in: app)
            XCTAssertTrue(button.waitForExistence(timeout: 10), "Missing \(tool.1)")
            button.tap()
            session.settle(seconds: 1.5)
            save(session, "ko-\(tool.1)")
            app.terminate()
        }
    }

    /// The first pencil tap after a fresh launch must keep the keyboard up.
    func testFirstPencilTapKeepsTheKeyboard() throws {
        guard UIDevice.current.userInterfaceIdiom == .phone else {
            throw XCTSkip("iPhone only")
        }
        let (app, session) = launchEditor()
        let pencil = app.buttons["button.video.editSubtitle"].firstMatch
        XCTAssertTrue(pencil.waitForExistence(timeout: 10), "Missing subtitle edit pencil")
        pencil.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "Keyboard never rose")
        var samples: [String] = []
        let start = Date()
        while Date().timeIntervalSince(start) < 3 {
            samples.append(String(format: "%.1f:%d", Date().timeIntervalSince(start),
                                  app.keyboards.firstMatch.exists ? 1 : 0))
            Thread.sleep(forTimeInterval: 0.2)
        }
        XCTContext.runActivity(named: "keyboard samples \(samples.joined(separator: " "))") { _ in }
        save(session, "first-pencil-tap")
        XCTAssertTrue(app.keyboards.firstMatch.exists, "Keyboard dropped: \(samples)")
        app.terminate()
    }

    private func launchEditor(korean: Bool = false) -> (XCUIApplication, HelpCaptureSession) {
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        if korean {
            app.launchArguments.append(contentsOf: ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"])
        }
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] = "premium"
        app.launchEnvironment["TAPTION_HELP_SHOT"] = "guide-capture"
        app.launchEnvironment["AISS_HELP_START_STATE"] = "start-ch2"
        app.launchEnvironment["AISS_HELP_START_STATE_BUILD"] = "0"
        if let log = ProcessInfo.processInfo.environment["PHONE_INTERACTION_LOG_PATH"], !log.isEmpty {
            app.launchEnvironment["AISS_INTERACTION_LOG_PATH"] = log
        }
        app.launch()
        let session = HelpCaptureSession(app: app, test: self)
        XCTAssertTrue(session.waitReady(timeout: 120), "start-ch2 never became ready")
        session.settle(seconds: 1.5)
        return (app, session)
    }

    private func save(_ session: HelpCaptureSession, _ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        guard let path = ProcessInfo.processInfo.environment["PHONE_SHOT_OUT_DIR"], !path.isEmpty else {
            return
        }
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? screenshot.pngRepresentation.write(to: directory.appendingPathComponent("\(name).png"))
    }
}
