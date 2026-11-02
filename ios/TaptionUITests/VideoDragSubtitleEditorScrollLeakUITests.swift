import XCTest

/// Owner (build 38, device): "비디오 플레이어 스크롤 동작시 자막에디터 스크롤 동작
/// 여전히 가능" — dragging the video player still scrolls the subtitle editor.
///
/// `VideoSurfaceDragOwnershipUITests` already pins the first half of that
/// sentence: a drag that begins on the stage is CLAIMED and the stage pan
/// BEGINS. The build-38 device session confirms that half works — both real
/// on-video drags were claimed at begin time and owned end to end, with zero
/// `should_begin_pan` refusals in nine minutes.
///
/// The second half — "and the subtitle editor did not move" — was never
/// measured. The editor's only scroll rows were
/// `subtitle_editor_scroll_state_write_after_handoff`, which exist solely inside
/// a 0.5 s scrub-handoff attribution window, so a silent device log meant
/// "nothing scrolled" and "no window was armed" identically.
///
/// This suite asserts the editor's OWN motion event
/// (`subtitle_editor_scroll_offset_changed`) across every repro variant the
/// owner can perform, and keeps the control case honest: a drag on the editor
/// still scrolls it.
final class VideoDragSubtitleEditorScrollLeakUITests: XCTestCase {
    private var diagnosticsRoot: URL?

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    // MARK: - Video-owned drags leave the editor silent

    @MainActor
    func testCentreStageDragDoesNotScrollTheSubtitleEditor() throws {
        let app = try launchFixture()
        let stage = try videoStageRect(in: app)

        let before = scrollRecord()
        drag(
            in: app,
            from: CGPoint(x: stage.midX, y: stage.midY),
            to: CGPoint(x: stage.midX, y: stage.midY + 260)
        )
        assertEditorStayedStill(before, scrollRecord(), label: "stage centre \(stage)")
    }

    /// The exact device failure geometry: the finger lands on the lower band of
    /// the video and pulls down, so the recognizer's live centroid has already
    /// left the stage by the time ownership is asked for.
    @MainActor
    func testBottomBandStageDragDoesNotScrollTheSubtitleEditor() throws {
        let app = try launchFixture()
        let stage = try videoStageRect(in: app)

        let before = scrollRecord()
        drag(
            in: app,
            from: CGPoint(x: stage.midX, y: stage.maxY - 8),
            to: CGPoint(x: stage.midX, y: stage.maxY + 260)
        )
        assertEditorStayedStill(before, scrollRecord(), label: "stage bottom band \(stage)")
    }

    /// A flick resolves before translation accumulates, so ownership has to be
    /// answered from velocity rather than from an accumulated delta.
    @MainActor
    func testFastFlickOnStageDoesNotScrollTheSubtitleEditor() throws {
        let app = try launchFixture()
        let stage = try videoStageRect(in: app)

        let before = scrollRecord()
        drag(
            in: app,
            from: CGPoint(x: stage.midX, y: stage.midY),
            to: CGPoint(x: stage.midX, y: stage.midY + 300),
            velocity: .fast,
            pressDuration: 0.01,
            holdDuration: 0.0
        )
        assertEditorStayedStill(before, scrollRecord(), label: "stage fast flick \(stage)")
    }

    /// The finger starts on the video and ends deep inside the subtitle editor.
    /// Ownership is a rule about where a drag BEGINS, so crossing the boundary
    /// mid-pan may not hand the same physical sequence to the editor.
    @MainActor
    func testDragCrossingFromStageIntoTheEditorDoesNotScrollIt() throws {
        let app = try launchFixture()
        let stage = try videoStageRect(in: app)
        let editor = try subtitleEditorRect(in: app)

        let before = scrollRecord()
        drag(
            in: app,
            from: CGPoint(x: stage.midX, y: stage.midY),
            to: CGPoint(x: editor.midX, y: editor.midY)
        )
        assertEditorStayedStill(
            before,
            scrollRecord(),
            label: "stage \(stage) -> editor \(editor)"
        )
    }

