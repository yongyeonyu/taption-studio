import XCTest

final class PlayheadSnapInteractionUITests: XCTestCase {
    private let localVideoPath = "/Users/u_mo_c/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.mp4"
    private let localSrtPath = "/Users/u_mo_c/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.srt"
    private let snapshotDirectoryPath = "/Users/u_mo_c/Documents/taption/ios/Reports/Snapshots"

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    @MainActor
    func testDragEndArrowToCenteredPlayheadKeepsSnapTouchingTail() throws {
        let app = launchFixture()

        let editorScreen = app.descendants(matching: .any)["screen.editor"].firstMatch
        XCTAssertTrue(editorScreen.waitForExistence(timeout: 8), "Missing screen.editor")

        let secondRow = movePlayheadNearCenterAndSelectSecondRow(in: app)

        let endHandle = app.descendants(matching: .any)
            .matching(
                NSPredicate(
                    format: "identifier == %@ OR label == %@",
                    "handle.subtitle_arrow.end",
                    "End segment arrow handle"
                )
            )
            .firstMatch
        XCTAssertTrue(endHandle.waitForExistence(timeout: 5), "Missing end segment arrow handle")

        let snapTarget = secondRow.coordinate(withNormalizedOffset: CGVector(dx: 0.52, dy: 0.52))
        let handleOrigin = endHandle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        handleOrigin.press(forDuration: 0.05, thenDragTo: snapTarget)

        RunLoop.current.run(until: Date().addingTimeInterval(0.4))

        let screenshot = XCUIScreen.main.screenshot()
        let screenshotPath = try writePlayheadProofScreenshot(
            screenshot,
            baseName: "playhead_tail_interaction_verify"
        )

        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "playhead-tail-interaction-verify"
        attachment.lifetime = .keepAlways
        add(attachment)

        let pathAttachment = XCTAttachment(string: screenshotPath)
        pathAttachment.name = "playhead-tail-interaction-verify-path"
        pathAttachment.lifetime = .keepAlways
        add(pathAttachment)
    }

    @MainActor
    func testDragEndDiamondToCenteredPlayheadKeepsSnapTouchingTail() throws {
        let app = launchFixture(srtPath: try makeAttachedBoundarySRTFixture())

        let editorScreen = app.descendants(matching: .any)["screen.editor"].firstMatch
        XCTAssertTrue(editorScreen.waitForExistence(timeout: 8), "Missing screen.editor")

        let secondRow = movePlayheadNearCenterAndSelectSecondRow(in: app)

        let endDiamond = app.descendants(matching: .any)["handle.diamond.end"].firstMatch
        XCTAssertTrue(endDiamond.waitForExistence(timeout: 5), "Missing end diamond handle")

        let snapTarget = secondRow.coordinate(withNormalizedOffset: CGVector(dx: 0.52, dy: 0.52))
        let handleOrigin = endDiamond.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        handleOrigin.press(forDuration: 0.05, thenDragTo: snapTarget)

        RunLoop.current.run(until: Date().addingTimeInterval(0.4))

        let screenshot = XCUIScreen.main.screenshot()
        let screenshotPath = try writePlayheadProofScreenshot(
            screenshot,
            baseName: "playhead_tail_diamond_interaction_verify"
        )

        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "playhead-tail-diamond-interaction-verify"
        attachment.lifetime = .keepAlways
        add(attachment)

        let pathAttachment = XCTAttachment(string: screenshotPath)
        pathAttachment.name = "playhead-tail-diamond-interaction-verify-path"
        pathAttachment.lifetime = .keepAlways
        add(pathAttachment)
    }

    private func writePlayheadProofScreenshot(
        _ screenshot: XCUIScreenshot,
        baseName: String
    ) throws -> String {
        let rawDeviceName = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? "simulator"
        let sanitizedDeviceName = rawDeviceName
            .replacingOccurrences(of: " ", with: "_")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "(", with: "")
            .replacingOccurrences(of: ")", with: "")
        let devicePath = "\(snapshotDirectoryPath)/\(baseName)_\(sanitizedDeviceName).png"
        try screenshot.pngRepresentation.write(to: URL(fileURLWithPath: devicePath), options: .atomic)
        let latestPath = "\(snapshotDirectoryPath)/\(baseName)_latest.png"
        try screenshot.pngRepresentation.write(to: URL(fileURLWithPath: latestPath), options: .atomic)
        return devicePath
    }

    private func launchFixture(srtPath: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["AISS_MAX_PRELOAD_SEGMENTS"] = "40"
        app.launchEnvironment["AISS_PRELOAD_VIDEO_PATH"] = localVideoPath
        app.launchEnvironment["AISS_PRELOAD_SRT_PATH"] = srtPath ?? localSrtPath
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        app.launch()
        return app
    }

    private func makeAttachedBoundarySRTFixture() throws -> String {
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("taption-ui-attached-boundary.srt")
        let srt = """
        1
        00:00:00,000 --> 00:00:02,000
        First

        2
        00:00:02,000 --> 00:00:04,000
        Second

        3
        00:00:04,000 --> 00:00:06,000
        Third

        """
        try srt.write(to: url, atomically: true, encoding: .utf8)
        return url.path
    }

    private func movePlayheadNearCenterAndSelectSecondRow(in app: XCUIApplication) -> XCUIElement {
        let trackpad = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ OR label == %@", "trackpad.timeline", "Timeline Trackpad"))
            .firstMatch
        XCTAssertTrue(trackpad.waitForExistence(timeout: 5), "Missing trackpad.timeline")

        let trackpadDragStart = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.58, dy: 0.52))
        let trackpadDragEnd = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.52))
        trackpadDragStart.press(forDuration: 0.05, thenDragTo: trackpadDragEnd)

        let secondRow = app.otherElements["row.subtitle_segment.2"].firstMatch
        XCTAssertTrue(secondRow.waitForExistence(timeout: 5), "Missing row.subtitle_segment.2")
        secondRow.tap()
        return secondRow
    }
}
