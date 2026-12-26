import XCTest

/// IPHNUX1107 phase 3: every popup an iPhone user can reach from the top bar
/// and the tool dock opens inside the window, and its close control is
/// reachable. English and Korean, portrait. Screens land in the xcresult and in
/// `PHONE_SHOT_OUT_DIR` (`popup-<lang>-<name>.png`).
final class PhonePopupInventoryUITests: XCTestCase {
    private struct Surface {
        let name: String
        let category: String?
        let opener: String
        let root: String
        let close: String?
    }

    private static let surfaces: [Surface] = [
        Surface(name: "auto-caption", category: "auto", opener: "button.phone.tool.auto_caption",
                root: "popup.waveform_vad_run", close: "button.auto_caption_menu.close"),
        Surface(name: "voice-segments", category: "auto", opener: "button.phone.tool.voice_activity",
                root: "popup.waveform_vad_run", close: "button.auto_caption_menu.close"),
        Surface(name: "cut-analysis", category: "auto", opener: "button.phone.tool.cut_analysis",
                root: "popup.waveform_vad_run", close: "button.auto_caption_menu.close"),
        Surface(name: "speakers", category: "auto", opener: "button.phone.tool.speakers",
                root: "popup.waveform_vad_run", close: "button.auto_caption_menu.close"),
        Surface(name: "translation", category: "auto", opener: "button.phone.tool.translation",
                root: "popup.waveform_vad_run", close: "button.auto_caption_menu.close"),
        Surface(name: "subtitle-style", category: "style", opener: "button.phone.tool.subtitle_style",
                root: "popup.subtitle_style", close: "button.subtitle_style.close"),
        Surface(name: "avatar-packs", category: "style", opener: "button.phone.tool.avatar_packs",
                root: "popup.avatar_pack_manager", close: "button.avatar_pack_manager.close"),
        Surface(name: "chapters", category: "subtitle", opener: "button.phone.tool.chapters",
                root: "panel.chapters", close: nil),
        Surface(name: "search", category: "subtitle", opener: "button.phone.tool.search",
                root: "overlay.subtitle_editor.search", close: nil),
        Surface(name: "marker-memo", category: "edit", opener: "button.phone.tool.marker",
                root: "popup.timeline_marker.memo", close: "button.timeline_marker.memo.cancel"),
        Surface(name: "open-files", category: "project", opener: "button.phone.tool.open_files",
                root: "popup.batch_caption_queue.import", close: "button.batch_caption_queue.import.cancel"),
        Surface(name: "project-export", category: "project", opener: "button.phone.tool.project_export",
                root: "popup.project_export", close: nil),
        Surface(name: "media-manager", category: "project", opener: "button.phone.tool.media_manager",
                root: "popup.finalier_media_manager", close: "button.finalier_media_manager.close"),
        Surface(name: "review-package", category: "project", opener: "button.phone.tool.review_package",
                root: "popup.review_package", close: "button.review_package.close"),
        Surface(name: "settings", category: "project", opener: "button.phone.tool.settings",
                root: "popup.settings", close: "button.settings.close"),
        Surface(name: "help", category: "project", opener: "button.phone.tool.help",
                root: "screen.help", close: "button.help.close"),
        Surface(name: "video-export", category: nil, opener: "button.phone.top.export",
                root: "menu.subtitle_style.footer_export", close: nil),
        Surface(name: "video-info", category: nil, opener: "label.phone.top.title",
                root: "popup.video.info", close: nil),
    ]

    func testEveryPhonePopupFitsAndClosesInEnglish() throws {
        try runInventory(korean: false)
    }

    func testEveryPhonePopupFitsAndClosesInKorean() throws {
        try runInventory(korean: true)
    }