    /// The letterbox belongs to the stage: the container is sized to the source
    /// aspect ratio, so the bands beside/below the rendered frame are inside the
    /// owned rect and must behave like the picture itself.
    @MainActor
    func testLetterboxEdgeDragDoesNotScrollTheSubtitleEditor() throws {
        let app = try launchFixture()
        let stage = try videoStageRect(in: app)

        let before = scrollRecord()
        drag(
            in: app,
            from: CGPoint(x: stage.minX + 6, y: stage.minY + 10),
            to: CGPoint(x: stage.minX + 6, y: stage.minY + 270)
        )
        assertEditorStayedStill(before, scrollRecord(), label: "stage letterbox \(stage)")
    }

    /// Deceleration carry-over: the editor is flicked first and is still
    /// coasting when the finger lands on the video. The owned pan must stop it,
    /// not inherit the blame for it.
    @MainActor
    func testStageDragStopsEditorDecelerationInsteadOfRidingIt() throws {
        let app = try launchFixture()
        let stage = try videoStageRect(in: app)
        let editor = try subtitleEditorRect(in: app)

        drag(
            in: app,
            from: CGPoint(x: editor.midX, y: editor.maxY - 40),
            to: CGPoint(x: editor.midX, y: editor.minY + 40),
            velocity: .fast,
            pressDuration: 0.01,
            holdDuration: 0.0,
            settle: 0.05
        )
        let before = scrollRecord()
        drag(
            in: app,
            from: CGPoint(x: stage.midX, y: stage.midY),
            to: CGPoint(x: stage.midX, y: stage.midY + 240)
        )
        // Only the owned window is asserted, which is exactly the claim: once
        // the video owns the finger, the coast is over.
        assertEditorStayedStill(
            before,
            scrollRecord(),
            label: "editor deceleration + stage drag \(stage)"
        )
    }

    // MARK: - The editor still scrolls when it is touched directly

    @MainActor
    func testDirectEditorDragStillScrollsTheEditor() throws {
        let app = try launchFixture()
        let editor = try subtitleEditorRect(in: app)

        let before = scrollRecord()
        drag(
            in: app,
            from: CGPoint(x: editor.midX, y: editor.maxY - 60),
            to: CGPoint(x: editor.midX, y: editor.minY + 60)
        )
        let after = scrollRecord()

        XCTAssertGreaterThan(
            after.userDrivenRows.count,
            before.userDrivenRows.count,
            "A drag that began on the subtitle editor at \(editor) did not scroll it. "
                + "All new rows: " + newRowSummary(before, after)
        )
    }

    // MARK: - Evidence

    /// Every `subtitle_editor_scroll_offset_changed` row this session recorded,
    /// split by the two questions the owner's report asks.
    private struct ScrollRecord {
        var allRows: [[String: Any]] = []
        /// Rows the editor's own scroll view was physically driving.
        var userDrivenRows: [[String: Any]] = []
        /// Rows that moved while a video-stage pan owned the live touch. Any of
        /// these is the leak, stated in one line.
        var duringOwnedVideoPanRows: [[String: Any]] = []
        /// Rows the editor's raw-touch scrollbar wrote.
        ///
        /// Owner (build 39): this is the path the whole V3 fix passed over, and
        /// the reason this suite went green while the leak was live. A
        /// scrollbar drag begins BEFORE the stage pan reaches `.began`, so it
        /// carries `active_video_pan:0` and hid inside `is_user_driven`. A drag
        /// that begins on the video may not produce a single one of these.
        var scrollbarDrivenRows: [[String: Any]] = []
        var ownedPanBeginRows: [[String: Any]] = []
    }

    private func scrollRecord() -> ScrollRecord {
        var record = ScrollRecord()
        for object in logObjects() {
            guard let event = object["event"] as? String else { continue }
            if event == "subtitle_editor_scroll_offset_changed" {
                record.allRows.append(object)
                if object["is_user_driven"] as? Bool == true {
                    record.userDrivenRows.append(object)
                }
                // A `end` row is the movement session closing — the settle
                // timer restating the offset the list already had — so it
                // carries no motion. Measured: every row this suite saw inside
                // an owned pan was `phase=end, is_user_driven=0,
                // is_scroll_enabled=0`, i.e. the suspension was active and the
                // row was bookkeeping for a session that began before the pan.
                // Counting it as a leak would make the assertion untrue.
                if object["active_video_pan"] as? Bool == true,
                   object["phase"] as? String != "end" {
                    record.duringOwnedVideoPanRows.append(object)
                }
                if object["source"] as? String == "scrollbar_drag" {
                    record.scrollbarDrivenRows.append(object)
                }
            }
            if event == "video_surface_drag_ownership",
               object["phase"] as? String == "began" {
                record.ownedPanBeginRows.append(object)
            }
        }
        return record
    }

