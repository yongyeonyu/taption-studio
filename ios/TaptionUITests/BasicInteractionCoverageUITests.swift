import XCTest

/// LANE A (real-touch) — OWNER DIRECTIVE (07-29): every BASIC editor
/// interaction must be provable by XCUITest on the physical iPad. Eleven
/// behaviors, one test each (the split+cover pair shares one launch), each
/// followed by the owner's three common verifications:
///   (a) subtitle-editor reaction — the highlighted row set stays consistent
///       with the playhead subtitle (`row.subtitle_segment.*` value
///       "active…" vs `video_player.active_subtitle`),
///   (b) video-preview reaction — the live time/frame seam
///       (`widget.playhead.time_frame` / `label.video.time`, via the shared
///       `waitForPlayheadTimeLabel`) reports the expected frame,
///   (c) lane sync — BEFORE/AFTER wall-clock brackets are attached
///       (`attachLaneSyncBracket`) so the host can join each gesture against
///       the app's `timeline_drag_surface_frame_sync` /
///       `timeline_seek_settle_frame_sync` JSONL. The runner cannot read the
///       app container; that adjudication is explicitly the host's (Dex's)
///       job.
///
/// Fixture: on a physical device this reuses the staged beta fixture
/// convention (`TAPTION_XCUI_STAGED_FIXTURE` + `TAPTION_BETA_DEVICE_TEST`,
/// same staged media/SRT the trackpad/touch-keyboard lanes already use, which
/// provides dense subtitles and — per the staged plan — pre-seeded markers).
/// On a simulator it falls back to the repository bench fixture. Cut
/// boundaries are NOT pre-seeded: the cut tests create their own through the
/// real scissors control, which is itself owner behavior #5.
///
/// Failure wording contract: "Harness precondition unmet — …" marks an unmet
/// precondition (fixture/seam missing); every other failure text describes a
/// product defect.
///
/// Runtime budget: each test is bounded by short polls (no unbounded scroll
/// passes); the whole suite targets ~15 minutes on device including 10 app
/// launches.
final class BasicInteractionCoverageUITests: XCTestCase {
    // MARK: - Fixture plumbing

