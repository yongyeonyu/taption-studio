import XCTest

/// Owner (build 36 device): "dragging the video player STILL scrolls the
/// subtitle editor".
///
/// The device log proved the window-level stage claim refuses real on-video
/// drags, so the sibling subtitle editor's scroll view resolves them. This
/// suite drives the simulator the same way a finger does and pins both sides
/// of the contract:
///
/// - a vertical drag that BEGINS anywhere on the visible video stage
///   (letterbox included, minus the documented right-edge volume zone) is owned
///   by the stage — claimed at begin time AND actually started, and
/// - a vertical drag that begins on the subtitle editor is never claimed.
///
/// These assert the app's own ownership record rather than subtitle-row
/// geometry, because row geometry cannot carry the claim. A measured run showed
/// the first element of a `row.subtitle_segment.*` query walking 1 -> 110 -> 81
/// -> 101 across three drags — the list is virtualized, so that element is
/// whichever row is materialized, and even a purely horizontal drag changed it.
/// `row.subtitle_segment.1` is not a usable anchor either: it is released once
/// the list leaves the top. A row-position assertion is therefore unable to
/// separate "the editor scrolled" from "the row was re-materialized", and with
/// a short fixture it silently passes because the list cannot scroll at all.
final class VideoSurfaceDragOwnershipUITests: XCTestCase {
    private var diagnosticsRoot: URL?

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    // MARK: - Tests

    @MainActor
    func testVerticalDragOnVideoStageCentreIsOwnedByTheStage() throws {
        let app = try launchFixture()
        let stage = try videoStageRect(in: app)

        let before = ownershipRecord()
        drag(
            in: app,
            from: CGPoint(x: stage.midX, y: stage.midY),
            to: CGPoint(x: stage.midX, y: stage.midY + 240)
        )
        let after = ownershipRecord()

        attachScreenshot(named: "video-stage-center-drag")
        assertStageOwnedDrag(before, after, label: "stage centre \(stage)")
    }

    /// The exact device failure: the finger lands on the lower band of the
    /// video (letterbox included) and pulls down, so the recognizer's live
    /// centroid has already crossed the stage edge by the time ownership is
    /// asked for. Pre-fix this begin-time question was answered with that
    /// centroid and refused; it is now answered with the touch-down point.
    @MainActor
    func testVerticalDragFromVideoStageBottomBandIsOwnedByTheStage() throws {
        let app = try launchFixture()
        let stage = try videoStageRect(in: app)

        let before = ownershipRecord()
        drag(
            in: app,
            from: CGPoint(x: stage.midX, y: stage.maxY - 8),
            to: CGPoint(x: stage.midX, y: stage.maxY + 240)
        )
        let after = ownershipRecord()

        attachScreenshot(named: "video-stage-bottom-band-drag")
        assertStageOwnedDrag(before, after, label: "stage bottom band \(stage)")
    }

    /// The other half of the contract: the stage must not take a drag that
    /// begins on the subtitle editor, so remembering a touch-down point cannot
    /// widen the claim beyond the video.
    @MainActor
    func testVerticalDragOnSubtitleEditorIsNotOwnedByTheStage() throws {
        let app = try launchFixture()
        let stage = try videoStageRect(in: app)
        let editor = try subtitleEditorRect(in: app, avoiding: stage)

        let before = ownershipRecord()
        drag(
            in: app,
            from: CGPoint(x: editor.midX, y: editor.midY + 120),
            to: CGPoint(x: editor.midX, y: editor.midY - 160)
        )
        let after = ownershipRecord()

        attachScreenshot(named: "subtitle-editor-drag")
        XCTAssertEqual(
            after.beginClaims.count,
            before.beginClaims.count,
            "The stage claimed a drag that began on the subtitle editor at \(editor): "
                + after.beginClaims.suffix(2).joined(separator: " | ")
        )
        XCTAssertEqual(
            after.began,
            before.began,
            "The stage pan began for a drag that started on the subtitle editor"
        )
    }

    // MARK: - Launch