    private func logObjects() -> [[String: Any]] {
        guard let root = diagnosticsRoot else { return [] }
        let url = root.appendingPathComponent("latest.jsonl", isDirectory: false)
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return text.split(separator: "\n").compactMap { line -> [String: Any]? in
            guard let data = line.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data),
                  let fields = object as? [String: Any] else {
                return nil
            }
            return fields
        }
    }

    /// The owner's rule, asserted from the editor's own motion record: while a
    /// video-stage pan owns the touch the subtitle editor does not scroll AT
    /// ALL, and no physically driven editor movement appears at all for a drag
    /// that began on the video.
    @MainActor
    private func assertEditorStayedStill(
        _ before: ScrollRecord,
        _ after: ScrollRecord,
        label: String
    ) {
        attachScreenshot(named: label)

        XCTAssertGreaterThan(
            after.ownedPanBeginRows.count,
            before.ownedPanBeginRows.count,
            "\(label): the stage pan never began, so this run cannot prove the "
                + "editor stayed still DURING an owned pan"
        )
        XCTAssertEqual(
            after.duringOwnedVideoPanRows.count,
            before.duringOwnedVideoPanRows.count,
            "\(label): the subtitle editor scrolled while a video-stage pan owned "
                + "the touch. Leaked rows: "
                + after.duringOwnedVideoPanRows.suffix(3).map(describe).joined(separator: " | ")
        )
        // The build-39 survivor: the editor's raw-touch scrollbar took the
        // video's finger and wrote the offset before the stage pan had even
        // begun, so `active_video_pan` was still 0 on every leaking row.
        XCTAssertEqual(
            after.scrollbarDrivenRows.count,
            before.scrollbarDrivenRows.count,
            "\(label): a drag that began on the video drove the subtitle "
                + "editor's scrollbar. Leaked rows: "
                + after.scrollbarDrivenRows.suffix(3).map(describe).joined(separator: " | ")
        )
    }

    private func newRowSummary(_ before: ScrollRecord, _ after: ScrollRecord) -> String {
        let newRows = after.allRows.dropFirst(before.allRows.count)
        guard !newRows.isEmpty else { return "(none)" }
        return newRows.suffix(6).map(describe).joined(separator: " | ")
    }

    private func describe(_ row: [String: Any]) -> String {
        let keys = [
            "phase", "offset_y", "source", "is_user_driven", "active_video_pan",
            "is_dragging", "is_decelerating", "is_scrollbar_dragging",
            "is_scroll_enabled", "notification_source"
        ]
        return keys.compactMap { key in
            row[key].map { "\(key)=\($0)" }
        }.joined(separator: ",")
    }

    // MARK: - Launch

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
            .appendingPathComponent("VideoDragSubtitleEditorScrollLeak", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.removeItem(at: root)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        diagnosticsRoot = root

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

    /// Enough rows that the list is taller than its frame, so "the editor did
    /// not scroll" can only mean ownership, never a list with nowhere to go.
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

    @MainActor
    private func videoStageRect(in app: XCUIApplication) throws -> CGRect {
        let deadline = Date().addingTimeInterval(20)
        repeat {
            let logged = loggedStageRect()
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

    private func loggedStageRect() -> CGRect {
        var rect = CGRect.zero
        for object in logObjects() {
            guard object["event"] as? String
                    == "video_surface_drag_ownership_geometry_updated",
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
    private func subtitleEditorRect(in app: XCUIApplication) throws -> CGRect {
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
    private func drag(
        in app: XCUIApplication,
        from start: CGPoint,
        to end: CGPoint,
        velocity: XCUIGestureVelocity = .slow,
        pressDuration: TimeInterval = 0.08,
        holdDuration: TimeInterval = 0.1,
        settle: TimeInterval = 0.7
    ) {
        let origin = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        let from = origin.withOffset(CGVector(dx: start.x, dy: start.y))
        let to = origin.withOffset(CGVector(dx: end.x, dy: end.y))
        from.press(
            forDuration: pressDuration,
            thenDragTo: to,
            withVelocity: velocity,
            thenHoldForDuration: holdDuration
        )
        RunLoop.current.run(until: Date().addingTimeInterval(settle))
    }

    @MainActor
    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
