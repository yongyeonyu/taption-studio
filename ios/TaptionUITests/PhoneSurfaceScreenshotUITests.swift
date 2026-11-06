import XCTest

/// iPhone chrome evidence (`PHNCHR1105`): the populated `start-ch2` editor,
/// each bottom tab's surface and the More sheet. PNGs land in
/// `TEST_RUNNER_PHONE_SHOT_OUT_DIR`. Each scene relaunches so one popup cannot
/// leak into the next.
final class PhoneSurfaceScreenshotUITests: XCTestCase {
    func testEveryBottomTabSurfaceOpens() throws {
        continueAfterFailure = true
        guard UIDevice.current.userInterfaceIdiom == .phone else {
            throw XCTSkip("iPhone chrome only")
        }
        let tabs: [(name: String, identifier: String)] = [
            ("files", "File"),
            ("voice", "button.phone.tab.voice"),
            ("chapters", "button.youtube_chapters"),
            ("style", "button.phone.tab.style"),
            ("auto", "button.phone.tab.stt"),
            ("save", "button.phone.tab.save"),
            ("export", "button.phone.tab.export")
        ]

        var (app, session) = launchEditor()
        save(session, "editor")
        let tools = app.descendants(matching: .any)["button.video.phoneTools"].firstMatch
        if tools.waitForExistence(timeout: 5) {
            tools.tap()
            session.settle(seconds: 0.8)
            save(session, "editor-expanded")
        }
        app.terminate()

        for tab in tabs {
            (app, session) = launchEditor()
            let button = app.descendants(matching: .any)[tab.identifier].firstMatch
            if button.waitForExistence(timeout: 10) {
                button.tap()
                session.settle(seconds: 1.5)
                save(session, "tab-\(tab.name)")
            } else {
                XCTFail("Missing \(tab.identifier)")
            }
            app.terminate()
        }

        (app, session) = launchEditor()
        let more = app.descendants(matching: .any)["button.phone.tab.more"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "Missing More tab")
        more.tap()
        let sheet = app.descendants(matching: .any)["popup.phone_more_menu"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5), "More sheet did not open")
        session.settle(seconds: 1.0)
        save(session, "more-top")
        sheet.descendants(matching: .scrollView).firstMatch.swipeUp()
        session.settle(seconds: 1.0)
        save(session, "more-bottom")
        app.terminate()
    }

    /// Portrait keeps undo and redo in the key column; landscape has no key
    /// column, so the tab row must carry them.
    func testTabRowCarriesHistoryOnlyInLandscape() throws {
        guard UIDevice.current.userInterfaceIdiom == .phone else {
            throw XCTSkip("iPhone chrome only")
        }
        XCUIDevice.shared.orientation = .portrait
        let (app, session) = launchEditor()
        defer { XCUIDevice.shared.orientation = .portrait }
        let undo = app.descendants(matching: .any)["button.phone.tab.undo"].firstMatch
        let redo = app.descendants(matching: .any)["button.phone.tab.redo"].firstMatch
        XCTAssertFalse(undo.exists, "Portrait tab row must not repeat undo")
        XCTAssertFalse(redo.exists, "Portrait tab row must not repeat redo")

        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(undo.waitForExistence(timeout: 10), "Landscape lost undo")
        XCTAssertTrue(redo.waitForExistence(timeout: 2), "Landscape lost redo")
        session.settle(seconds: 1.0)
        save(session, "landscape-editor")

        XCUIDevice.shared.orientation = .portrait
        session.settle(seconds: 1.5)
        XCTAssertFalse(undo.exists, "Undo stayed in the tab row after rotating back")
        app.terminate()
    }

    /// iPad keeps its menu cards and bottom menu. Opening the export menu
    /// exports nothing; this test never taps an option.
    func testPadMenusKeepTheirLayout() throws {
        continueAfterFailure = true
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            throw XCTSkip("iPad only")
        }
        var (app, session) = launchEditor()
        save(session, "ipad-editor")
        XCTAssertFalse(app.descendants(matching: .any)["button.phone.tab.undo"].firstMatch.exists)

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
        let tabs: [(name: String, identifier: String)] = [
            ("auto", "button.phone.tab.stt"),
            ("style", "button.phone.tab.style"),
            ("more", "button.phone.tab.more")
        ]
        var (app, session) = launchEditor(korean: true)
        save(session, "ko-editor")
        app.terminate()
        for tab in tabs {
            (app, session) = launchEditor(korean: true)
            let button = app.descendants(matching: .any)[tab.identifier].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 10), "Missing \(tab.identifier)")
            button.tap()
            session.settle(seconds: 1.5)
            save(session, "ko-\(tab.name)")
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