    /// Mirrors the repository's proven local-fixture launch: the deterministic
    /// `no_audio_fallback_8s.mp4` + `subtitle_editor_scrollbar_long.srt` pair,
    /// and a diagnostics root on the HOST under `ios/Reports/Automation`. The
    /// app and the UI-test runner are separate sandboxed processes, so a path
    /// inside the runner's own container is not readable by the app.
    @MainActor
    private func launchFixture() throws -> XCUIApplication {
        let sourceVideoPath = fixturePath("no_audio_fallback_8s.mp4")
        try XCTSkipUnless(
            FileManager.default.isReadableFile(atPath: sourceVideoPath),
            "Harness precondition unmet — repository fixture missing at \(sourceVideoPath)"
        )

        let app = XCUIApplication()
        app.suppressCoreTutorialForUITests()
        let root = diagnosticsBaseRoot()
            .appendingPathComponent(
                "tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/uitest",
                isDirectory: true
            )
            .appendingPathComponent("VideoSurfaceDragOwnership", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.removeItem(at: root)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        diagnosticsRoot = root

        // The video is staged under a name the paired-SRT resolver cannot match,
        // so only the generated long SRT is loaded. Both files sit on the host
        // path the app already proves it can reach — it writes its own
        // automation log into this same directory.
        let videoPath = root.appendingPathComponent("drag-stage.mp4", isDirectory: false).path
        try? FileManager.default.copyItem(atPath: sourceVideoPath, toPath: videoPath)
        let srtPath = try writeScrollableSRT(in: root, rows: 150)

        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["AISS_MAX_PRELOAD_SEGMENTS"] = "200"
        app.launchEnvironment["AISS_PRELOAD_VIDEO_PATH"] = videoPath
        app.launchEnvironment["AISS_PRELOAD_SRT_PATH"] = srtPath
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        app.launchEnvironment["AISS_AUTOMATION_LOG_PATH"] = root
            .appendingPathComponent("latest.jsonl", isDirectory: false).path
        app.launchEnvironment["AISS_INTERACTION_LOG_PATH"] = root
            .appendingPathComponent("input.jsonl", isDirectory: false).path
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        app.launch()

        // DEX-203: `screen.editor` is an `.accessibilityElement(children:
        // .contain)` container that does not reliably surface as a queryable
        // element, so readiness is gated on the subtitle list itself — which is
        // also the surface these tests must observe.
        let subtitleList = app.descendants(matching: .any)["list.subtitle_segments"].firstMatch
        XCTAssertTrue(
            subtitleList.waitForExistence(timeout: 60),
            "Missing subtitle editor list"
        )
        return app
    }

    private func fixturePath(_ name: String) -> String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Reports/Fixtures/\(name)")
            .path
    }

    /// Enough rows that the subtitle editor list is taller than its frame, so
    /// "the editor did not scroll" can only mean ownership, never a list that
    /// had nowhere to go. All rows sit inside the 8 s fixture duration.
    private func writeScrollableSRT(in root: URL, rows: Int) throws -> String {
        let url = root.appendingPathComponent("drag-stage.srt", isDirectory: false)
        var text = ""
        for index in 1...rows {
            let start = Double(index - 1) * 0.05
            let end = start + 0.04
            text += "\(index)\n\(timecode(start)) --> \(timecode(end))\nScroll row \(index)\n\n"
        }
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url.path
    }

    private func timecode(_ seconds: Double) -> String {
        let milliseconds = Int((seconds * 1000).rounded())
        return String(
            format: "%02d:%02d:%02d,%03d",
            milliseconds / 3_600_000,
            (milliseconds / 60_000) % 60,
            (milliseconds / 1000) % 60,
            milliseconds % 1000
        )
    }

    private func diagnosticsBaseRoot() -> URL {
        if let override = ProcessInfo.processInfo.environment["TAPTION_UI_TEST_LOG_ROOT"],
           !override.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        return URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Reports/Automation/UITests", isDirectory: true)
    }

    // MARK: - Geometry

