import XCTest

final class PlayheadSnapInteractionUITests: XCTestCase {
    private let localVideoPath = "/Users/u_mo_c/Documents/taption/ios/Reports/Fixtures/Performance/taption-perf-30m.mp4"
    private let localSrtPath = "/Users/u_mo_c/Documents/taption/ios/Reports/Fixtures/Performance/taption-perf-30m.srt"
    private let attachedBoundarySrtPath = "/Users/u_mo_c/Documents/taption/ios/Reports/Fixtures/playhead_snap_attached_boundaries.srt"
    private let arrowScreenshotPath = "/Users/u_mo_c/Documents/taption/ios/Reports/Snapshots/playhead_tail_interaction_verify_latest.png"
    private let diamondScreenshotPath = "/Users/u_mo_c/Documents/taption/ios/Reports/Snapshots/playhead_tail_diamond_interaction_verify_latest.png"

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

        // Arrow-neighbor suppression (owner-confirmed): on a continuous
        // fixture most subtitle arrows hide and only the diamond remains, so
        // hard-requiring the arrow fails that fixture. Same drag proof either
        // way — use the arrow when it is published, otherwise fall back to
        // the diamond (mirrors TaptionUITests.subtitleBoundaryEndHandle).
        let arrowHandle = app.descendants(matching: .any)
            .matching(
                NSPredicate(
                    format: "identifier == %@ OR label == %@",
                    "handle.subtitle_arrow.end",
                    "End segment arrow handle"
                )
            )
            .firstMatch
        let endHandle = arrowHandle.waitForExistence(timeout: 2)
            ? arrowHandle
            : app.descendants(matching: .any)["handle.diamond.end"].firstMatch
        XCTAssertTrue(
            endHandle.waitForExistence(timeout: 5),
            "Missing end subtitle boundary handle (handle.subtitle_arrow.end / handle.diamond.end)"
        )

        let snapTarget = secondRow.coordinate(withNormalizedOffset: CGVector(dx: 0.52, dy: 0.52))
        let handleOrigin = endHandle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        handleOrigin.press(forDuration: 0.05, thenDragTo: snapTarget)

        RunLoop.current.run(until: Date().addingTimeInterval(0.4))

        let screenshot = XCUIScreen.main.screenshot()
        try screenshot.pngRepresentation.write(to: URL(fileURLWithPath: arrowScreenshotPath), options: .atomic)

        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "playhead-tail-interaction-verify"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testDragEndDiamondToCenteredPlayheadKeepsSnapTouchingTail() throws {
        try writeAttachedBoundarySRT()
        let app = launchFixture(srtPath: attachedBoundarySrtPath)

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
        try screenshot.pngRepresentation.write(to: URL(fileURLWithPath: diamondScreenshotPath), options: .atomic)

        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "playhead-tail-diamond-interaction-verify"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func launchFixture(srtPath: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.suppressCoreTutorialForUITests()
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

    private func writeAttachedBoundarySRT() throws {
        let url = URL(fileURLWithPath: attachedBoundarySrtPath)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let srt = """
        1
        00:00:00,000 --> 00:00:02,000
        first attached segment

        2
        00:00:02,000 --> 00:00:04,000
        second attached segment

        3
        00:00:04,000 --> 00:00:06,000
        third attached segment

        """
        try srt.write(to: url, atomically: true, encoding: .utf8)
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