    func testProjectExportTargetFollowsIncludeVideoAndRetainsSelection() throws {
        guard UIDevice.current.userInterfaceIdiom == .phone else {
            throw XCTSkip("iPhone project menu only")
        }
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let (app, session) = launchEditor(korean: true)
        defer { app.terminate() }
        element("button.phone.dock.project", in: app).tap()
        let opener = element("button.phone.tool.project_export", in: app)
        XCTAssertTrue(opener.waitForExistence(timeout: 10))
        opener.tap()
        let toggle = element("toggle.project_export.include_video", in: app)
        let mac = element("button.project_export.target.macbook", in: app)
        let pad = element("button.project_export.target.ipad", in: app)
        XCTAssertTrue(toggle.waitForExistence(timeout: 8))
        XCTAssertTrue(mac.waitForExistence(timeout: 5))
        XCTAssertTrue(pad.exists)
        session.settle(seconds: 0.5)
        if !mac.isEnabled { toggle.tap() }
        XCTAssertTrue(mac.isEnabled && pad.isEnabled)
        mac.tap()
        XCTAssertTrue(mac.isSelected)
        toggle.tap()
        XCTAssertFalse(mac.isEnabled)
        XCTAssertFalse(pad.isEnabled)
        toggle.tap()
        XCTAssertTrue(mac.isEnabled && pad.isEnabled)
        XCTAssertTrue(mac.isSelected)
    }

    private func runInventory(korean: Bool) throws {
        continueAfterFailure = true
        guard UIDevice.current.userInterfaceIdiom == .phone else {
            throw XCTSkip("iPhone popups only")
        }
        XCUIDevice.shared.orientation = .portrait
        let language = korean ? "ko" : "en"
        var verdicts: [String] = []
        for surface in Self.surfaces {
            let (app, session) = launchEditor(korean: korean)
            defer { app.terminate() }
            if let category = surface.category {
                element("button.phone.dock.\(category)", in: app).tap()
                session.settle(seconds: 0.5)
            }
            let opener = element(surface.opener, in: app)
            guard opener.waitForExistence(timeout: 10) else {
                XCTFail("\(surface.name): missing opener \(surface.opener)")
                verdicts.append("\(surface.name): FAIL missing opener")
                continue
            }
            opener.tap()
            let root = element(surface.root, in: app)
            guard root.waitForExistence(timeout: 8) else {
                save(session, "popup-\(language)-\(surface.name)-missing")
                XCTFail("\(surface.name): \(surface.root) did not open")
                verdicts.append("\(surface.name): FAIL did not open")
                continue
            }
            session.settle(seconds: 1.0)
            save(session, "popup-\(language)-\(surface.name)")
            let window = app.windows.firstMatch.frame
            let frame = root.frame
            let fits = frame.minX >= window.minX - 1 && frame.maxX <= window.maxX + 1
                && frame.minY >= window.minY - 1 && frame.maxY <= window.maxY + 1
            XCTAssertTrue(fits, "\(surface.name): \(frame) leaves the window \(window)")
            var closeVerdict = "n/a"
            if let closeID = surface.close {
                // `isHittable` reads false for some SwiftUI buttons inside
                // full-screen overlays even when they are on top, so the proof
                // is a real tap at the button's centre closing the popup.
                let close = element(closeID, in: app)
                var closed = false
                if close.waitForExistence(timeout: 3) {
                    close.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                    let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: root)
                    closed = XCTWaiter.wait(for: [gone], timeout: 5) == .completed
                }
                XCTAssertTrue(closed, "\(surface.name): tapping \(closeID) did not close it")
                closeVerdict = closed ? "close ok" : "close FAIL"
            }
            verdicts.append("\(surface.name): \(fits ? "fits" : "LEAVES WINDOW") \(closeVerdict) \(Int(frame.width))x\(Int(frame.height))")
        }
        let report = XCTAttachment(string: verdicts.joined(separator: "\n"))
        report.name = "popup-matrix-\(language)"
        report.lifetime = .keepAlways
        add(report)
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    /// The second launch in a run sometimes never reports ready within 120 s
    /// (seen on every IPHNUX1107 run); one relaunch recovers it.
    private func launchEditor(korean: Bool) -> (XCUIApplication, HelpCaptureSession) {
        for attempt in 0..<2 {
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
            app.launch()
            let session = HelpCaptureSession(app: app, test: self)
            if session.waitReady(timeout: attempt == 0 ? 60 : 120) {
                session.settle(seconds: 1.0)
                return (app, session)
            }
            app.terminate()
        }
        XCTFail("start-ch2 never became ready after a relaunch")
        let app = XCUIApplication()
        return (app, HelpCaptureSession(app: app, test: self))
    }

    private func save(_ session: HelpCaptureSession, _ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        guard let path = ProcessInfo.processInfo.environment["PHONE_SHOT_OUT_DIR"], !path.isEmpty else { return }
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? screenshot.pngRepresentation.write(to: directory.appendingPathComponent("\(name).png"))
    }
}