    /// The app's own window-space stage record is the primary source: the probe
    /// is a non-interactive `UIView`, so it is not guaranteed to be published to
    /// the accessibility tree.
    @MainActor
    private func videoStageRect(in app: XCUIApplication) throws -> CGRect {
        let deadline = Date().addingTimeInterval(20)
        var logged = CGRect.zero
        repeat {
            logged = (try? loggedStageRect()) ?? .zero
            if !logged.isEmpty { return logged }
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        } while Date() < deadline

        let probe = app.descendants(matching: .any)["VideoSurfaceDragOwnershipProbe"].firstMatch
        if probe.waitForExistence(timeout: 3), !probe.frame.isEmpty {
            return probe.frame
        }
        XCTFail(
            "Harness precondition unmet — no video stage rect from the automation log or the AX tree"
        )
        return .zero
    }

    /// Falls back to the app's own window-space stage geometry record when the
    /// probe view is not published to the accessibility tree.
    private func loggedStageRect() throws -> CGRect {
        guard let root = diagnosticsRoot else { return .zero }
        let url = root.appendingPathComponent("latest.jsonl", isDirectory: false)
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return .zero }
        // Only an ARMED stage can own a drag, so an unloaded-video interval
        // (`enablement: "no_video_loaded"`) must never supply the rect.
        var rect = CGRect.zero
        for line in text.split(separator: "\n") {
            guard line.contains("video_surface_drag_ownership_geometry_updated"),
                  let data = line.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  object["is_enabled"] as? Bool == true,
                  let x = object["stage_x"] as? Double,
                  let y = object["stage_y"] as? Double,
                  let width = object["stage_width"] as? Double,
                  let height = object["stage_height"] as? Double,
                  width > 0, height > 0 else { continue }
            rect = CGRect(x: x, y: y, width: width, height: height)
        }
        return rect
    }

    @MainActor
    private func subtitleEditorRect(in app: XCUIApplication, avoiding stage: CGRect) throws -> CGRect {
        let list = app.descendants(matching: .any)["list.subtitle_segments"].firstMatch
        if list.waitForExistence(timeout: 5), !list.frame.isEmpty {
            return list.frame
        }
        let panel = app.descendants(matching: .any)["panel.subtitle_editor"].firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 5), "Missing panel.subtitle_editor")
        return panel.frame
    }

    // MARK: - Input

    @MainActor
    private func drag(in app: XCUIApplication, from start: CGPoint, to end: CGPoint) {
        let origin = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        let from = origin.withOffset(CGVector(dx: start.x, dy: start.y))
        let to = origin.withOffset(CGVector(dx: end.x, dy: end.y))
        from.press(forDuration: 0.08, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.1)
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
    }

    // MARK: - Evidence

    /// The app's own ownership record, which is the surface this change alters.
    private struct OwnershipRecord {
        var beginClaims: [String] = []
        var beginRefusals: [String] = []
        var began = 0
    }

    private func ownershipRecord() -> OwnershipRecord {
        guard let root = diagnosticsRoot else { return OwnershipRecord() }
        let url = root.appendingPathComponent("latest.jsonl", isDirectory: false)
        let text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        var record = OwnershipRecord()
        for line in text.split(separator: "\n") {
            let row = String(line)
            if row.contains("\"video_stage_drag_claimed\""),
               row.contains("\"source\":\"should_begin_pan\"") {
                if row.contains("\"claimed\":true") {
                    record.beginClaims.append(row)
                } else {
                    record.beginRefusals.append(row)
                }
            }
            if row.contains("\"video_surface_drag_ownership\""),
               row.contains("\"phase\":\"began\"") {
                record.began += 1
            }
        }
        return record
    }

    /// The stage must answer the claim at BEGIN time and the stage pan must
    /// actually start. Pre-fix, `should_begin_pan` re-answered with the
    /// recognizer's post-slop centroid and refused with `outside_stage`, so the
    /// pan never began and the editor's scroll view inherited the finger.
    private func assertStageOwnedDrag(
        _ before: OwnershipRecord,
        _ after: OwnershipRecord,
        label: String
    ) {
        XCTAssertGreaterThan(
            after.beginClaims.count,
            before.beginClaims.count,
            "\(label): the stage did not claim the drag at begin time. New refusals: "
                + after.beginRefusals.suffix(3).joined(separator: " | ")
        )
        XCTAssertGreaterThan(
            after.began,
            before.began,
            "\(label): the stage pan never reached began after claiming the touch"
        )
    }

    @MainActor
    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