    private var localVideoPath: String {
        ProcessInfo.processInfo.environment["TAPTION_UI_TEST_BENCH_VIDEO"]
            ?? repositoryPerformanceFixturePath("taption-perf-30m.mp4")
    }
    private var localSrtPath: String {
        ProcessInfo.processInfo.environment["TAPTION_UI_TEST_BENCH_SRT"]
            ?? repositoryPerformanceFixturePath("taption-perf-30m.srt")
    }
    private func repositoryPerformanceFixturePath(_ name: String) -> String {
        repositoryFixturePath("Performance/\(name)")
    }
    private func repositoryFixturePath(_ name: String) -> String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Reports/Fixtures/\(name)")
            .path
    }

    private static var stagedFixtureHostBundleID: String? {
        guard let raw = ProcessInfo.processInfo.environment["UI_TEST_HOST_BUNDLE_ID"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !raw.isEmpty else { return nil }
        return raw
    }

    private var usesPhysicalDeviceStagedFixture: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        return true
        #endif
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    /// Mirrors the staged-fixture launch conventions already proven by the
    /// physical trackpad/touch-keyboard lanes (TaptionUITests.
    /// launchAppWithStagedTrackpadFixture); those helpers are private to their
    /// class, so this suite carries its own copy like every sibling suite.
    private func launchFixture(
        extraEnvironment: [String: String] = [:]
    ) -> XCUIApplication {
        // WAVJMP1129: on a device the staged-fixture seam exists only in
        // `Taption Tests`; a bare `XCUIApplication()` launched the owner's
        // FINALiER instead. Follow `UI_TEST_HOST_BUNDLE_ID` like TaptionUITests.
        let app = Self.stagedFixtureHostBundleID.map {
            XCUIApplication(bundleIdentifier: $0)
        } ?? XCUIApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] = "premium"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_PRODUCT_SURFACE"] = "beta"
        if usesPhysicalDeviceStagedFixture {
            // DEVUI017: the HeyDealer first-180s clip no longer exists on the
            // host, so the default staged fixture is the repo-owned Help sample
            // (`Taption/Resources/HelpSample/finalier_sample_en_16x9.mp4`, 71.2 s,
            // 30 fps CFR, 2136 frames) with its 18-cue reference SRT
            // (`finalier_sample_en_reference.srt`) copied next to it as
            // `finalier_sample_en_16x9.srt`. Every frame gate in this suite
            // (forward headroom 300, backward headroom > 300 after a 50 % seek
            // = frame 1068) holds for 2136 frames. Override per run
            // with TEST_RUNNER_TAPTION_XCUI_STAGED_MEDIA_FILENAME / _SUBTITLE_FILENAME.
            let mediaFilename = stagedEnvironmentValue(
                "TAPTION_XCUI_STAGED_MEDIA_FILENAME",
                defaultValue: Self.defaultStagedMediaFilename
            )
            let subtitleFilename = stagedEnvironmentValue(
                "TAPTION_XCUI_STAGED_SUBTITLE_FILENAME",
                defaultValue: Self.defaultStagedSubtitleFilename
            )
            app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "0"
            // WAVJMP1129: `Taption Tests` shows its console unless asked for
            // the editor root (TaptionTestsApp.rootView).
            app.launchEnvironment["TAPTION_XCUI_EDITOR_HOST"] = "1"
            app.launchEnvironment["TAPTION_XCUI_STAGED_FIXTURE"] = "1"
            app.launchEnvironment["TAPTION_XCUI_STAGED_MEDIA_FILENAME"] = mediaFilename
            app.launchEnvironment["TAPTION_XCUI_STAGED_SUBTITLE_FILENAME"] = subtitleFilename
            app.launchEnvironment["TAPTION_BETA_DEVICE_TEST"] = "1"
            app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_PLAN"] = "touch_keyboard_fixture"
            app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_MEDIA_FILENAME"] = mediaFilename
            app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_SUBTITLE_FILENAME"] = subtitleFilename
            app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_LOG_FILENAME"] = stagedEnvironmentValue(
                "TAPTION_XCUI_STAGED_PROOF_LOG_FILENAME",
                defaultValue: "beta-device-test-basic-interaction-xcui.jsonl"
            )
            app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_DIRECTORY"] = stagedEnvironmentValue(
                "TAPTION_XCUI_STAGED_TEST_DIRECTORY",
                defaultValue: "Documents/test"
            )
            app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_DURATION"] =
                stagedFixtureDurationSeconds(mediaFilename: mediaFilename)
            app.launchEnvironment["TAPTION_BETA_DEVICE_TEST_VISUAL_SNAPSHOTS"] = "0"
            // DEX/KPD fixture fix: `touch_keyboard_fixture` never builds the NLE
            // clip timeline on its own (`performTouchKeyboardFixtureBetaDeviceTest`
            // calls `prepareBetaDeviceTestMedia` with the default
            // `preparesNLETimeline: false`), so `nleTimelineClips` stays empty even
            // once real media/subtitles are staged — the scissors control and every
            // NLE-domain frame computation (`nleTimelineTotalFrames`) gate on
            // non-empty clips. `AISS_FORCE_NLE_MULTICLIP_FIXTURE` is the existing,
            // already-wired flag (`ContentViewModel+NLEForcedEditingFixture.swift`,
            // used by dozens of sibling XCUITests) that builds a real 2-clip NLE
            // timeline from the staged media regardless of which beta-device-test
            // plan requested it.
            app.launchEnvironment["AISS_FORCE_NLE_MULTICLIP_FIXTURE"] = "1"
        } else {
            app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
            app.launchEnvironment["AISS_MAX_PRELOAD_SEGMENTS"] = "40"
            app.launchEnvironment["AISS_PRELOAD_VIDEO_PATH"] = localVideoPath
            app.launchEnvironment["AISS_PRELOAD_SRT_PATH"] = localSrtPath
            app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        }
        for (key, value) in extraEnvironment {
            app.launchEnvironment[key] = value
        }
        app.suppressRestoredCaptionQueuePreviewForUITests()
        installSystemDialogAllowMonitor()
        app.launch()
        app.collapseRestoredCaptionQueueIfExpanded()
        if usesPhysicalDeviceStagedFixture {
            expectedStagedMediaFilename = app.launchEnvironment["TAPTION_XCUI_STAGED_MEDIA_FILENAME"]
        }
        return app
    }

    /// DEVUI017 d6: on the iPad the editor can come up with a DIFFERENT medium
    /// than the staged fixture (the restored Caption Queue previews its first
    /// job into the editor: `previewFirstQueueVideoIfNeeded`, device log
    /// `finalier_project_open_resolved project.finalier total_frames=47`,
    /// `label.video.filename = DJI_20260619142135_0074_D.MP4`). Every later
    /// gate then fails only after many 60 s idle waits. Fail here, naming the
    /// medium actually loaded, so a wrong fixture costs seconds, not minutes.
    private var expectedStagedMediaFilename: String?

    private func assertStagedMediaIsLoaded(_ app: XCUIApplication) {
        guard let expected = expectedStagedMediaFilename else { return }
        let filenameLabel = app.descendants(matching: .any)["label.video.filename"].firstMatch
        let outcome = waitForHarnessCondition(timeout: 15) {
            filenameLabel.exists && filenameLabel.label == expected
        }
        XCTAssertTrue(
            outcome.satisfied,
            "Harness precondition unmet — staged fixture not loaded: expected label.video.filename == "
                + "\(expected), got \(filenameLabel.exists ? filenameLabel.label : "<no video filename label>") "
                + "(stage Documents/test/\(expected) and keep the Caption Queue from previewing another video)"
        )
    }

    private func stagedEnvironmentValue(_ key: String, defaultValue: String) -> String {
        if let value = ProcessInfo.processInfo.environment[key]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !value.isEmpty {
            return value
        }
        return defaultValue
    }

    /// DEVUI017: a transport control is one `VideoTransportButton`, which the
    /// physical-iPad accessibility tree publishes as an `Other` wrapper that
    /// carries the identifier, with an inner `Button` whose identifier only
    /// survives for plain-glyph labels. Controls with a composite icon label
    /// (scissors mode icon, eraser mode icon, tab-timing icon) therefore never
    /// match `app.buttons[identifier]` on device (d2 hierarchy dump:
    /// `Other identifier: 'button.video.slice'` > `Button` without identifier).
    /// Query by identifier across every element type, like the sibling suites.
    private func transportControl(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    @MainActor
    private func subtitleRowCount(_ app: XCUIApplication) -> Int {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'row.subtitle_segment.'"))
            .count
    }

    /// Single source of truth mirrored from the staged trackpad lane: derive
    /// the declared duration from the staged media filename so media,
    /// subtitles and timeline agree.
    static let defaultStagedMediaFilename = "finalier_sample_en_16x9.mp4"
    static let defaultStagedSubtitleFilename = "finalier_sample_en_16x9.srt"
    /// Declared durations for staged fixtures whose filename carries no
    /// `firstNNNs` marker. Source of the Help sample value (2136 frames at 30 fps):
    /// `Taption/Resources/HelpSample/finalier_sample.provenance.json`.
    static let knownStagedFixtureDurationSeconds: [String: String] = [
        "finalier_sample_en_16x9": "71.2"
    ]

    private func stagedFixtureDurationSeconds(mediaFilename: String) -> String {
        if let explicit = ProcessInfo.processInfo
            .environment["TAPTION_XCUI_STAGED_DURATION_SECONDS"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !explicit.isEmpty {
            return explicit
        }
        let stem = (mediaFilename as NSString).deletingPathExtension
        if let known = Self.knownStagedFixtureDurationSeconds[stem] {
            return known
        }
        if let match = mediaFilename.range(
            of: #"first([0-9]+)s"#,
            options: [.regularExpression, .caseInsensitive]
        ) {
            let digits = mediaFilename[match].filter(\.isNumber)
            if let seconds = Int(digits), seconds > 0 {
                return "\(seconds)"
            }
        }
        return "180"
    }

    /// DEX-203 / screen.editor AX quirk: gate readiness on stable internal
    /// anchors (largest `panel.global_canvas` + `trackpad.timeline`), never on
    /// the `.contain` editor container that intermittently drops off the query
    /// tree on physical iPad.
    private func waitForEditorReady(_ app: XCUIApplication) {
        // Skips XCUITest's 60 s "animations complete" wait at every step
        // (basic7-basic11), as SubtitleSplitTrackpadTapUITests already does.
        app.setValue(false, forKey: "idleAnimationWaitEnabled")
        let canvas = largestGlobalCanvas(app)
        let outcome = waitForHarnessCondition(timeout: 30) { canvas.exists }
        XCTAssertTrue(
            outcome.satisfied,
            "Harness precondition unmet — editor not ready: panel.global_canvas missing after "
                + String(format: "%.1f", outcome.waitedSeconds) + "s"
        )
        let trackpad = trackpadElement(app)
        XCTAssertTrue(
            trackpad.waitForExistence(timeout: 15),
            "Harness precondition unmet — trackpad.timeline missing after editor became ready"
        )
        assertStagedMediaIsLoaded(app)
    }

    // MARK: - Seam accessors

    private func largestGlobalCanvas(_ app: XCUIApplication) -> XCUIElement {
        let query = app.descendants(matching: .any)
            .matching(identifier: "panel.global_canvas")
        return query.allElementsBoundByIndex.max {
            ($0.frame.width * $0.frame.height) < ($1.frame.width * $1.frame.height)
        } ?? query.firstMatch
    }

    private func trackpadElement(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier == %@ OR label == %@",
                "trackpad.timeline",
                "Timeline Trackpad"
            )
        ).firstMatch
    }

    /// Live playhead frame. Prefers the "F <current> / <total>" static text;
    /// falls back to the `panel.subtitle_track` sentinel value
    /// ("MM:SS.ss | F n / m; …").
    private func currentPlayheadFrame(_ app: XCUIApplication) -> Int? {
        playheadFramePair(app)?.current
    }

    private func totalTimelineFrames(_ app: XCUIApplication) -> Int? {
        playheadFramePair(app)?.total
    }

    private func playheadFramePair(_ app: XCUIApplication) -> (current: Int, total: Int)? {
        let frameLabel = app.staticTexts.matching(
            NSPredicate(format: "label MATCHES %@", "F [0-9]+ / [0-9]+")
        ).firstMatch
        if frameLabel.exists, let pair = parseFramePair(frameLabel.label) {
            return pair
        }
        let track = app.descendants(matching: .any)["panel.subtitle_track"].firstMatch
        guard track.exists else { return nil }
        return parseFramePair(String(describing: track.value))
    }

    private func parseFramePair(_ text: String) -> (current: Int, total: Int)? {
        guard let range = text.range(
            of: #"F\s*([0-9]+)\s*/\s*([0-9]+)"#,
            options: .regularExpression
        ) else {
            return nil
        }
        let numbers = text[range]
            .split(whereSeparator: { !$0.isNumber })
            .compactMap { Int($0) }
        guard numbers.count == 2 else { return nil }
        return (current: numbers[0], total: numbers[1])
    }

    private func subtitleTileQuery(_ app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "tile.subtitle_segment.")
        )
    }

    /// Clip buttons excluding the seam ✕ delete controls. The constant
    /// non-clip `button.nle_clip.edge_auto_scroll_replay` (if published) only
    /// shifts the absolute count, never a delta.
    private func nleClipQuery(_ app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@ AND NOT identifier BEGINSWITH %@",
                "button.nle_clip.",
                "button.nle_clip.delete_cut_boundary."
            )
        )
    }

    /// The seam ✕ merge control for a cut near `frame` (the committed seam
    /// can differ from the parsed playhead frame by a rounding step).
    private func deleteCutBoundaryButton(
        in app: XCUIApplication,
        near frame: Int,
        tolerance: Int = 3
    ) -> XCUIElement? {
        let query = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@",
                "button.nle_clip.delete_cut_boundary."
            )
        )
        let count = min(query.count, 16)
        for index in 0..<count {
            let candidate = query.element(boundBy: index)
            guard candidate.exists else { continue }
            let suffix = candidate.identifier.replacingOccurrences(
                of: "button.nle_clip.delete_cut_boundary.",
                with: ""
            )
            if let seam = Int(suffix), abs(seam - frame) <= tolerance {
                return candidate
            }
        }
        // Since cf0b8c8d1 (2026-08-17) the seam shows the transition control
        // (`button.nle_clip.transition.<left>|<right>`) instead of the ✕
        // (IPDXCU1201). Its id carries no frame, so place it by its screen X.
        let seams = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "button.nle_clip.transition.")
        )
        for index in 0..<min(seams.count, 16) {
            let candidate = seams.element(boundBy: index)
            guard candidate.exists,
                  !candidate.identifier.hasPrefix("button.nle_clip.transition_applied.")
            else { continue }
            // The right clip of a fresh cut is named `<source>_cut_<frame>`;
            // that frame is exact, while the screen-X mapping below misses on
            // the iPad (basic7: clip count rose 3→5 yet no seam matched).
            if let cutSuffix = candidate.identifier.range(
                of: #"_cut_[0-9]+$"#, options: .regularExpression
            ), let seam = Int(candidate.identifier[cutSuffix].dropFirst(5)),
               abs(seam - frame) <= tolerance {
                return candidate
            }
            if let seam = timelineFrame(app, atScreenX: candidate.frame.midX),
               abs(seam - frame) <= tolerance {
                return candidate
            }
        }
        return nil
    }

    /// Selected-subtitle boundary handle with the documented fallback chain:
    /// arrow (may render OUTSIDE a short segment — the owner's "외측 배치"
    /// case is covered because the drag starts on the handle's actual
    /// published frame either way), else diamond.
    private func boundaryHandle(_ app: XCUIApplication, edge: String) -> XCUIElement {
        let arrow = app.descendants(matching: .any)
            .matching(
                NSPredicate(
                    format: "(identifier == %@ OR label == %@) AND value == %@",
                    "handle.subtitle_arrow.\(edge)",
                    edge == "end" ? "End segment arrow handle" : "Start segment arrow handle",
                    // Neighboring cues publish the same ids off screen (basic9).
                    "selected"
                )
            )
            .firstMatch
        if arrow.waitForExistence(timeout: 2) {
            return arrow
        }
        return app.descendants(matching: .any)["handle.diamond.\(edge)"].firstMatch
    }

    // MARK: - Common verifications (owner's 3-point checklist)

    /// (a)+(b): highlighted-row consistency and the live time/frame seam.
    /// Bounded (≤3s) so eleven checkpoints cannot blow the suite budget.
    private func assertLaneSyncCheckpoint(
        _ app: XCUIApplication,
        step: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        // (b) video-preview seam is live and parseable.
        _ = waitForPlayheadTimeLabel(app, timeout: 10, step: step, file: file, line: line)
        let framePair = playheadFramePair(app)
        XCTAssertNotNil(
            framePair,
            "Harness precondition unmet — \(step): no parseable frame seam "
                + "(F n / m static text or panel.subtitle_track value)",
            file: file,
            line: line
        )

        // (a) subtitle-editor highlight vs playhead subtitle. When the video
        // panel shows an active subtitle, the editor must expose at least one
        // "active…" row (rows auto-center on the highlight). The inverse is
        // NOT asserted: gap rows may legitimately publish the active state
        // while the video overlay is empty.
        let videoActive = app.descendants(matching: .any)["video_player.active_subtitle"].firstMatch
        let activeRows = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@ AND value BEGINSWITH %@",
                "row.subtitle_segment.",
                "active"
            )
        )
        let outcome = waitForHarnessCondition(timeout: 3) {
            !videoActive.exists || activeRows.count > 0
        }
        XCTAssertTrue(
            outcome.satisfied,
            "\(step): subtitle editor highlight desynced from the playhead subtitle "
                + "(video overlay shows an active subtitle but no row.subtitle_segment.* "
                + "reports the active value after "
                + String(format: "%.1f", outcome.waitedSeconds) + "s)",
            file: file,
            line: line
        )

        let summary = XCTAttachment(
            string: [
                "step=\(step)",
                "frame=\(framePair.map { "\($0.current)/\($0.total)" } ?? "unparsed")",
                "video_active_subtitle=\(videoActive.exists)",
                "active_row_count=\(activeRows.count)"
            ].joined(separator: " ")
        )
        summary.name = "\(step)-common-verification"
        summary.lifetime = .keepAlways
        add(summary)
    }

    private func attachFailureContext(_ app: XCUIApplication, step: String, element: XCUIElement? = nil) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "\(step)-screenshot"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        if let element, element.exists {
            let frames = XCTAttachment(
                string: "element=\(element.identifier) frame=\(NSCoder.string(for: element.frame)) "
                    + "appFrame=\(NSCoder.string(for: app.frame))"
            )
            frames.name = "\(step)-element-frame"
            frames.lifetime = .keepAlways
            add(frames)
        }
    }

    // MARK: - Shared gestures

    /// Global-canvas seek to a normalized X (product's own jump surface).
    private func seekGlobalCanvas(_ app: XCUIApplication, toNormalizedX x: CGFloat) {
        let canvas = largestGlobalCanvas(app)
        guard canvas.exists else { return }
        let clamped = max(0.01, min(0.99, x))
        let start = canvas.coordinate(
            withNormalizedOffset: CGVector(dx: max(0.01, clamped - 0.03), dy: 0.5)
        )
        let end = canvas.coordinate(withNormalizedOffset: CGVector(dx: clamped, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end)
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
    }

    /// Playback advancement and forward stepping need headroom; a terminal
    /// playhead makes a correct product look frozen (harness fault).
    private func ensureForwardHeadroom(_ app: XCUIApplication, minimumRemaining: Int = 300) {
        guard let pair = playheadFramePair(app) else { return }
        if pair.total - pair.current < minimumRemaining {
            seekGlobalCanvas(app, toNormalizedX: 0.25)
        }
    }

    /// Moves the playhead into subtitle-dense territory and selects the
    /// second editor row (mirrors the proven PlayheadSnapInteraction pattern).
    @discardableResult
    private func movePlayheadAndSelectSecondRow(_ app: XCUIApplication) -> XCUIElement {
        let trackpad = trackpadElement(app)
        XCTAssertTrue(
            trackpad.waitForExistence(timeout: 10),
            "Harness precondition unmet — missing trackpad.timeline"
        )
        let dragStart = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.58, dy: 0.52))
        let dragEnd = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.52))
        dragStart.press(forDuration: 0.05, thenDragTo: dragEnd)

        var secondRow = app.descendants(matching: .any)["row.subtitle_segment.2"].firstMatch
        if !secondRow.waitForExistence(timeout: 8), let rowAtPlayhead = subtitleRowAtPlayhead(app) {
            // The 180 s staged medium puts this drag about a minute in; the
            // lazy editor list follows the playhead and no longer holds row 2
            // (IPDXCU1201). Any subtitle row under the playhead serves the
            // callers: they only need a selected cue whose boundaries are on
            // screen.
            secondRow = rowAtPlayhead
        }
        XCTAssertTrue(
            secondRow.exists,
            "Harness precondition unmet — no subtitle row near the playhead after trackpad move"
        )
        // Read-only zoom ignores row taps by design; there the cue under the
        // playhead is already the active one.
        if secondRow.isHittable { secondRow.tap() }
        return secondRow
    }

    /// Editor row of the subtitle cue nearest the playhead, read from the row
    /// labels ("Subtitle 14, 00:30.50 to 00:34.00: …") and the subtitle-track
    /// sentinel ("MM:SS.ss | F n / m; …").
    private func subtitleRowAtPlayhead(_ app: XCUIApplication) -> XCUIElement? {
        let track = app.descendants(matching: .any)["panel.subtitle_track"].firstMatch
        let trackValue = track.exists ? (track.value as? String ?? "") : ""
        guard let playhead = parseClockSeconds(trackValue) else {
            let note = XCTAttachment(
                string: "subtitle track exists=\(track.exists) value=\(trackValue)"
            )
            note.name = "subtitle-row-at-playhead"
            note.lifetime = .keepAlways
            add(note)
            return nil
        }
        let cues = app.buttons.matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@",
                "row.subtitle_segment.",
                "Subtitle "
            )
        )
        // On-screen means inside the editor list's frame. basic8 found no row
        // with an `isHittable` filter although the hierarchy showed one; the
        // cause was not measured, so a miss attaches what was skipped and why.
        let list = app.descendants(matching: .any)["list.subtitle_segments"].firstMatch
        let listFrame = list.exists ? list.frame : .null
        var best: (cue: XCUIElement, distance: Double)?
        var skipped: [String] = []
        for index in 0..<min(cues.count, 40) {
            let cue = cues.element(boundBy: index)
            guard cue.exists else { continue }
            let frame = cue.frame
            if !listFrame.isNull, !listFrame.contains(CGPoint(x: frame.midX, y: frame.midY)) {
                skipped.append("off-list \(cue.label.prefix(40))")
                continue
            }
            let times = cue.label.components(separatedBy: " to ")
            guard times.count >= 2,
                  let start = parseClockSeconds(times[0]),
                  let end = parseClockSeconds(times[1])
            else {
                skipped.append("unparsed \(cue.label.prefix(40))")
                continue
            }
            let distance = playhead < start ? start - playhead : max(0, playhead - end)
            if best == nil || distance < best!.distance {
                best = (cue, distance)
            }
        }
        if best == nil {
            let note = XCTAttachment(
                string: "playhead=\(playhead) cues=\(cues.count) list=\(listFrame)\n"
                    + skipped.joined(separator: "\n")
            )
            note.name = "subtitle-row-at-playhead"
            note.lifetime = .keepAlways
            add(note)
        }
        return best?.cue
    }

    /// First "MM:SS" or "MM:SS.ss" in the text, as seconds. The subtitle-track
    /// sentinel reads "01:01 / 03:00 | F …" (no hundredths), the row labels
    /// "00:30.50".
    private func parseClockSeconds(_ text: String) -> Double? {
        guard let range = text.range(of: #"[0-9]{2}:[0-9]{2}(?:\.[0-9]+)?"#, options: .regularExpression)
        else { return nil }
        let parts = text[range].split(separator: ":")
        guard parts.count == 2, let minutes = Double(parts[0]), let seconds = Double(parts[1])
        else { return nil }
        return minutes * 60 + seconds
    }

    /// Deep zoom via the product's own triangle control so points-per-frame is
    /// large enough for frame-exact drag math (and magnet thresholds).
    private func zoomToTriangleScale(_ app: XCUIApplication) {
        let triangle = app.descendants(matching: .any)["button.trackpad.one_frame_scale"].firstMatch
        XCTAssertTrue(
            triangle.waitForExistence(timeout: 8),
            "Harness precondition unmet — missing button.trackpad.one_frame_scale"
        )
        let probe = TaptionTimelineProjectionSeam.probe(in: app)
        let before = TaptionTimelineProjectionSeam.state(of: probe)
        triangle.tap()
        _ = waitForTimelineProjectionChange(in: app, from: before, timeout: 4)
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
    }

    /// Frame of an on-screen X under the CURRENT projection, or nil.
    private func timelineFrame(_ app: XCUIApplication, atScreenX x: CGFloat) -> Int? {
        let state = TaptionTimelineProjectionSeam.state(
            of: TaptionTimelineProjectionSeam.probe(in: app)
        )
        guard let total = totalTimelineFrames(app) else { return nil }
        return TaptionTimelineProjectionSeam.frame(atScreenX: x, state: state, totalFrames: total)
    }

    /// Creates a clip cut with the real scissors and returns the seam ✕
    /// control plus the cut frame. Handles the persisted slice-target setting
    /// by toggling once (long-press) when the tap opened the subtitle-split
    /// popup instead.
    private func performClipCut(_ app: XCUIApplication) -> (deleteControl: XCUIElement, cutFrame: Int) {
        ensureForwardHeadroom(app)
        // Move off frame zero / off existing boundaries so the scissors are enabled.
        if let frame = currentPlayheadFrame(app), frame < 30 {
            seekGlobalCanvas(app, toNormalizedX: 0.35)
        }
        let slice = transportControl(app, "button.video.slice")
        XCTAssertTrue(
            slice.waitForExistence(timeout: 8),
            "Harness precondition unmet — missing scissors transport control"
        )
        let outcome = waitForHarnessCondition(timeout: 5) { slice.isEnabled }
        XCTAssertTrue(
            outcome.satisfied,
            "Harness precondition unmet — scissors disabled at the current playhead"
        )
        guard let cutFrame = currentPlayheadFrame(app) else {
            XCTFail("Harness precondition unmet — unreadable playhead frame before cut")
            return (slice, -1)
        }
        let clipCountBefore = nleClipQuery(app).count
        let splitPopup = app.descendants(matching: .any)["popup.subtitle_split"].firstMatch
        slice.tap()

        var control: XCUIElement?
        _ = waitForHarnessCondition(timeout: 4) {
            if splitPopup.exists { return true }
            control = self.deleteCutBoundaryButton(in: app, near: cutFrame)
            return control != nil || self.nleClipQuery(app).count > clipCountBefore
        }
        if splitPopup.exists {
            // Persisted subtitle target: cancel the popup, toggle the target
            // once on the scissors, cut again (mirrors the proven How-to-Filter
            // copy-cut recovery).
            let cancel = app.buttons["button.subtitle_split.cancel"].firstMatch
            if cancel.exists { cancel.tap() } else { splitPopup.tap() }
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
            slice.press(forDuration: 0.8)
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
            slice.tap()
            _ = waitForHarnessCondition(timeout: 5) {
                control = self.deleteCutBoundaryButton(in: app, near: cutFrame)
                return control != nil || self.nleClipQuery(app).count > clipCountBefore
            }
        }
        if control == nil {
            control = deleteCutBoundaryButton(in: app, near: cutFrame, tolerance: 6)
        }
        guard let deleteControl = control else {
            attachFailureContext(app, step: "clip-cut-create")
            XCTFail(
                "Scissors tap did not create a visible cut boundary near frame \(cutFrame) "
                    + "(clip count before=\(clipCountBefore) after=\(nleClipQuery(app).count))"
            )
            return (slice, cutFrame)
        }
        return (deleteControl, cutFrame)
    }

    // MARK: - 1. 자막 세그먼트 길이조정 (boundary arrow drag, exact commit)

    /// Budget ≤ 90s. Drags the selected subtitle's END then START boundary
    /// handle (arrow preferred, incl. exterior placement; diamond fallback)
    /// and proves each release COMMITS: the handle moves ≥ the minimum delta
    /// and its committed screen X — and therefore its projected frame — is
    /// stable across two reads 0.4s apart (no bounce-back).
    @MainActor
    func testPhysicalSubtitleBoundaryArrowDragCommitsExactFrame() throws {
        let app = launchFixture()
        waitForEditorReady(app)
        movePlayheadAndSelectSecondRow(app)
        zoomToTriangleScale(app)

        for (edge, offset) in [("end", CGFloat(48)), ("start", CGFloat(-40))] {
            let step = "boundary-\(edge)-drag"
            let handle = boundaryHandle(app, edge: edge)
            XCTAssertTrue(
                handle.waitForExistence(timeout: 6),
                "Harness precondition unmet — \(step): no subtitle \(edge) boundary handle "
                    + "(handle.subtitle_arrow.\(edge) / handle.diamond.\(edge))"
            )
            assertDragPrecondition(handle, in: app, step: step)
            let beforeSnapshot = captureHandleQuerySnapshot(
                handle,
                identifier: handle.identifier,
                label: "before_drag"
            )
            let beforeFrame = timelineFrame(app, atScreenX: beforeSnapshot.midX)
            let bracket = TaptionLaneSyncBracket(step: step, startFrame: currentPlayheadFrame(app))

            let origin = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            origin.press(
                forDuration: 0.12,
                thenDragTo: origin.withOffset(CGVector(dx: offset, dy: 0)),
                withVelocity: .slow,
                thenHoldForDuration: 0.2
            )

            // Committed = moved AND stable across a second read.
            let moved = waitForHarnessCondition(timeout: 5) {
                let fresh = self.boundaryHandle(app, edge: edge)
                return fresh.exists && abs(fresh.frame.midX - beforeSnapshot.midX) > 8
            }
            let firstRead = boundaryHandle(app, edge: edge).frame.midX
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
            let secondRead = boundaryHandle(app, edge: edge).frame.midX
            let afterFrame = timelineFrame(app, atScreenX: secondRead)
            attachLaneSyncBracket(
                bracket,
                endFrame: currentPlayheadFrame(app),
                extraLines: [
                    "join_extra=subtitle_boundary_adjusted,boundary_drag_finished",
                    "before_mid_x=\(beforeSnapshot.midX) committed_mid_x=\(secondRead)",
                    "before_projected_frame=\(beforeFrame.map(String.init) ?? "n/a")",
                    "committed_projected_frame=\(afterFrame.map(String.init) ?? "n/a")"
                ]
            )
            if !moved.satisfied {
                attachFailureContext(app, step: step, element: handle)
            }
            XCTAssertTrue(
                moved.satisfied,
                "\(step): boundary handle did not move after a real drag "
                    + "(beforeX=\(beforeSnapshot.midX) afterX=\(firstRead))"
            )
            XCTAssertEqual(
                firstRead,
                secondRead,
                accuracy: 1.5,
                "\(step): released boundary did not stay committed — it moved again after "
                    + "release (first=\(firstRead) second=\(secondRead))"
            )
            if let beforeFrame, let afterFrame {
                XCTAssertNotEqual(
                    beforeFrame,
                    afterFrame,
                    "\(step): committed frame did not change (\(beforeFrame) -> \(afterFrame))"
                )
            }
            assertLaneSyncCheckpoint(app, step: step)
        }
    }

    // MARK: - 2. 다이아몬드 핸들 위치 조정

    /// Budget ≤ 75s. Drags the diamond handle (attached-boundary pair) and
    /// asserts the boundary moved and stayed committed. If the fixture
    /// publishes no diamond, the end boundary is first magnet-dragged onto the
    /// next start to create an attached pair (real product route).
    @MainActor
    func testPhysicalSubtitleDiamondHandleDragMovesBoundary() throws {
        let app = launchFixture()
        waitForEditorReady(app)
        movePlayheadAndSelectSecondRow(app)
        zoomToTriangleScale(app)

        var diamond = app.descendants(matching: .any)["handle.diamond.end"].firstMatch
        if !diamond.waitForExistence(timeout: 3) {
            // Create an attached boundary through the real arrow-drag route.
            let arrow = boundaryHandle(app, edge: "end")
            XCTAssertTrue(
                arrow.waitForExistence(timeout: 5),
                "Harness precondition unmet — neither a diamond nor an end arrow handle exists"
            )
            let origin = arrow.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            origin.press(
                forDuration: 0.12,
                thenDragTo: origin.withOffset(CGVector(dx: 60, dy: 0)),
                withVelocity: .slow,
                thenHoldForDuration: 0.2
            )
            diamond = app.descendants(matching: .any)["handle.diamond.end"].firstMatch
            XCTAssertTrue(
                diamond.waitForExistence(timeout: 5),
                "Harness precondition unmet — could not stage an attached boundary diamond"
            )
        }

        // The diamond sits on the lane's top edge and XCUITest calls it not
        // hittable there (basic12), so judge it by the real drag below and only
        // require it to be on screen here.
        let diamondFrame = diamond.frame
        XCTAssertTrue(
            app.frame.contains(CGPoint(x: diamondFrame.midX, y: diamondFrame.midY)),
            "Harness precondition unmet — diamond off screen: \(diamondFrame)"
        )
        let beforeX = diamond.frame.midX
        let bracket = TaptionLaneSyncBracket(step: "diamond-drag", startFrame: currentPlayheadFrame(app))
        // Aim at the cue side: a silence gap owns its border (basic13).
        let origin = diamond.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5))
        origin.press(
            forDuration: 0.12,
            thenDragTo: origin.withOffset(CGVector(dx: -44, dy: 0)),
            withVelocity: .slow,
            thenHoldForDuration: 0.2
        )
        let moved = waitForHarnessCondition(timeout: 5) {
            let fresh = app.descendants(matching: .any)["handle.diamond.end"].firstMatch
            return fresh.exists && abs(fresh.frame.midX - beforeX) > 8
        }
        let committedX = app.descendants(matching: .any)["handle.diamond.end"].firstMatch.frame.midX
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        let secondRead = app.descendants(matching: .any)["handle.diamond.end"].firstMatch.frame.midX
        attachLaneSyncBracket(
            bracket,
            endFrame: currentPlayheadFrame(app),
            extraLines: [
                "join_extra=subtitle_boundary_adjusted,paired_boundary",
                "before_mid_x=\(beforeX) committed_mid_x=\(secondRead)"
            ]
        )
        if !moved.satisfied {
            attachFailureContext(app, step: "diamond-drag", element: diamond)
        }
        XCTAssertTrue(
            moved.satisfied,
            "Diamond handle drag did not move the attached boundary (beforeX=\(beforeX))"
        )
        XCTAssertEqual(
            committedX,
            secondRead,
            accuracy: 1.5,
            "Diamond boundary did not stay committed after release "
                + "(first=\(committedX) second=\(secondRead))"
        )
        assertLaneSyncCheckpoint(app, step: "diamond-drag")
    }

    // MARK: - 3. 자막 분할 + 덮치기 (split, then long-press range cover)

    /// Budget ≤ 110s. Splits the playhead subtitle through the scissors
    /// (subtitle target, popup confirm) asserting the visible tile count grows,
    /// then sweeps from a tile into its neighbor to range-select it and executes 덮치기 (overwrite) from
    /// `popup.subtitle_selection_actions`, asserting the neighbor was consumed.
    @MainActor
    func testPhysicalSubtitleSplitThenCoverOverwritesNeighbor() throws {
        let app = launchFixture()
        waitForEditorReady(app)
        movePlayheadAndSelectSecondRow(app)
        zoomToTriangleScale(app)

        // --- Split ---
        let slice = transportControl(app, "button.video.slice")
        XCTAssertTrue(
            slice.waitForExistence(timeout: 8),
            "Harness precondition unmet — missing scissors transport control"
        )
        _ = waitForHarnessCondition(timeout: 5) { slice.isEnabled }
        let splitPopup = app.descendants(matching: .any)["popup.subtitle_split"].firstMatch
        let tilesBeforeSplit = subtitleTileQuery(app).count
        let splitBracket = TaptionLaneSyncBracket(
            step: "subtitle-split",
            startFrame: currentPlayheadFrame(app)
        )
        slice.tap()
        if !splitPopup.waitForExistence(timeout: 3) {
            // Persisted clip target: toggle once and retry (real long-press route).
            slice.press(forDuration: 0.8)
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
            // The first tap cut the clip and moved the cue start onto the
            // playhead. Splitting there leaves only a one-frame silence, which
            // is not a tile (basic12), so move inside the cue first.
            let nextFrame = transportControl(app, "button.video.nextFrame")
            for _ in 0..<45 { nextFrame.tap() }
            slice.tap()
            XCTAssertTrue(
                splitPopup.waitForExistence(timeout: 4),
                "Scissors (subtitle target) did not open the subtitle split popup"
            )
        }
        let confirm = app.buttons["button.subtitle_split.confirm"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 4), "Split popup lacks its confirm button")
        confirm.tap()
        let splitApplied = waitForHarnessCondition(timeout: 5) {
            !splitPopup.exists && self.subtitleTileQuery(app).count > tilesBeforeSplit
        }
        attachLaneSyncBracket(
            splitBracket,
            endFrame: currentPlayheadFrame(app),
            extraLines: [
                "join_extra=subtitle_split (editor interaction trace)",
                "tiles_before=\(tilesBeforeSplit) tiles_after=\(subtitleTileQuery(app).count)"
            ]
        )
        if !splitApplied.satisfied {
            attachFailureContext(app, step: "subtitle-split")
        }
        XCTAssertTrue(
            splitApplied.satisfied,
            "Confirmed subtitle split did not add a visible segment "
                + "(before=\(tilesBeforeSplit) after=\(subtitleTileQuery(app).count))"
        )
        assertLaneSyncCheckpoint(app, step: "subtitle-split")

        // --- Cover (덮치기) ---
        let tiles = subtitleTileQuery(app)
        var targetTile: XCUIElement?
        let tileCount = min(tiles.count, 24)
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for index in 0..<tileCount {
            let tile = tiles.element(boundBy: index)
            guard tile.exists else { continue }
            let frame = tile.frame
            // A sweep must start more than 36 pt from any cue edge.
            guard frame.width > 90, app.frame.insetBy(dx: 40, dy: 0).contains(
                CGPoint(x: frame.midX, y: frame.midY)
            ) else { continue }
            let distance = abs(frame.midX - app.frame.midX)
            if distance < bestDistance {
                bestDistance = distance
                targetTile = tile
            }
        }
        guard let tile = targetTile else {
            XCTFail("Harness precondition unmet — no visible subtitle tile wide enough for a long-press range selection")
            return
        }
        let tilesBeforeCover = subtitleTileQuery(app).count
        let coverBracket = TaptionLaneSyncBracket(
            step: "subtitle-cover",
            startFrame: currentPlayheadFrame(app)
        )
        // BUG-015: a selection sweep is a drag without a hold (a 0.4 s hold is
        // Reorder, SUBTITLE_SEGMENT_UX_SCENARIO.md item 2). Sweep from the
        // cue's centre to 40 pt past its end so the finger lands in the NEXT
        // cue; release opens the selection popup.
        let pressOrigin = tile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let sweepDistance = tile.frame.width / 2 + 40
        pressOrigin.press(
            forDuration: 0.05,
            thenDragTo: pressOrigin.withOffset(CGVector(dx: sweepDistance, dy: 0)),
            withVelocity: .default,
            thenHoldForDuration: 0.1
        )
        let selectionPopup = app.descendants(matching: .any)
            .matching(
                NSPredicate(
                    format: "identifier IN %@",
                    ["popup.subtitle_selection_actions", "label.subtitle_selection_action.count"]
                )
            )
            .firstMatch
        if !selectionPopup.waitForExistence(timeout: 4) {
            attachFailureContext(app, step: "subtitle-cover", element: tile)
            XCTFail(
                "Selection sweep did not open popup.subtitle_selection_actions "
                    + "(release after a \(Int(sweepDistance))pt rightward sweep)"
            )
            return
        }
        let overwrite = app.buttons["button.subtitle_selection_action.overwrite"].firstMatch
        XCTAssertTrue(overwrite.waitForExistence(timeout: 3), "Selection popup lacks the overwrite (덮치기) action")
        XCTAssertTrue(
            overwrite.isEnabled,
            "Harness precondition unmet — overwrite disabled for this selection "
                + "(neighbor may be a gap); pick a denser region"
        )
        overwrite.tap()
        let covered = waitForHarnessCondition(timeout: 5) {
            !selectionPopup.exists && self.subtitleTileQuery(app).count < tilesBeforeCover
        }
        attachLaneSyncBracket(
            coverBracket,
            endFrame: currentPlayheadFrame(app),
            extraLines: [
                "join_extra=subtitle_segment_long_press_selection_release_resolved,subtitle_boundary_adjusted(is_overwrite_triggered)",
                "tiles_before=\(tilesBeforeCover) tiles_after=\(subtitleTileQuery(app).count)"
            ]
        )
        if !covered.satisfied {
            attachFailureContext(app, step: "subtitle-cover")
        }
        XCTAssertTrue(
            covered.satisfied,
            "Overwrite (덮치기) did not consume the range-selected neighbor "
                + "(before=\(tilesBeforeCover) after=\(subtitleTileQuery(app).count))"
        )
        assertLaneSyncCheckpoint(app, step: "subtitle-cover")
    }

    // MARK: - 4. 자막 자석 (magnet snap on boundary drag)

    /// Budget ≤ 75s. At triangle zoom (points-per-frame large, snap threshold
    /// ≥ 6 frames) the END boundary is dragged to a release point a few points
    /// SHORT of the fixed-center playhead; the magnet must pull the committed
    /// boundary onto the playhead exactly (prioritized playhead candidate).
    /// The bracket names the magnet join keys for host adjudication.
    @MainActor
    func testPhysicalSubtitleBoundaryMagnetSnapsToPlayhead() throws {
        let app = launchFixture()
        waitForEditorReady(app)
        movePlayheadAndSelectSecondRow(app)
        zoomToTriangleScale(app)

        let handle = boundaryHandle(app, edge: "end")
        XCTAssertTrue(
            handle.waitForExistence(timeout: 6),
            "Harness precondition unmet — no end boundary handle for the magnet drag"
        )
        assertDragPrecondition(handle, in: app, step: "magnet-drag")

        let projectionState = TaptionTimelineProjectionSeam.state(
            of: TaptionTimelineProjectionSeam.probe(in: app)
        )
        guard let playheadX = TaptionTimelineProjectionSeam.scalar("playhead", in: projectionState),
              let playheadFrame = currentPlayheadFrame(app) else {
            XCTFail(
                "Harness precondition unmet — projection seam lacks playhead scalar "
                    + "(state=\(projectionState)); Debug build required"
            )
            return
        }

        // Release 6pt short of the playhead X: within the ≥6-frame magnet
        // window at triangle zoom, but NOT the exact pixel — so an exact
        // committed match proves the magnet, not the finger.
        let releaseShortfall: CGFloat = handle.frame.midX < CGFloat(playheadX) ? -6 : 6
        let bracket = TaptionLaneSyncBracket(step: "magnet-drag", startFrame: playheadFrame)
        let origin = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let appOrigin = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        let target = appOrigin.withOffset(
            CGVector(dx: CGFloat(playheadX) + releaseShortfall, dy: handle.frame.midY)
        )
        origin.press(
            forDuration: 0.12,
            thenDragTo: target,
            withVelocity: .slow,
            thenHoldForDuration: 0.3
        )

        // Committed boundary must land ON the playhead frame (snap), not on
        // the raw release frame.
        // The arrow is drawn inside the cue, so its center is not the boundary
        // (basic11: app committed 1851, arrow center read 1847). Read the
        // cue's end time from its editor row instead.
        var committedFrame: Int?
        let snapped = waitForHarnessCondition(timeout: 5) {
            let cues = app.buttons.matching(
                NSPredicate(
                    format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@",
                    "row.subtitle_segment.",
                    "Subtitle "
                )
            )
            for index in 0..<min(cues.count, 40) {
                let cue = cues.element(boundBy: index)
                guard cue.exists else { continue }
                let times = cue.label.components(separatedBy: " to ")
                guard times.count >= 2, let end = self.parseClockSeconds(times[1]) else { continue }
                let endFrame = Int((end * 30).rounded())
                if committedFrame == nil
                    || abs(endFrame - playheadFrame) < abs(committedFrame! - playheadFrame) {
                    committedFrame = endFrame
                }
            }
            guard let committedFrame else { return false }
            return abs(committedFrame - playheadFrame) <= 1
        }
        attachLaneSyncBracket(
            bracket,
            endFrame: currentPlayheadFrame(app),
            extraLines: [
                "join_extra=subtitle_boundary_adjusted(adjustment_uses_magnet_snapping),magnet_snapped",
                "playhead_frame=\(playheadFrame)",
                "committed_boundary_frame=\(committedFrame.map(String.init) ?? "unknown")",
                "release_shortfall_points=\(releaseShortfall)"
            ]
        )
        if !snapped.satisfied {
            attachFailureContext(app, step: "magnet-drag", element: handle)
        }
        XCTAssertTrue(
            snapped.satisfied,
            "Magnet did not snap the released boundary onto the playhead frame "
                + "(playhead=\(playheadFrame) committed=\(committedFrame.map(String.init) ?? "unknown"))"
        )
        assertLaneSyncCheckpoint(app, step: "magnet-drag")
    }

    // MARK: - 5. 클립 컷 + 직후 이동에도 컷 유지 (0.75s grace gate)

    /// Budget ≤ 80s. Creates a clip cut with the real scissors, then
    /// IMMEDIATELY starts a drag ON the seam ✕ (the exact owner gesture that
    /// used to silently undo the cut, build 663) and asserts the cut
    /// SURVIVES: seam ✕ still present, clip count unchanged. Which defense
    /// fired (drag-cancel vs 0.75s post-cut grace,
    /// `NLEClipCutBoundaryDeleteArmingPolicy`) is decidable host-side from
    /// `nle_clip_cut_boundary_delete_ignored.activation_gesture` inside the
    /// attached bracket.
    @MainActor
    func testPhysicalClipCutSurvivesImmediateTimelineMove() throws {
        let app = launchFixture()
        waitForEditorReady(app)

        let bracket = TaptionLaneSyncBracket(
            step: "cut-then-immediate-move",
            startFrame: currentPlayheadFrame(app)
        )
        let (deleteControl, cutFrame) = performClipCut(app)
        let clipCountAfterCut = nleClipQuery(app).count

        // Immediately grab the timeline AT the seam ✕ and pan left — the
        // regression gesture. No settling wait on purpose.
        let grabOrigin = deleteControl.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        grabOrigin.press(
            forDuration: 0.08,
            thenDragTo: grabOrigin.withOffset(CGVector(dx: -140, dy: 0)),
            withVelocity: .fast,
            thenHoldForDuration: 0
        )
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))

        let seamStillExists = deleteCutBoundaryButton(in: app, near: cutFrame, tolerance: 6) != nil
        let clipCountAfterMove = nleClipQuery(app).count
        attachLaneSyncBracket(
            bracket,
            endFrame: currentPlayheadFrame(app),
            extraLines: [
                "join_extra=nle_clip_split,nle_clip_cut_boundary_delete_ignored(activation_gesture),nle_clip_boundary_joined(must be ABSENT for this seam)",
                "cut_frame=\(cutFrame)",
                "clip_count_after_cut=\(clipCountAfterCut) after_move=\(clipCountAfterMove)",
                "seam_delete_control_survives=\(seamStillExists)"
            ]
        )
        if !seamStillExists || clipCountAfterMove < clipCountAfterCut {
            attachFailureContext(app, step: "cut-then-immediate-move")
        }
        XCTAssertTrue(
            seamStillExists,
            "Cut boundary near frame \(cutFrame) disappeared after an immediate timeline "
                + "move — the post-cut grace/tap gate failed (build 663 regression)"
        )
        XCTAssertGreaterThanOrEqual(
            clipCountAfterMove,
            clipCountAfterCut,
            "Clip was merged back by the immediate move (count \(clipCountAfterCut) -> \(clipCountAfterMove))"
        )
        assertLaneSyncCheckpoint(app, step: "cut-then-immediate-move")
    }

    // MARK: - 6. 클립 붙이기 (deliberate seam ✕ tap after the grace)

    /// Budget ≤ 80s. Creates a cut, waits PAST the 0.75s grace, then commits
    /// a clean tap on the seam ✕ and asserts the boundary deletes (clips
    /// merge): the ✕ disappears and the clip count drops back.
    @MainActor
    func testPhysicalClipCutBoundaryJoinsOnDeliberateTapAfterGrace() throws {
        let app = launchFixture()
        waitForEditorReady(app)

        let (deleteControl, cutFrame) = performClipCut(app)
        let clipCountAfterCut = nleClipQuery(app).count

        // Sit out the grace window (0.75s) with margin.
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))

        let bracket = TaptionLaneSyncBracket(
            step: "cut-join-after-grace",
            startFrame: currentPlayheadFrame(app)
        )
        XCTAssertTrue(
            deleteControl.exists,
            "Harness precondition unmet — seam control vanished before the deliberate join"
        )
        // The seam ✕ is gone (cf0b8c8d1); the app joins a same-source cut when
        // the scissors are pressed with the playhead exactly on the seam
        // (`performPlayheadSlice` → `playheadExactClipMergeFrame`). The cut
        // leaves the playhead on the seam (IPDXCU1201).
        transportControl(app, "button.video.slice").tap()

        let joined = waitForHarnessCondition(timeout: 5) {
            self.deleteCutBoundaryButton(in: app, near: cutFrame, tolerance: 6) == nil
                && self.nleClipQuery(app).count < clipCountAfterCut
        }
        attachLaneSyncBracket(
            bracket,
            endFrame: currentPlayheadFrame(app),
            extraLines: [
                "join_extra=nle_clip_boundary_joined(activation_gesture=tap)",
                "cut_frame=\(cutFrame)",
                "clip_count_after_cut=\(clipCountAfterCut) after_join=\(nleClipQuery(app).count)"
            ]
        )
        if !joined.satisfied {
            attachFailureContext(app, step: "cut-join-after-grace")
        }
        XCTAssertTrue(
            joined.satisfied,
            "Deliberate ✕ tap after the 0.75s grace did not merge the cut at frame \(cutFrame) "
                + "(clip count \(clipCountAfterCut) -> \(nleClipQuery(app).count))"
        )
        assertLaneSyncCheckpoint(app, step: "cut-join-after-grace")
    }

    // MARK: - 7. 두 손가락 줌 확대·축소

    /// Budget ≤ 60s. Reuses the proven pinch route (XCUIElement.pinch on the
    /// live waveform lane): zoom IN must grow the projected content width,
    /// zoom OUT must shrink it — direction-exact, not just "changed".
    @MainActor
    func testPhysicalTwoFingerPinchZoomInAndOutChangesProjection() throws {
        let app = launchFixture()
        waitForEditorReady(app)

        let surface = app.descendants(matching: .any)["timeline.surface.waveform_panel"].firstMatch
        XCTAssertTrue(
            surface.waitForExistence(timeout: 10),
            "Harness precondition unmet — missing waveform pinch surface"
        )
        let probe = TaptionTimelineProjectionSeam.probe(in: app)
        XCTAssertTrue(
            probe.waitForExistence(timeout: 8),
            "Harness precondition unmet — missing timeline projection probe (Debug build required)"
        )

        for (name, scale, expectsGrowth) in [("pinch-zoom-in", CGFloat(1.8), true), ("pinch-zoom-out", CGFloat(0.55), false)] {
            let before = TaptionTimelineProjectionSeam.state(
                of: TaptionTimelineProjectionSeam.probe(in: app)
            )
            let contentBefore = TaptionTimelineProjectionSeam.scalar("content", in: before)
            let bracket = TaptionLaneSyncBracket(step: name, startFrame: currentPlayheadFrame(app))
            surface.pinch(withScale: scale, velocity: scale > 1 ? 1.0 : -1.0)
            let changed = waitForTimelineProjectionChange(in: app, from: before, timeout: 4)
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
            let after = TaptionTimelineProjectionSeam.state(
                of: TaptionTimelineProjectionSeam.probe(in: app)
            )
            let contentAfter = TaptionTimelineProjectionSeam.scalar("content", in: after)
            attachLaneSyncBracket(
                bracket,
                endFrame: currentPlayheadFrame(app),
                extraLines: [
                    "content_before=\(contentBefore.map { "\($0)" } ?? "n/a")",
                    "content_after=\(contentAfter.map { "\($0)" } ?? "n/a")"
                ]
            )
            XCTAssertTrue(changed, "\(name): pinch did not change the canonical timeline projection")
            if let contentBefore, let contentAfter {
                if expectsGrowth {
                    XCTAssertGreaterThan(
                        contentAfter,
                        contentBefore,
                        "\(name): zoom-in pinch did not grow the projected content width"
                    )
                } else {
                    XCTAssertLessThan(
                        contentAfter,
                        contentBefore,
                        "\(name): zoom-out pinch did not shrink the projected content width"
                    )
                }
            }
            assertLaneSyncCheckpoint(app, step: name)
        }
    }

    // MARK: - 8. 터치위젯 드래그 빠르게/천천히

    /// Budget ≤ 70s. One FAST and one SLOW trackpad drag; each must move the
    /// live time/frame seam and the released value must remain settled.
    @MainActor
    func testPhysicalTrackpadFastAndSlowDragsMovePlayheadAndSettle() throws {
        let app = launchFixture()
        waitForEditorReady(app)
        ensureForwardHeadroom(app)

        let trackpad = trackpadElement(app)
        XCTAssertTrue(
            trackpad.waitForExistence(timeout: 10),
            "Harness precondition unmet — missing trackpad.timeline"
        )
        let positionLabel = waitForPlayheadTimeLabel(app, timeout: 20, step: "trackpad-drags")

        for (name, velocity, fromX, toX) in [
            // Natural scrolling (DEVTRI1129): a leftward finger moves the
            // playhead later. Start leftward so a run that begins at frame 0
            // does not clamp and read as a frozen seam (IPDXCU1201).
            ("trackpad-fast-drag", XCUIGestureVelocity.fast, CGFloat(0.80), CGFloat(0.20)),
            ("trackpad-slow-drag", XCUIGestureVelocity.slow, CGFloat(0.30), CGFloat(0.75))
        ] {
            let beforeLabel = positionLabel.label
            let bracket = TaptionLaneSyncBracket(step: name, startFrame: currentPlayheadFrame(app))
            let start = trackpad.coordinate(withNormalizedOffset: CGVector(dx: fromX, dy: 0.5))
            let end = trackpad.coordinate(withNormalizedOffset: CGVector(dx: toX, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: velocity, thenHoldForDuration: 0)

            let movedOutcome = waitForHarnessCondition(timeout: 5) {
                positionLabel.exists && positionLabel.label != beforeLabel
            }
            let settledLabel = positionLabel.label
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
            attachLaneSyncBracket(
                bracket,
                endFrame: currentPlayheadFrame(app),
                extraLines: [
                    "velocity=\(name.contains("fast") ? "fast" : "slow")",
                    "label_before=\(beforeLabel) label_settled=\(settledLabel)"
                ]
            )
            XCTAssertTrue(
                movedOutcome.satisfied,
                "\(name): trackpad drag did not move the playhead time seam (label stuck at \(beforeLabel))"
            )
            XCTAssertEqual(
                positionLabel.label,
                settledLabel,
                "\(name): released drag did not stay settled (settled=\(settledLabel) later=\(positionLabel.label))"
            )
            assertLaneSyncCheckpoint(app, step: name)
        }
    }

    // MARK: - WAVJMP1129 클립 몸통 끌기 후 떼기

    /// Owner 2026-11-29: dragging across a clip's waveform and releasing
    /// threw the playhead back to the start. The clip body Button action ran
    /// its seek-to-clip-start route on release. After the fix the playhead
    /// stays where the drag left it.
    @MainActor
    func testPhysicalClipBodyDragReleaseKeepsPlayheadOffClipStart() throws {
        let app = launchFixture()
        // The editor never reports idle here; without this each step waits 60 s.
        app.setValue(false, forKey: "idleAnimationWaitEnabled")
        waitForEditorReady(app)
        seekGlobalCanvas(app, toNormalizedX: 0.25)

        let screenMidX = app.windows.firstMatch.frame.midX
        // Half-open containment: a clip whose leading edge sits exactly at the
        // centre (IPDGAT1130 run 3: 683..1366 on a 1366 pt window) is under it.
        let clip = nleClipQuery(app).allElementsBoundByIndex
            .filter { $0.exists && $0.frame.minX <= screenMidX && $0.frame.maxX > screenMidX }
            .max { $0.frame.width < $1.frame.width }
        guard let clip else {
            attachFailureContext(app, step: "clip-body-drag-release")
            XCTFail("Harness precondition unmet — no clip under the playhead")
            return
        }
        let beforeFrame = currentPlayheadFrame(app) ?? -1
        XCTAssertGreaterThan(beforeFrame, 30, "Harness precondition unmet — seek did not leave the start")

        let start = app.windows.firstMatch.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: screenMidX, dy: clip.frame.midY))
        start.press(
            forDuration: 0.05,
            // WAVJMP1129 round 1: a 90 pt leftward drag released at frame 0
            // because the waveform canvas scrub anchored on a stale layout
            // (~0) and its commit won over the clip body pan.
            thenDragTo: start.withOffset(CGVector(dx: -90, dy: 0)),
            withVelocity: .slow,
            thenHoldForDuration: 0.1
        )
        RunLoop.current.run(until: Date().addingTimeInterval(1.0))
        let afterFrame = currentPlayheadFrame(app) ?? -1
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "clip-body-drag-release"
        shot.lifetime = .keepAlways
        add(shot)
        attachLaneSyncBracket(
            TaptionLaneSyncBracket(step: "clip-body-drag-release", startFrame: beforeFrame),
            endFrame: afterFrame,
            extraLines: ["clip=\(clip.identifier)", "before=\(beforeFrame) after=\(afterFrame)"]
        )
        // A leftward drag moves the playhead back from `beforeFrame`, but only
        // by the drag's own travel, never to the start.
        XCTAssertLessThan(afterFrame, beforeFrame, "before=\(beforeFrame) after=\(afterFrame)")
        XCTAssertGreaterThan(
            afterFrame,
            beforeFrame / 2,
            "Releasing a clip body drag threw the playhead toward the start "
                + "(before=\(beforeFrame) after=\(afterFrame))"
        )
    }

    // MARK: - PLAYRT1129 재생 중 빠르게·느리게 버튼

    /// Frames the playhead advances over `seconds` of wall time.
    private func framesAdvanced(_ app: XCUIApplication, over seconds: TimeInterval) -> Int {
        let start = currentPlayheadFrame(app) ?? 0
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
        return (currentPlayheadFrame(app) ?? 0) - start
    }

    /// SPDSLD1205: holding Play shows the speed slider; its right side plays
    /// faster and its left side slower, and the trackpad under it stays still.
    @MainActor
    func testPhysicalPlayHoldShowsSpeedSliderAndRightIsFaster() throws {
        let app = launchFixture()
        app.setValue(false, forKey: "idleAnimationWaitEnabled")
        waitForEditorReady(app)
        seekGlobalCanvas(app, toNormalizedX: 0.1)
        let play = transportControl(app, "button.video.playPause")
        let slider = app.descendants(matching: .any)["slider.video.playback_speed"].firstMatch
        XCTAssertTrue(play.waitForExistence(timeout: 10), "Missing play button")
        XCTAssertFalse(slider.exists, "The speed slider shows before the hold")
        play.press(forDuration: 1.4)
        XCTAssertTrue(slider.waitForExistence(timeout: 3), "Hold did not show the speed slider")
        XCTAssertEqual(slider.value as? String, "x1.0", "A fresh slider is not at 1x")
        XCTAssertEqual(framesAdvanced(app, over: 1), 0, "The hold started playback")

        // A drag on the slider changes the speed and does not scrub the timeline.
        let before = currentPlayheadFrame(app)
        let middle = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        middle.press(
            forDuration: 0.05,
            thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        )
        XCTAssertEqual(currentPlayheadFrame(app), before, "The slider drag moved the playhead")
        let fastRate = try XCTUnwrap(rate(of: slider), "No speed value on the slider")
        XCTAssertGreaterThan(fastRate, 1, "Sliding right did not raise the speed")

        play.tap()
        let fastFrames = framesAdvanced(app, over: 2)
        play.tap()
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5)).tap()
        let slowRate = try XCTUnwrap(rate(of: slider), "No speed value on the slider")
        XCTAssertLessThan(slowRate, 1, "The left side did not lower the speed")
        play.tap()
        let slowFrames = framesAdvanced(app, over: 2)
        play.tap()
        let note = XCTAttachment(
            string: "fast x\(fastRate)=\(fastFrames) frames, slow x\(slowRate)=\(slowFrames) frames"
        )
        note.lifetime = .keepAlways
        add(note)
        XCTAssertGreaterThan(fastFrames, slowFrames * 2, "fast=\(fastFrames) slow=\(slowFrames)")

        play.press(forDuration: 1.4)
        XCTAssertTrue(
            waitForHarnessCondition(timeout: 3) { !slider.exists }.satisfied,
            "A second hold did not hide the speed slider"
        )
    }

    /// The slider's accessibility value is its speed, such as "x1.5".
    private func rate(of slider: XCUIElement) -> Double? {
        (slider.value as? String).flatMap { Double($0.dropFirst()) }
    }

    /// BUG-014: a ruler drag scrubs without adding a marker. The tap at the
    /// same spot afterwards proves the spot can add one.
    @MainActor
    func testPhysicalRulerDragScrubsWithoutAddingMarker() throws {
        let app = launchFixture()
        app.setValue(false, forKey: "idleAnimationWaitEnabled")
        waitForEditorReady(app)
        seekGlobalCanvas(app, toNormalizedX: 0.5)
        let ruler = app.descendants(matching: .any)["gesture.timeline_markers"].firstMatch
        XCTAssertTrue(ruler.waitForExistence(timeout: 6), "Harness precondition unmet — ruler missing")
        let visible = ruler.frame.intersection(app.frame)
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let start = CGVector(dx: visible.minX + visible.width * 0.31, dy: visible.midY)
        let point = origin.withOffset(start)
        let popup = app.descendants(matching: .any)["popup.timeline_marker.memo"].firstMatch
        let before = try XCTUnwrap(currentPlayheadFrame(app), "Playhead frame label unavailable")
        point.press(
            forDuration: 0.05,
            thenDragTo: origin.withOffset(CGVector(dx: start.dx + 160, dy: start.dy))
        )
        XCTAssertFalse(popup.waitForExistence(timeout: 2), "A ruler drag added a marker")
        XCTAssertNotEqual(currentPlayheadFrame(app), before, "The ruler drag did not scrub")
        point.tap()
        XCTAssertTrue(popup.waitForExistence(timeout: 5), "A short ruler tap did not add a marker")
    }

    /// BUG-014 follow-up: the ruler hint and Help say "hold a marker to delete
    /// it". Add a marker with a tagged memo, hold it, then tap the same spot:
    /// a deleted marker gives an empty memo, a surviving one shows the tag.
    @MainActor
    func testPhysicalRulerMarkerHoldDeletesMarker() throws {
        let app = launchFixture()
        app.setValue(false, forKey: "idleAnimationWaitEnabled")
        waitForEditorReady(app)
        seekGlobalCanvas(app, toNormalizedX: 0.5)
        let ruler = app.descendants(matching: .any)["gesture.timeline_markers"].firstMatch
        XCTAssertTrue(ruler.waitForExistence(timeout: 6), "Harness precondition unmet — ruler missing")
        let visible = ruler.frame.intersection(app.frame)
        let point = app.coordinate(withNormalizedOffset: .zero).withOffset(
            CGVector(dx: visible.minX + visible.width * 0.31, dy: visible.midY)
        )
        let popup = app.descendants(matching: .any)["popup.timeline_marker.memo"].firstMatch
        let memo = app.descendants(matching: .any)["field.timeline_marker.memo"].firstMatch
        let save = app.buttons["button.timeline_marker.memo.save"].firstMatch
        let tag = "HOLD014"

        point.tap()
        XCTAssertTrue(popup.waitForExistence(timeout: 5), "Harness precondition unmet — the tap added no marker")
        XCTAssertTrue(memo.waitForExistence(timeout: 3), "Harness precondition unmet — memo field missing")
        memo.tap()
        memo.typeText(tag)
        save.tap()
        XCTAssertTrue(
            waitForHarnessCondition(timeout: 4) { !popup.exists }.satisfied,
            "Harness precondition unmet — memo save did not close the popup"
        )

        point.press(forDuration: 1.0)
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        if popup.exists {
            attachFailureContext(app, step: "marker-hold")
            XCTFail("Holding the marker opened the memo popup instead of deleting it")
            return
        }

        point.tap()
        XCTAssertTrue(popup.waitForExistence(timeout: 5), "The tap after the hold opened no memo popup")
        let memoText = (memo.value as? String) ?? ""
        let attachment = XCTAttachment(string: "memo_after_hold=\(memoText)")
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertFalse(
            memoText.contains(tag),
            "Holding the marker did not delete it: the same spot still opens memo \"\(memoText)\""
        )
    }

    /// BUG-012: next frame at the end of the timeline stays on the last frame.
    @MainActor
    func testPhysicalNextFrameStopsAtTimelineEnd() throws {
        let app = launchFixture()
        app.setValue(false, forKey: "idleAnimationWaitEnabled")
        waitForEditorReady(app)
        seekGlobalCanvas(app, toNormalizedX: 0.99)
        let next = transportControl(app, "button.video.nextFrame")
        XCTAssertTrue(next.waitForExistence(timeout: 10), "Missing next frame button")
        var pair = try XCTUnwrap(playheadFramePair(app), "Playhead frame label unavailable")
        let remaining = pair.total - pair.current
        XCTAssertLessThan(remaining, 150, "Harness precondition unmet — seek stopped far from the end")
        for _ in 0..<max(remaining, 0) { next.tap() }
        for tap in 0..<5 {
            next.tap()
            pair = try XCTUnwrap(playheadFramePair(app), "Playhead frame label unavailable")
            XCTAssertLessThanOrEqual(pair.current, pair.total, "Passed the end on extra tap \(tap)")
        }
        XCTAssertEqual(pair.current, pair.total, "Never reached the end (seek left \(remaining) frames)")
        let note = XCTAttachment(string: "remaining=\(remaining) end=\(pair.current)/\(pair.total)")
        note.lifetime = .keepAlways
        add(note)
        transportControl(app, "button.video.prevFrame").tap()
        XCTAssertEqual(currentPlayheadFrame(app), pair.total - 1, "Previous frame did not leave the end")
    }

    /// PLHPRB1126 (BUG-006): far seeks while playing. The verdict is the
    /// host log: any `timeline_deferred_playhead_write_reordered` event is a
    /// deferred playhead write that landed after a newer committed one. The
    /// test itself only proves the seeks land and playback keeps running.
    @MainActor
    func testPhysicalFarSeeksWhilePlayingKeepThePlayheadOnTheSeekTarget() throws {
        let app = launchFixture()
        app.setValue(false, forKey: "idleAnimationWaitEnabled")
        waitForEditorReady(app)
        seekGlobalCanvas(app, toNormalizedX: 0.1)
        let play = transportControl(app, "button.video.playPause")
        XCTAssertTrue(play.waitForExistence(timeout: 10), "Missing play button")
        // A canvas seek pauses playback first (`video_playback_paused_for_
        // timeline_interaction`), so each round plays again before seeking:
        // every seek is then a stop plus a far seek in the same turn, the
        // PLHPRB1126 reorder window.
        var landed: [String] = []
        var wrongHalf: [String] = []
        for index in 0..<20 {
            play.tap()
            RunLoop.current.run(until: Date().addingTimeInterval(0.6))
            let target: CGFloat = index.isMultiple(of: 2) ? 0.75 : 0.2
            seekGlobalCanvas(app, toNormalizedX: target)
            let pair = playheadFramePair(app)
            let entry = "\(index):\(target)->\(pair.map { "\($0.current)/\($0.total)" } ?? "nil")"
            landed.append(entry)
            if let pair, (Double(pair.current) < Double(pair.total) * 0.5) != (target < 0.5) {
                wrongHalf.append(entry)
            }
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        XCTAssertTrue(wrongHalf.isEmpty, "Seeks landed on the wrong half: \(wrongHalf)")
        let note = XCTAttachment(string: landed.joined(separator: "\n"))
        note.name = "far-seeks-while-playing"
        note.lifetime = .keepAlways
        add(note)

        // The last seek went to 0.2 of the timeline: the playhead must sit in
        // the first half, not at a stale far frame.
        let final = try XCTUnwrap(playheadFramePair(app), "Playhead frame label unavailable")
        XCTAssertLessThan(
            Double(final.current), Double(final.total) * 0.5,
            "Playhead stayed far from the last seek target (\(final.current)/\(final.total))"
        )
        XCTAssertEqual(app.state, .runningForeground)
    }

    // MARK: - 9. 좌우 빠른 왕복 드래그 (sync-verification lane)

    /// Budget ≤ 70s. Four fast alternating drags (3 direction reversals) on
    /// the trackpad. In-test assertions stay minimal by design (seam responds
    /// after every reversal, app stays foreground, final value settles); the
    /// per-reversal brackets are the payload — the host joins them against
    /// `timeline_drag_surface_frame_sync` lane records.
    @MainActor
    func testPhysicalRapidDirectionReversalDragKeepsLaneSync() throws {
        let app = launchFixture()
        waitForEditorReady(app)
        ensureForwardHeadroom(app)

        let trackpad = trackpadElement(app)
        XCTAssertTrue(
            trackpad.waitForExistence(timeout: 10),
            "Harness precondition unmet — missing trackpad.timeline"
        )
        let positionLabel = waitForPlayheadTimeLabel(app, timeout: 20, step: "reversal-drags")

        // Leftward first (natural scrolling, DEVTRI1129): from frame 0 a
        // rightward first drag clamps and reads as no response (IPDXCU1201).
        let waypoints: [(CGFloat, CGFloat)] = [
            (0.78, 0.22), (0.22, 0.78), (0.78, 0.22), (0.22, 0.78)
        ]
        for (index, (fromX, toX)) in waypoints.enumerated() {
            let step = "reversal-drag-\(index)"
            let beforeLabel = positionLabel.label
            let bracket = TaptionLaneSyncBracket(step: step, startFrame: currentPlayheadFrame(app))
            let start = trackpad.coordinate(withNormalizedOffset: CGVector(dx: fromX, dy: 0.5))
            let end = trackpad.coordinate(withNormalizedOffset: CGVector(dx: toX, dy: 0.5))
            start.press(forDuration: 0.03, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
            let responded = waitForHarnessCondition(timeout: 4) {
                positionLabel.exists && positionLabel.label != beforeLabel
            }
            attachLaneSyncBracket(
                bracket,
                endFrame: currentPlayheadFrame(app),
                extraLines: [
                    "direction=\(fromX < toX ? "rightward" : "leftward")",
                    "label_before=\(beforeLabel) label_after=\(positionLabel.label)"
                ]
            )
            XCTAssertTrue(
                responded.satisfied,
                "\(step): playhead seam did not respond after direction reversal "
                    + "#\(index) (label stuck at \(beforeLabel))"
            )
            XCTAssertEqual(app.state, .runningForeground, "\(step): app left the foreground")
        }

        let settledLabel = positionLabel.label
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        XCTAssertEqual(
            positionLabel.label,
            settledLabel,
            "Playhead did not settle after the reversal burst (settled=\(settledLabel) later=\(positionLabel.label))"
        )
        assertLaneSyncCheckpoint(app, step: "reversal-drags")
    }

    // MARK: - 10. 줌 단계별 드래그 (min / mid / max zoom)

    /// Budget ≤ 90s. Three zoom stages through the product's own controls —
    /// fit (minimum), fit + 3 zoom-in taps (middle), triangle scale
    /// (maximum working zoom) — with one short trackpad drag at each stage;
    /// the seam must move and settle at every stage.
    @MainActor
    func testPhysicalZoomStageDragsKeepFrameSyncAcrossZoomLevels() throws {
        let app = launchFixture()
        waitForEditorReady(app)
        seekGlobalCanvas(app, toNormalizedX: 0.5)
        if let pair = playheadFramePair(app) {
            XCTAssertGreaterThan(pair.current, 300, "Harness precondition unmet — no backward drag headroom")
        }

        let trackpad = trackpadElement(app)
        let fitButton = app.descendants(matching: .any)["button.trackpad.fit_timeline"].firstMatch
        let zoomIn = app.descendants(matching: .any)["button.trackpad.zoom_in"].firstMatch
        XCTAssertTrue(trackpad.waitForExistence(timeout: 10), "Harness precondition unmet — missing trackpad.timeline")
        XCTAssertTrue(fitButton.waitForExistence(timeout: 8), "Harness precondition unmet — missing fit-timeline zoom control")
        XCTAssertTrue(zoomIn.waitForExistence(timeout: 8), "Harness precondition unmet — missing zoom-in control")
        let positionLabel = waitForPlayheadTimeLabel(app, timeout: 20, step: "zoom-stage-drags")

        func applyStage(_ stage: String) {
            let probeState = TaptionTimelineProjectionSeam.state(
                of: TaptionTimelineProjectionSeam.probe(in: app)
            )
            switch stage {
            case "min":
                fitButton.tap()
            case "mid":
                fitButton.tap()
                RunLoop.current.run(until: Date().addingTimeInterval(0.3))
                for _ in 0..<3 { zoomIn.tap() }
            default:
                zoomToTriangleScale(app)
            }
            _ = waitForTimelineProjectionChange(in: app, from: probeState, timeout: 4)
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        }

        for stage in ["min", "mid", "max"] {
            let step = "zoom-\(stage)-drag"
            applyStage(stage)
            let contentWidth = TaptionTimelineProjectionSeam.scalar(
                "content",
                in: TaptionTimelineProjectionSeam.state(of: TaptionTimelineProjectionSeam.probe(in: app))
            )
            let beforeLabel = positionLabel.label
            let bracket = TaptionLaneSyncBracket(step: step, startFrame: currentPlayheadFrame(app))
            let start = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5))
            let end = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.60, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0)
            let moved = waitForHarnessCondition(timeout: 5) {
                positionLabel.exists && positionLabel.label != beforeLabel
            }
            let settledLabel = positionLabel.label
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
            attachLaneSyncBracket(
                bracket,
                endFrame: currentPlayheadFrame(app),
                extraLines: [
                    "zoom_stage=\(stage)",
                    "projected_content_width=\(contentWidth.map { "\($0)" } ?? "n/a")",
                    "label_before=\(beforeLabel) label_settled=\(settledLabel)"
                ]
            )
            XCTAssertTrue(
                moved.satisfied,
                "\(step): trackpad drag did not move the playhead at the \(stage) zoom stage"
            )
            XCTAssertEqual(
                positionLabel.label,
                settledLabel,
                "\(step): playhead did not stay settled after release at the \(stage) zoom stage"
            )
            assertLaneSyncCheckpoint(app, step: step)
        }
    }

    // MARK: - 11. 메인 버튼 위젯 (bottom transport rail, one state change each)

    /// Budget ≤ 4 min. Walks the full `group.video.transport` rail, one
    /// expected state change per control. Owner-name → control mapping (the
    /// current rail publishes nine buttons; two owner names map onto the
    /// scissors' two targets and the ruler's red marker, wired exactly as the
    /// product ships them):
    ///   되감기/빨리감기      -> button.video.prevFrame / nextFrame (exact ±1 frame)
    ///   이전컷/다음컷        -> button.video.prevCut / nextCut (jump across the created cut)
    ///   컷                  -> button.video.slice (clip target; boundary appears)
    ///   다이아몬드추가       -> button.video.slice (subtitle target; split popup path)
    ///   재생·정지            -> button.video.playPause (time label advances, then stops)
    ///   빨간마커             -> ruler marker (gesture.timeline_markers tap -> memo popup)
    ///   I(타이밍정렬)        -> button.video.tabTiming (nearest boundary aligns to playhead)
    ///   (rail also ships the eraser menu + pencil; both are asserted present,
    ///    the eraser menu is opened and dismissed without deleting)
    @MainActor
    func testPhysicalTransportRailButtonsEachProduceExpectedStateChange() throws {
        let app = launchFixture(
            extraEnvironment: ["AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0"]
        )
        waitForEditorReady(app)
        ensureForwardHeadroom(app)

        // Rail integrity: every shipped control present.
        for identifier in [
            "button.video.prevCut", "button.video.prevFrame", "button.video.slice",
            "button.video.erase", "button.video.playPause", "button.video.editSubtitle",
            "button.video.tabTiming", "button.video.nextFrame", "button.video.nextCut"
        ] {
            XCTAssertTrue(
                transportControl(app, identifier).waitForExistence(timeout: 8),
                "Transport rail is missing \(identifier)"
            )
        }

        // --- 되감기/빨리감기: exact single-frame stepping ---
        seekGlobalCanvas(app, toNormalizedX: 0.4)
        let nextFrame = transportControl(app, "button.video.nextFrame")
        let prevFrame = transportControl(app, "button.video.prevFrame")
        guard let stepBase = currentPlayheadFrame(app) else {
            XCTFail("Harness precondition unmet — unreadable frame before frame stepping")
            return
        }
        nextFrame.tap()
        let steppedForward = waitForHarnessCondition(timeout: 3) {
            self.currentPlayheadFrame(app) == stepBase + 1
        }
        XCTAssertTrue(
            steppedForward.satisfied,
            "nextFrame did not advance exactly one frame (base=\(stepBase) now=\(currentPlayheadFrame(app) ?? -1))"
        )
        prevFrame.tap()
        let steppedBack = waitForHarnessCondition(timeout: 3) {
            self.currentPlayheadFrame(app) == stepBase
        }
        XCTAssertTrue(
            steppedBack.satisfied,
            "prevFrame did not step exactly one frame back (expected \(stepBase), now=\(currentPlayheadFrame(app) ?? -1))"
        )
        assertLaneSyncCheckpoint(app, step: "rail-frame-step")

        // --- 컷: clip cut creates a boundary (also stages the cut jump target) ---
        let (cutDeleteControl, cutFrame) = performClipCut(app)
        XCTAssertTrue(
            cutDeleteControl.exists,
            "Scissors (clip target) did not surface the seam boundary control"
        )
        assertLaneSyncCheckpoint(app, step: "rail-clip-cut")

        // --- 이전컷/다음컷: jump across the just-created cut ---
        let prevCut = transportControl(app, "button.video.prevCut")
        let nextCut = transportControl(app, "button.video.nextCut")
        let jumpBracket = TaptionLaneSyncBracket(step: "rail-cut-jumps", startFrame: cutFrame)
        prevCut.tap()
        let jumpedBack = waitForHarnessCondition(timeout: 4) {
            (self.currentPlayheadFrame(app) ?? cutFrame) < cutFrame
        }
        XCTAssertTrue(
            jumpedBack.satisfied,
            "prevCut did not jump behind the cut at frame \(cutFrame) (now=\(currentPlayheadFrame(app) ?? -1))"
        )
        nextCut.tap()
        let jumpedToCut = waitForHarnessCondition(timeout: 4) {
            guard let frame = self.currentPlayheadFrame(app) else { return false }
            return abs(frame - cutFrame) <= 2
        }
        attachLaneSyncBracket(
            jumpBracket,
            endFrame: currentPlayheadFrame(app),
            extraLines: ["cut_frame=\(cutFrame)"]
        )
        XCTAssertTrue(
            jumpedToCut.satisfied,
            "nextCut did not land on the cut boundary at frame \(cutFrame) (now=\(currentPlayheadFrame(app) ?? -1))"
        )
        assertLaneSyncCheckpoint(app, step: "rail-cut-jumps")

        // --- 재생·정지: time label advances, second tap stops it ---
        ensureForwardHeadroom(app)
        let playPause = transportControl(app, "button.video.playPause")
        let positionLabel = waitForPlayheadTimeLabel(app, timeout: 20, step: "rail-play-pause")
        let playBracket = TaptionLaneSyncBracket(
            step: "rail-play-pause",
            startFrame: currentPlayheadFrame(app)
        )
        let beforePlay = positionLabel.label
        playPause.tap()
        let advanced = waitForHarnessCondition(timeout: 6) {
            positionLabel.exists && positionLabel.label != beforePlay
        }
        playPause.tap()
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        let pausedLabel = positionLabel.label
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        attachLaneSyncBracket(
            playBracket,
            endFrame: currentPlayheadFrame(app),
            extraLines: ["label_before=\(beforePlay) label_paused=\(pausedLabel)"]
        )
        XCTAssertTrue(
            advanced.satisfied,
            "playPause did not advance the visible time label (stuck at \(beforePlay))"
        )
        XCTAssertEqual(
            positionLabel.label,
            pausedLabel,
            "Second playPause tap did not stop playback (label kept moving past \(pausedLabel))"
        )
        assertLaneSyncCheckpoint(app, step: "rail-play-pause")

        // --- I (타이밍정렬): nearest boundary aligns to the playhead ---
        // XCUITest waits a minute before the pause tap, so playback can reach
        // the end of the medium (basic11).
        ensureForwardHeadroom(app, minimumRemaining: 3600)
        movePlayheadAndSelectSecondRow(app)
        zoomToTriangleScale(app)
        for _ in 0..<4 { nextFrame.tap() }
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        let endHandleBefore = boundaryHandle(app, edge: "end")
        let startHandleBefore = boundaryHandle(app, edge: "start")
        let endXBefore = endHandleBefore.exists ? endHandleBefore.frame.midX : .nan
        let startXBefore = startHandleBefore.exists ? startHandleBefore.frame.midX : .nan
        XCTAssertTrue(
            endXBefore.isFinite || startXBefore.isFinite,
            "Harness precondition unmet — no boundary handle visible before the I (align) tap"
        )
        let tabTiming = transportControl(app, "button.video.tabTiming")
        let alignBracket = TaptionLaneSyncBracket(
            step: "rail-align-timing",
            startFrame: currentPlayheadFrame(app)
        )
        tabTiming.tap()
        let boundaryMoved = waitForHarnessCondition(timeout: 5) {
            let endNow = self.boundaryHandle(app, edge: "end")
            let startNow = self.boundaryHandle(app, edge: "start")
            let endMoved = endNow.exists && endXBefore.isFinite
                && abs(endNow.frame.midX - endXBefore) > 2
            let startMoved = startNow.exists && startXBefore.isFinite
                && abs(startNow.frame.midX - startXBefore) > 2
            return endMoved || startMoved
        }
        attachLaneSyncBracket(
            alignBracket,
            endFrame: currentPlayheadFrame(app),
            extraLines: [
                "join_extra=subtitle_boundary_adjusted",
                "end_x_before=\(endXBefore) start_x_before=\(startXBefore)"
            ]
        )
        if !boundaryMoved.satisfied {
            attachFailureContext(app, step: "rail-align-timing")
        }
        XCTAssertTrue(
            boundaryMoved.satisfied,
            "I (tab timing) did not move the nearest subtitle boundary onto the playhead"
        )
        assertLaneSyncCheckpoint(app, step: "rail-align-timing")

        // --- 다이아몬드추가: scissors subtitle target opens the split popup
        //     (adding a diamond boundary); cancel keeps the fixture intact ---
        let slice = transportControl(app, "button.video.slice")
        let splitPopup = app.descendants(matching: .any)["popup.subtitle_split"].firstMatch
        _ = waitForHarnessCondition(timeout: 4) { slice.isEnabled }
        slice.press(forDuration: 0.8) // toggle from the clip target used above
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        slice.tap()
        let splitPathLive = splitPopup.waitForExistence(timeout: 4)
        XCTAssertTrue(
            splitPathLive,
            "Scissors (subtitle target) did not open the diamond-adding split popup"
        )
        let splitCancel = app.buttons["button.subtitle_split.cancel"].firstMatch
        if splitCancel.exists { splitCancel.tap() }
        _ = waitForHarnessCondition(timeout: 3) { !splitPopup.exists }
        assertLaneSyncCheckpoint(app, step: "rail-diamond-add-path")

        // --- 빨간마커: single ruler tap creates a marker and opens its memo ---
        let markerSurface = app.descendants(matching: .any)["gesture.timeline_markers"].firstMatch
        XCTAssertTrue(
            markerSurface.waitForExistence(timeout: 6),
            "Harness precondition unmet — missing gesture.timeline_markers ruler surface"
        )
        let markerPopup = app.descendants(matching: .any)["popup.timeline_marker.memo"].firstMatch
        let markerBracket = TaptionLaneSyncBracket(
            step: "rail-red-marker",
            startFrame: currentPlayheadFrame(app)
        )
        // The surface is wider than the screen when zoomed in, so a fraction of
        // its own width can land off screen (basic12). Aim by screen position.
        let visibleMarkers = markerSurface.frame.intersection(app.frame)
        app.coordinate(withNormalizedOffset: .zero).withOffset(
            CGVector(
                dx: visibleMarkers.minX + visibleMarkers.width * 0.31,
                dy: visibleMarkers.midY
            )
        ).tap()
        let markerPopupShown = markerPopup.waitForExistence(timeout: 4)
        XCTAssertTrue(
            markerPopupShown,
            "Ruler tap did not create/edit a red marker (memo popup absent)"
        )
        let markerSave = app.buttons["button.timeline_marker.memo.save"].firstMatch
        XCTAssertTrue(markerSave.waitForExistence(timeout: 3), "Marker memo popup lacks its save button")
        markerSave.tap()
        let markerCommitted = waitForHarnessCondition(timeout: 3) { !markerPopup.exists }
        attachLaneSyncBracket(
            markerBracket,
            endFrame: currentPlayheadFrame(app),
            extraLines: ["join_extra=timeline_marker_memo_updated"]
        )
        XCTAssertTrue(markerCommitted.satisfied, "Marker memo save did not dismiss the popup")
        assertLaneSyncCheckpoint(app, step: "rail-red-marker")

        // --- Eraser (rail completeness): a hold switches clip/subtitle and
        //     deletes nothing; the icon is the only visible sign of the target ---
        let erase = transportControl(app, "button.video.erase")
        let eraseIconBefore = erase.screenshot().pngRepresentation
        let cueCountBefore = subtitleRowCount(app)
        erase.press(forDuration: 0.8)
        let eraseTargetSwitched = waitForHarnessCondition(timeout: 3) {
            erase.screenshot().pngRepresentation != eraseIconBefore
        }
        XCTAssertTrue(eraseTargetSwitched.satisfied, "Holding the eraser did not switch its target icon")
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        XCTAssertNotEqual(
            erase.screenshot().pngRepresentation,
            eraseIconBefore,
            "The eraser icon only flashed; its target did not stay switched"
        )
        // Switch back so the fixture keeps its target.
        erase.press(forDuration: 0.8)
        let eraseTargetRestored = waitForHarnessCondition(timeout: 4) {
            erase.screenshot().pngRepresentation == eraseIconBefore
        }
        XCTAssertTrue(eraseTargetRestored.satisfied, "A second hold did not restore the eraser target")
        XCTAssertEqual(subtitleRowCount(app), cueCountBefore, "Holding the eraser deleted a subtitle")
        assertLaneSyncCheckpoint(app, step: "rail-erase-target")

        attachFailureContext(app, step: "rail-final-state")
    }

    /// The second touch of a one-finger double tap may be held and dragged to
    /// run fast shuttle search. Once shuttle engages, release must not also run
    /// transport I.
    @MainActor
    func testTouchWidgetHeldDoubleTapRunsFastSearch() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip(
            "Simulator reads the per-run log; physical finger behavior is a separate device gate"
        )
        #else
        let diagnosticsRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Reports/Automation/GEST14A002", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: diagnosticsRoot,
            withIntermediateDirectories: true
        )
        let logURL = diagnosticsRoot.appendingPathComponent("latest.jsonl")
        let inputLogURL = diagnosticsRoot.appendingPathComponent("input.jsonl")
        let app = launchFixture(
            extraEnvironment: [
                "AISS_PRELOAD_VIDEO_PATH": repositoryFixturePath("no_audio_fallback_8s.mp4"),
                "AISS_PRELOAD_SRT_PATH": repositoryFixturePath("no_audio_fallback_8s.srt"),
                "TAPTION_XCUI_TRACKPAD_DOUBLE_TAP_INTERVAL": "0.60",
                "AISS_AUTOMATION_LOG_PATH": logURL.path,
                "AISS_INTERACTION_LOG_PATH": inputLogURL.path
            ]
        )
        waitForEditorReady(app)

        func interactionRows() -> [Substring] {
            guard let text = try? String(contentsOf: inputLogURL, encoding: .utf8) else {
                return []
            }
            return text.split(separator: "\n")
        }
        func automationRows() -> [Substring] {
            guard let text = try? String(contentsOf: logURL, encoding: .utf8) else {
                return []
            }
            return text.split(separator: "\n")
        }
        let baselineRowCount = interactionRows().count

        let playheadFrameBefore = try XCTUnwrap(
            currentPlayheadFrame(app),
            "Harness precondition unmet — playhead frame missing"
        )

        let trackpad = app.descendants(matching: .any)["trackpad.timeline"].firstMatch
        XCTAssertTrue(
            trackpad.waitForExistence(timeout: 8),
            "Harness precondition unmet — trackpad.timeline missing"
        )
        let start = trackpad.coordinate(
            withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)
        )
        // This runtime reports the short first contact as `touchesCancelled`,
        // matching the physical-device failure. Shipping code must preserve it
        // as a candidate only, then keep the second contact down long enough for
        // the fast-search display clock to publish before release.
        func performFastSearch(toward normalizedX: CGFloat) {
            let finish = trackpad.coordinate(
                withNormalizedOffset: CGVector(dx: normalizedX, dy: 0.5)
            )
            start.press(forDuration: 0.08)
            start.press(
                forDuration: 0.08,
                thenDragTo: finish,
                withVelocity: .slow,
                thenHoldForDuration: 0.20
            )
        }

        performFastSearch(toward: 0.90)

        var playheadMoved = waitForHarnessCondition(timeout: 2) {
            guard let currentFrame = self.currentPlayheadFrame(app) else {
                return false
            }
            return currentFrame != playheadFrameBefore
        }
        // Direction inversion is a persisted owner setting and defaults to
        // true. At frame zero, one physical direction therefore clamps at the
        // boundary. Exercise the opposite direction instead of changing the
        // user's setting merely to make the automation fixture move.
        if !playheadMoved.satisfied {
            performFastSearch(toward: 0.10)
            playheadMoved = waitForHarnessCondition(timeout: 5) {
                guard let currentFrame = self.currentPlayheadFrame(app) else {
                    return false
                }
                return currentFrame != playheadFrameBefore
            }
        }
        if !playheadMoved.satisfied {
            attachFailureContext(app, step: "touch-widget-held-double-tap-fast-search")
        }
        XCTAssertTrue(
            playheadMoved.satisfied,
            "Held one-finger double tap did not move the playhead through fast search"
        )
        let fastSearchLogged = waitForHarnessCondition(timeout: 5) {
            Array(interactionRows().dropFirst(baselineRowCount)).contains {
                $0.contains("\"event\":\"input_touch_trackpad_mode\"")
                    && $0.contains("\"mode\":\"fast_search\"")
            }
        }
        XCTAssertTrue(
            fastSearchLogged.satisfied,
            "Held double tap moved without recording the fast-search owner"
        )
        let postInteractionRows = Array(interactionRows().dropFirst(baselineRowCount))
        XCTAssertFalse(
            postInteractionRows.contains {
                $0.contains("\"action\":\"trackpad_one_finger_tab_timing\"")
            },
            "Fast-search release also ran transport I"
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["popup.playhead_knob_action"].firstMatch.exists,
            "One-finger touch-widget double tap must not reopen the former marker popup route"
        )

        // The boundary fallback above may have needed a second held pair,
        // which now intentionally toggles fast mode back off. Normalize to an
        // engaged fast selection before proving that one more identical
        // gesture restores ordinary x1 panning.
        let fastSearchEngagementCount = Array(
            interactionRows().dropFirst(baselineRowCount)
        ).filter {
            $0.contains("\"event\":\"input_touch_trackpad_mode\"")
                && $0.contains("\"mode\":\"fast_search\"")
        }.count
        if fastSearchEngagementCount.isMultiple(of: 2) {
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
            performFastSearch(toward: 0.90)
            let normalized = waitForHarnessCondition(timeout: 5) {
                Array(interactionRows().dropFirst(baselineRowCount)).filter {
                    $0.contains("\"event\":\"input_touch_trackpad_mode\"")
                        && $0.contains("\"mode\":\"fast_search\"")
                }.count > fastSearchEngagementCount
            }
            XCTAssertTrue(
                normalized.satisfied,
                "Could not normalize the held-double-tap test to fast mode"
            )
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        let exitBaselineRowCount = automationRows().count
        performFastSearch(toward: 0.10)
        let fastModeExited = waitForHarnessCondition(timeout: 5) {
            Array(automationRows().dropFirst(exitBaselineRowCount)).contains {
                $0.contains("\"event\":\"trackpad_gesture_route_resolved\"")
                    && $0.contains("\"gesture\":\"fast_search_mode_exit\"")
            }
        }
        XCTAssertTrue(
            fastModeExited.satisfied,
            "Repeated held one-finger double tap did not restore x1 mode"
        )

        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        let normalPanBaselineRowCount = automationRows().count
        start.press(
            forDuration: 0.05,
            thenDragTo: trackpad.coordinate(
                withNormalizedOffset: CGVector(dx: 0.70, dy: 0.5)
            ),
            withVelocity: .slow,
            thenHoldForDuration: 0
        )
        let normalPanRestored = waitForHarnessCondition(timeout: 5) {
            Array(automationRows().dropFirst(normalPanBaselineRowCount)).contains {
                $0.contains("\"event\":\"trackpad_gesture_route_resolved\"")
                    && $0.contains("\"gesture\":\"pan\"")
            }
        }
        let normalPanRows = Array(
            automationRows().dropFirst(normalPanBaselineRowCount)
        )
        XCTAssertTrue(
            normalPanRestored.satisfied,
            "A drag after fast-mode exit did not use ordinary x1 panning"
        )
        XCTAssertFalse(
            normalPanRows.contains {
                $0.contains("\"event\":\"trackpad_gesture_route_resolved\"")
                    && $0.contains("\"gesture\":\"shuttle\"")
            },
            "A drag after fast-mode exit still used persistent fast search"
        )
        #endif
    }

    /// A completed one-finger double tap must run the exact terminal transport-I
    /// route. Its cancelled first contact remains candidate-only and therefore
    /// cannot emit a single-tap action by itself.
    @MainActor
    func testTouchWidgetCompletedDoubleTapRunsTransportI() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip(
            "Simulator reads the per-run log; physical finger behavior is a separate device gate"
        )
        #else
        let diagnosticsRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Reports/Automation/GEST14A002", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: diagnosticsRoot,
            withIntermediateDirectories: true
        )
        let logURL = diagnosticsRoot.appendingPathComponent("latest.jsonl")
        let inputLogURL = diagnosticsRoot.appendingPathComponent("input.jsonl")
        let app = launchFixture(
            extraEnvironment: [
                "AISS_PRELOAD_VIDEO_PATH": repositoryFixturePath("no_audio_fallback_8s.mp4"),
                "AISS_PRELOAD_SRT_PATH": repositoryFixturePath("no_audio_fallback_8s.srt"),
                "TAPTION_XCUI_TRACKPAD_DOUBLE_TAP_INTERVAL": "0.60",
                "AISS_AUTOMATION_LOG_PATH": logURL.path,
                "AISS_INTERACTION_LOG_PATH": inputLogURL.path
            ]
        )
        waitForEditorReady(app)
        movePlayheadAndSelectSecondRow(app)
        zoomToTriangleScale(app)
        let nextFrame = transportControl(app, "button.video.nextFrame")
        for _ in 0..<4 { nextFrame.tap() }
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))

        let endHandleBefore = boundaryHandle(app, edge: "end")
        let startHandleBefore = boundaryHandle(app, edge: "start")
        let endXBefore = endHandleBefore.exists ? endHandleBefore.frame.midX : .nan
        let startXBefore = startHandleBefore.exists ? startHandleBefore.frame.midX : .nan
        XCTAssertTrue(
            endXBefore.isFinite || startXBefore.isFinite,
            "Harness precondition unmet — no boundary handle visible before trackpad I"
        )

        func interactionRows() -> [Substring] {
            guard let text = try? String(contentsOf: inputLogURL, encoding: .utf8) else {
                return []
            }
            return text.split(separator: "\n")
        }
        let baselineRowCount = interactionRows().count
        let trackpad = app.descendants(matching: .any)["trackpad.timeline"].firstMatch
        XCTAssertTrue(
            trackpad.waitForExistence(timeout: 8),
            "Harness precondition unmet — trackpad.timeline missing"
        )
        let point = trackpad.coordinate(
            withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)
        )
        // XCUITest cancels each contact when separate coordinate commands are
        // composed, so use its native pair to exercise UIKit's completed-tap
        // recognizer. The held-fast test above independently proves that a
        // cancelled first contact remains a candidate for the second touch.
        point.doubleTap()

        let routed = waitForHarnessCondition(timeout: 5) {
            Array(interactionRows().dropFirst(baselineRowCount)).contains {
                $0.contains("\"action\":\"trackpad_one_finger_tab_timing\"")
                    && $0.contains("\"source\":\"trackpad_one_finger_double_tap\"")
                    && $0.contains("\"touch_window_kind\":\"one_finger_double_tap\"")
                    && $0.contains("\"activation_policy\":\"gesture_terminal\"")
            }
        }
        XCTAssertTrue(
            routed.satisfied,
            "Completed one-finger double tap did not route to transport I"
        )

        let boundaryMoved = waitForHarnessCondition(timeout: 5) {
            let endNow = self.boundaryHandle(app, edge: "end")
            let startNow = self.boundaryHandle(app, edge: "start")
            return (endNow.exists && endXBefore.isFinite
                    && abs(endNow.frame.midX - endXBefore) > 2)
                || (startNow.exists && startXBefore.isFinite
                    && abs(startNow.frame.midX - startXBefore) > 2)
        }
        XCTAssertTrue(
            boundaryMoved.satisfied,
            "Trackpad completed double tap did not apply the visible I boundary alignment"
        )
        let postInteractionRows = Array(interactionRows().dropFirst(baselineRowCount))
        XCTAssertFalse(
            postInteractionRows.contains {
                $0.contains("\"gesture\":\"single_tap\"")
            },
            "Cancelled first contact escaped its candidate-only contract"
        )
        XCTAssertFalse(
            postInteractionRows.contains {
                $0.contains("\"mode\":\"fast_search\"")
            },
            "Released double tap incorrectly entered held fast search"
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["guide.video.shuttle_speed"].firstMatch.exists,
            "Released transport-I double tap left the fast-search ruler visible"
        )
        #endif
    }

    /// A stationary one-finger hold must publish the precise-scrub route and
    /// its current frame before release. Repeating the same hold exits x0.5,
    /// consumes that contact, and restores the ordinary x1 pan route.
    @MainActor
    func testTouchWidgetStationaryLongPressPublishesPreciseSearch() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip(
            "Simulator reads the app's per-run automation log directly; physical feel is a separate device gate"
        )
        #else
        let diagnosticsRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Reports/Automation/PREC14A001", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: diagnosticsRoot,
            withIntermediateDirectories: true
        )
        let logURL = diagnosticsRoot.appendingPathComponent(
            "latest.jsonl",
            isDirectory: false
        )
        let app = launchFixture(
            extraEnvironment: ["AISS_AUTOMATION_LOG_PATH": logURL.path]
        )
        waitForEditorReady(app)

        let trackpad = app.descendants(matching: .any)["trackpad.timeline"].firstMatch
        XCTAssertTrue(
            trackpad.waitForExistence(timeout: 8),
            "Harness precondition unmet — trackpad.timeline missing"
        )
        func automationRows() -> [Substring] {
            guard let text = try? String(contentsOf: logURL, encoding: .utf8) else {
                return []
            }
            return text.split(separator: "\n")
        }
        let baselineRowCount = automationRows().count
        let touchPoint = trackpad.coordinate(
            withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)
        )
        touchPoint.press(forDuration: 0.30)

        let published = waitForHarnessCondition(timeout: 5) {
            let rows = Array(automationRows().dropFirst(baselineRowCount))
            guard let routeIndex = rows.firstIndex(where: {
                $0.contains("\"event\":\"trackpad_gesture_route_resolved\"")
                    && $0.contains("\"gesture\":\"precise_scrub\"")
            }),
            let scrubIndex = rows.firstIndex(where: {
                $0.contains("\"event\":\"timeline_navigation_scrubbed\"")
            }) else {
                return false
            }
            return routeIndex < scrubIndex
        }
        if !published.satisfied {
            attachFailureContext(
                app,
                step: "touch-widget-stationary-long-press-precise-search"
            )
        }
        XCTAssertTrue(
            published.satisfied,
            "Stationary one-finger long press did not publish precise search before release"
        )

        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        let exitBaselineRowCount = automationRows().count
        touchPoint.press(forDuration: 0.30)
        let exited = waitForHarnessCondition(timeout: 5) {
            Array(automationRows().dropFirst(exitBaselineRowCount)).contains {
                $0.contains("\"event\":\"trackpad_gesture_route_resolved\"")
                    && $0.contains("\"gesture\":\"precise_search_mode_exit\"")
            }
        }
        let exitRows = Array(automationRows().dropFirst(exitBaselineRowCount))
        XCTAssertTrue(
            exited.satisfied,
            "Repeated stationary long press did not exit x0.5 search mode"
        )
        XCTAssertFalse(
            exitRows.contains {
                $0.contains("\"event\":\"trackpad_gesture_route_resolved\"")
                    && $0.contains("\"gesture\":\"precise_scrub\"")
            },
            "The x0.5 exit hold incorrectly began another precise scrub"
        )

        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        let normalPanBaselineRowCount = automationRows().count
        touchPoint.press(
            forDuration: 0.05,
            thenDragTo: touchPoint.withOffset(CGVector(dx: 80, dy: 0)),
            withVelocity: .slow,
            thenHoldForDuration: 0
        )
        let restoredNormalPan = waitForHarnessCondition(timeout: 5) {
            Array(automationRows().dropFirst(normalPanBaselineRowCount)).contains {
                $0.contains("\"event\":\"trackpad_gesture_route_resolved\"")
                    && $0.contains("\"gesture\":\"pan\"")
            }
        }
        XCTAssertTrue(
            restoredNormalPan.satisfied,
            "Touch widget did not restore the x1 normal pan route after exiting x0.5"
        )
        #endif
    }

    /// Owner 682 regression: a vertical drag that starts on the visible video
    /// stage belongs to that stage alone. It must not move the subtitle editor
    /// contents or seek the shared timeline.
    func testPhysicalVideoVerticalPanDoesNotScrollSubtitleEditor() throws {
        let app = launchFixture()
        waitForEditorReady(app)
        let subtitleEditor = app.descendants(matching: .any)[
            "panel.subtitle_editor"
        ].firstMatch
        XCTAssertTrue(
            subtitleEditor.waitForExistence(timeout: 8),
            "Harness precondition unmet — subtitle editor is unavailable"
        )
        let rowQuery = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "row.subtitle_segment.")
        )
        func visibleRowFrames() -> [String: CGRect] {
            var frames: [String: CGRect] = [:]
            for row in rowQuery.allElementsBoundByIndex {
                let frame = row.frame
                guard !frame.isEmpty,
                      frame.intersects(subtitleEditor.frame),
                      frames[row.identifier] == nil
                else {
                    continue
                }
                frames[row.identifier] = frame
            }
            return frames
        }
        let visibleRowOutcome = waitForHarnessCondition(timeout: 10) {
            !visibleRowFrames().isEmpty
        }
        XCTAssertTrue(
            visibleRowOutcome.satisfied,
            "Harness precondition unmet — no visible subtitle row is available"
        )
        let volumeSlider = app.descendants(matching: .any)[
            "slider.video_panel.volume"
        ].firstMatch
        XCTAssertTrue(
            volumeSlider.waitForExistence(timeout: 8),
            "Harness precondition unmet — video volume slider is unavailable"
        )

        // Let initial fixture/layout virtualization settle before establishing
        // the scroll-position baseline.
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        let beforeRows = visibleRowFrames()
        XCTAssertFalse(
            beforeRows.isEmpty,
            "Harness precondition unmet — visible subtitle rows disappeared before the gesture"
        )
        let beforePlayheadFrame = currentPlayheadFrame(app)
        let appFrame = app.frame
        let videoPointX = max(
            appFrame.minX + 24,
            volumeSlider.frame.minX - max(96, appFrame.width * 0.10)
        )
        let verticalTravel = max(80, min(150, volumeSlider.frame.height * 0.65))
        let startY = volumeSlider.frame.midY + verticalTravel * 0.5
        let endY = volumeSlider.frame.midY - verticalTravel * 0.5
        let normalizedX = (videoPointX - appFrame.minX) / max(1, appFrame.width)
        let normalizedStartY = (startY - appFrame.minY) / max(1, appFrame.height)
        let normalizedEndY = (endY - appFrame.minY) / max(1, appFrame.height)
        let start = app.coordinate(
            withNormalizedOffset: CGVector(dx: normalizedX, dy: normalizedStartY)
        )
        let end = app.coordinate(
            withNormalizedOffset: CGVector(dx: normalizedX, dy: normalizedEndY)
        )
        start.press(forDuration: 0.08, thenDragTo: end)
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))

        let immediateRows = visibleRowFrames()
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        let settledRows = visibleRowFrames()
        let afterPlayheadFrame = currentPlayheadFrame(app)
        let immediateCommonIDs = Set(beforeRows.keys).intersection(immediateRows.keys)
        let settledCommonIDs = Set(beforeRows.keys).intersection(settledRows.keys)
        let immediateDeltas = immediateCommonIDs.compactMap { id -> CGFloat? in
            guard let before = beforeRows[id], let after = immediateRows[id] else { return nil }
            return abs(after.minY - before.minY)
        }
        let settledDeltas = settledCommonIDs.compactMap { id -> CGFloat? in
            guard let before = beforeRows[id], let after = settledRows[id] else { return nil }
            return abs(after.minY - before.minY)
        }
        let maximumImmediateDelta = immediateDeltas.max() ?? .infinity
        let maximumSettledDelta = settledDeltas.max() ?? .infinity
        let geometry = XCTAttachment(
            string: [
                "video_drag_x=\(videoPointX)",
                "video_drag_start_y=\(startY)",
                "video_drag_end_y=\(endY)",
                "volume_frame=\(NSCoder.string(for: volumeSlider.frame))",
                "before_row_ids=\(beforeRows.keys.sorted().joined(separator: ","))",
                "immediate_row_ids=\(immediateRows.keys.sorted().joined(separator: ","))",
                "settled_row_ids=\(settledRows.keys.sorted().joined(separator: ","))",
                "immediate_common_count=\(immediateCommonIDs.count)",
                "settled_common_count=\(settledCommonIDs.count)",
                "maximum_immediate_delta_y=\(maximumImmediateDelta)",
                "maximum_settled_delta_y=\(maximumSettledDelta)",
                "playhead_before=\(beforePlayheadFrame.map(String.init) ?? "unreadable")",
                "playhead_after=\(afterPlayheadFrame.map(String.init) ?? "unreadable")",
            ].joined(separator: "\n")
        )
        geometry.name = "video-vertical-pan-exclusivity"
        geometry.lifetime = .keepAlways
        add(geometry)

        XCTAssertFalse(
            immediateCommonIDs.isEmpty,
            "Video vertical pan replaced every visible subtitle row"
        )
        XCTAssertFalse(
            settledCommonIDs.isEmpty,
            "Video vertical pan left no common visible subtitle row after settling"
        )
        XCTAssertLessThanOrEqual(
            maximumImmediateDelta,
            1.0,
            "Video vertical pan moved the subtitle editor during the gesture"
        )
        XCTAssertLessThanOrEqual(
            maximumSettledDelta,
            1.0,
            "Video vertical pan left the subtitle editor at a different offset"
        )
        XCTAssertEqual(
            afterPlayheadFrame,
            beforePlayheadFrame,
            "Video vertical pan changed the shared timeline frame"
        )

        // The guard is scoped to touches that start in the video stage. Prove
        // the subtitle panel's own vertical drag remains live after the video
        // recognizer resets and restores the competing scroll surfaces.
        let panelFrame = subtitleEditor.frame
        let panelX = panelFrame.midX
        let panelStartY = panelFrame.maxY - max(80, panelFrame.height * 0.20)
        let panelEndY = panelFrame.minY + max(80, panelFrame.height * 0.20)
        let panelStart = app.coordinate(
            withNormalizedOffset: CGVector(
                dx: (panelX - appFrame.minX) / max(1, appFrame.width),
                dy: (panelStartY - appFrame.minY) / max(1, appFrame.height)
            )
        )
        let panelEnd = app.coordinate(
            withNormalizedOffset: CGVector(
                dx: (panelX - appFrame.minX) / max(1, appFrame.width),
                dy: (panelEndY - appFrame.minY) / max(1, appFrame.height)
            )
        )
        panelStart.press(forDuration: 0.08, thenDragTo: panelEnd)
        let subtitleScrollOutcome = waitForHarnessCondition(timeout: 3) {
            let rows = visibleRowFrames()
            let commonIDs = Set(settledRows.keys).intersection(rows.keys)
            if commonIDs.count != settledRows.count {
                return true
            }
            return commonIDs.contains { id in
                guard let before = settledRows[id], let after = rows[id] else {
                    return true
                }
                return abs(after.minY - before.minY) > 1
            }
        }
        let panelGeometry = XCTAttachment(
            string: [
                "subtitle_drag_x=\(panelX)",
                "subtitle_drag_start_y=\(panelStartY)",
                "subtitle_drag_end_y=\(panelEndY)",
                "subtitle_scroll_satisfied=\(subtitleScrollOutcome.satisfied)",
                "subtitle_scroll_waited_seconds=\(subtitleScrollOutcome.waitedSeconds)",
            ].joined(separator: "\n")
        )
        panelGeometry.name = "subtitle-panel-scroll-preserved"
        panelGeometry.lifetime = .keepAlways
        add(panelGeometry)
        XCTAssertTrue(
            subtitleScrollOutcome.satisfied,
            "Video drag ownership left the subtitle editor unable to scroll"
        )
    }
}
