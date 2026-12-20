import XCTest

/// LANE A (real-touch) — OWNER PAIN #1: playback freeze (KPD-211).
///
/// A function-level assertion can prove the playback clock model ticks, but it
/// cannot see whether the LIVE UI actually moves and stays responsive on a real
/// device. This test taps the real Play control, then samples the on-screen
/// playhead FRAME (the `label.video.frame` accessibility label, which renders
/// "F <currentFrame> / <totalFrames>" and advances every playback tick) over
/// ~2.4s to prove the playhead ADVANCES — catching a freeze where the video
/// clock is stuck while the app claims to be playing. It also taps the transport
/// play/pause control mid-session and asserts its state toggles, proving the UI
/// is not frozen (the second half of the KPD-211 complaint). The sampled series
/// is emitted as a `playhead_motion_series` diagnostics JSONL row for
/// ios/Scripts/analyze_playhead_motion.py to consume, and screenshots are
/// attached for visual proof.
///
/// Seam note: this consumes the ALREADY-EXISTING `label.video.frame` a11y label
/// (ios/Taption/UI/Release/VideoPlayerPanelOverlays.swift) — no app-side debug
/// seam was added, so there is zero release-build impact and the KPD-211 spine
/// render path is untouched.
final class PlaybackMotionUITests: XCTestCase {
    private var localVideoPath: String {
        ProcessInfo.processInfo.environment["TAPTION_UI_TEST_BENCH_VIDEO"]
            ?? repositoryPerformanceFixturePath("taption-perf-30m.mp4")
    }
    private var localSrtPath: String {
        ProcessInfo.processInfo.environment["TAPTION_UI_TEST_BENCH_SRT"]
            ?? repositoryPerformanceFixturePath("taption-perf-30m.srt")
    }
    private func repositoryPerformanceFixturePath(_ name: String) -> String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Reports/Fixtures/Performance/\(name)")
            .path
    }
    private var motionSeriesPath: String {
        ProcessInfo.processInfo.environment["AISS_PLAYHEAD_MOTION_SERIES_PATH"]
            ?? (NSTemporaryDirectory() as NSString).appendingPathComponent("playhead_motion_series.jsonl")
    }

    private let sampleCount = 12
    private let sampleIntervalSeconds: TimeInterval = 0.2

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    @MainActor
    func testHelpNatureWholeEditorPlayback() throws {
        guard ProcessInfo.processInfo.environment["TAPTION_UI_TEST_BENCH_VIDEO"] != nil,
              ProcessInfo.processInfo.environment["TAPTION_UI_TEST_BENCH_SRT"] != nil else {
            throw XCTSkip("Provide the licensed Help video and authored subtitle fixture.")
        }
        XCUIDevice.shared.orientation = .portrait
        let app = launchFixture(interfaceSettingsJSON: #"{"accentTheme":"blue","whiteModeEnabled":false}"#,
            language: ProcessInfo.processInfo.environment["TAPTION_HELP_CAPTURE_LANGUAGE"] ?? "en",
            locale: ProcessInfo.processInfo.environment["TAPTION_HELP_CAPTURE_LOCALE"] ?? "en_US")
        XCTAssertTrue(app.descendants(matching: .any)["panel.global_canvas"].firstMatch.waitForExistence(timeout: 20))
        let frames = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "F [0-9]+ / [0-9]+")).firstMatch
        XCTAssertTrue(frames.waitForExistence(timeout: 10))
        let initialFrame = try XCTUnwrap(parseFrame(frames.label))
        attach(XCUIScreen.main.screenshot(), named: "help-nature-editor-before")
        app.descendants(matching: .any)["button.video.playPause"].firstMatch.tap()
        RunLoop.current.run(until: Date().addingTimeInterval(10))
        let finalFrame = try XCTUnwrap(parseFrame(frames.label))
        XCTAssertGreaterThan(finalFrame, initialFrame + 200)
        attach(XCUIScreen.main.screenshot(), named: "help-nature-editor-after")
    }

    @MainActor
    func testPlaybackPlayheadAdvancesAndUIResponsive() throws {
        let app = launchFixture()

        // DEX-203: `screen.editor` is a `.contain` container that does not
        // reliably surface as a queryable element; its child `panel.global_canvas`
        // does, so use it as the editor-ready seam.
        let editorReady = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(editorReady.waitForExistence(timeout: 15), "Editor not ready: panel.global_canvas missing")

        // Live playhead-frame seam: current compact layouts expose the
        // "F <currentFrame> / <totalFrames>" child inside the identified
        // time/frame widget, while older layouts expose label.video.frame.
        let identifiedFrameLabel = app.descendants(matching: .any)["label.video.frame"].firstMatch
        let compactFrameLabel = app.staticTexts.matching(
            NSPredicate(format: "label MATCHES %@", "F [0-9]+ / [0-9]+")
        ).firstMatch
        let frameLabel: XCUIElement
        if identifiedFrameLabel.waitForExistence(timeout: 2) {
            frameLabel = identifiedFrameLabel
        } else {
            frameLabel = compactFrameLabel
        }
        XCTAssertTrue(frameLabel.waitForExistence(timeout: 8), "Missing current frame playhead seam")

        let timelineProjection = app.descendants(matching: .any)[
            "diagnostic.timeline_projection.waveform_panel"
        ].firstMatch
        XCTAssertTrue(
            timelineProjection.waitForExistence(timeout: 8),
            "Missing waveform timeline projection seam"
        )

        let playButton = app.descendants(matching: .any)["button.video.playPause"].firstMatch
        XCTAssertTrue(playButton.waitForExistence(timeout: 5), "Missing play button")

        let beforeScreenshot = XCUIScreen.main.screenshot()
        attach(beforeScreenshot, named: "playback-motion-before-play")

        // Continuous display-link animations can keep XCTest waiting for 60 s
        // after the tap. Only this test instance should skip animation waits.
        app.setValue(false, forKey: "idleAnimationWaitEnabled")
        let tapTime = ProcessInfo.processInfo.systemUptime
        playButton.tap()
        let tapSeconds = ProcessInfo.processInfo.systemUptime - tapTime
        guard tapSeconds < 5 else {
            XCTFail("Playback sampling missed the start: tap blocked for \(tapSeconds)s")
            return
        }

        // Sample the live playhead frame over time to build the motion series.
        var samples: [(t: TimeInterval, frame: Int)] = []
        var projectionSamples: [(offsetX: Double, playheadX: Double, frameCurrentX: Double)] = []
        let startUptime = ProcessInfo.processInfo.systemUptime
        for _ in 0..<sampleCount {
            RunLoop.current.run(until: Date().addingTimeInterval(sampleIntervalSeconds))
            let t = ProcessInfo.processInfo.systemUptime - startUptime
            if let frame = parseFrame(frameLabel.label) {
                samples.append((t: t, frame: frame))
            }
            if let offsetX = projectionValue("offset", in: timelineProjection.label),
               let playheadX = projectionValue("playhead", in: timelineProjection.label),
               let frameCurrentX = projectionValue("frameCurrent", in: timelineProjection.label) {
                projectionSamples.append(
                    (offsetX: offsetX, playheadX: playheadX, frameCurrentX: frameCurrentX)
                )
            }
        }

        XCTAssertGreaterThanOrEqual(
            samples.count,
            sampleCount - 2,
            "Too few playhead frame samples captured; the frame seam may not be updating"
        )

        print("PLAYBACK_SAMPLES tap=\(tapSeconds) frames=\(samples.map { $0.frame }) times=\(samples.map { $0.t })")
        // Monotonic (non-decreasing) — the playhead must never jump backward.
        for index in 1..<samples.count {
            XCTAssertGreaterThanOrEqual(
                samples[index].frame,
                samples[index - 1].frame,
                "Playhead frame went backward: \(samples.map { $0.frame })"
            )
        }

        // Overall advance — catches the KPD-211 freeze (frame stuck while playing).
        if let first = samples.first, let last = samples.last {
            XCTAssertGreaterThan(
                last.frame,
                first.frame,
                "Playhead did not advance during playback (frozen): \(samples.map { $0.frame })"
            )
        } else {
            XCTFail("No playhead frame samples captured")
        }

        XCTAssertGreaterThanOrEqual(
            projectionSamples.count,
            sampleCount - 2,
            "Too few timeline projection samples captured"
        )
        if let firstProjection = projectionSamples.first,
           let lastProjection = projectionSamples.last {
            XCTAssertLessThan(
                lastProjection.offsetX,
                firstProjection.offsetX - 1,
                "Timeline content did not flow left during forward playback: \(projectionSamples)"
            )
            for projection in projectionSamples {
                XCTAssertEqual(
                    projection.playheadX,
                    firstProjection.playheadX,
                    accuracy: 0.5,
                    "Green playhead X moved instead of remaining fixed: \(projectionSamples)"
                )
                XCTAssertEqual(
                    projection.frameCurrentX,
                    projection.playheadX,
                    accuracy: 0.5,
                    "Current clip/subtitle projection detached from the fixed playhead: \(projectionSamples)"
                )
            }
        } else {
            XCTFail("No timeline projection samples captured")
        }

        // Responsiveness proof: while playing the transport control reads the
        // pause glyph "||" (or "Pause"). Tapping it must flip to the play glyph
        // "▶" (or "Play") — proving the UI is live, not frozen. If the app were
        // frozen the tap would not register.
        XCTAssertTrue(
            waitForLabel(playButton, equalsAny: ["||", "Pause"], timeout: 3),
            "Play/pause control did not read the playing (pause) state during playback (label=\(playButton.label))"
        )
        playButton.tap()
        XCTAssertTrue(
            waitForLabel(playButton, equalsAny: ["▶", "▶︎", "Play"], timeout: 3),
            "Play/pause control did not toggle to the paused (play) state after mid-playback tap (label=\(playButton.label))"
        )

        let afterScreenshot = XCUIScreen.main.screenshot()
        attach(afterScreenshot, named: "playback-motion-after-samples")

        try writeMotionSeries(samples)
    }

    /// Physical-device latency contract for the owner's exact long-form
    /// project. Always leaves the current editor, reopens How-to-Filter from
    /// Recent, drags as soon as the shell exists, then requests playback. The
    /// observation attachment gives the same tap-origin metrics to baseline and
    /// candidate runs; screenshots keep video/subtitle visibility as a separate
    /// visual gate.
    @MainActor
    func testHowToFilterProjectOpenIsImmediatelyInteractive() throws {
        let app = launchDeviceProject()
        let filename = app.descendants(matching: .any)["label.video.filename"].firstMatch
        if filename.waitForExistence(timeout: 8) {
            let exit = app.descendants(matching: .any)["button.exit"].firstMatch
            XCTAssertTrue(exit.waitForExistence(timeout: 5), "Could not leave the current editor")
            exit.tap()
        }

        let recentCandidate = matchingHowToFilterButton(
            in: app,
            identifierPrefix: "button.recent_project."
        )
        XCTAssertTrue(
            recentCandidate.waitForExistence(timeout: 10),
            "Physical How-to-Filter project is absent from Recent"
        )
        let tapStarted = ProcessInfo.processInfo.systemUptime
        recentCandidate.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        let globalCanvas = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 8), "Project shell did not become interactive")
        let shellMS = elapsedMilliseconds(since: tapStarted)

        let subtitleSurface = app.descendants(matching: .any)[
            "timeline.surface.subtitle_frame_track"
        ].firstMatch
        XCTAssertTrue(
            subtitleSurface.waitForExistence(timeout: 5),
            "Main subtitle timeline did not paint after project open"
        )
        let subtitleMS = elapsedMilliseconds(since: tapStarted)

        XCTAssertTrue(filename.waitForExistence(timeout: 5), "Video filename did not appear")
        XCTAssertTrue(
            normalized(filename.label).contains("how to filter"),
            "Wrong physical project opened: \(filename.label)"
        )
        let frameLabel = app.staticTexts.matching(
            NSPredicate(format: "label MATCHES %@", "F [0-9]+ / [0-9]+")
        ).firstMatch
        XCTAssertTrue(frameLabel.waitForExistence(timeout: 5), "Video frame label did not appear")
        let initialFrame = parseFrame(frameLabel.label) ?? 0
        attach(XCUIScreen.main.screenshot(), named: "how-to-filter-open-shell")

        let dragStarted = ProcessInfo.processInfo.systemUptime
        let dragStart = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.5))
        let dragEnd = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.56, dy: 0.5))
        dragStart.press(forDuration: 0.05, thenDragTo: dragEnd)
        let dragDeadline = Date().addingTimeInterval(3)
        var draggedFrame = parseFrame(frameLabel.label) ?? initialFrame
        while Date() < dragDeadline, draggedFrame == initialFrame {
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
            draggedFrame = parseFrame(frameLabel.label) ?? draggedFrame
        }
        let dragResponseMS = elapsedMilliseconds(since: dragStarted)
        XCTAssertNotEqual(
            draggedFrame,
            initialFrame,
            "Immediate post-open drag did not change the frame"
        )

        let playButton = app.descendants(matching: .any)["button.video.playPause"].firstMatch
        XCTAssertTrue(playButton.waitForExistence(timeout: 3), "Play button did not appear")
        let playbackRequestStarted = ProcessInfo.processInfo.systemUptime
        playButton.tap()
        let playableDeadline = Date().addingTimeInterval(25)
        var playableFrame = parseFrame(frameLabel.label) ?? draggedFrame
        while Date() < playableDeadline, playableFrame <= draggedFrame {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            playableFrame = parseFrame(frameLabel.label) ?? playableFrame
        }
        let playbackResponseMS = elapsedMilliseconds(since: playbackRequestStarted)
        let tapToPlayableMS = elapsedMilliseconds(since: tapStarted)
        XCTAssertGreaterThan(
            playableFrame,
            draggedFrame,
            "Video did not become playable after opening the physical project"
        )
        attach(XCUIScreen.main.screenshot(), named: "how-to-filter-open-playable")

        let observation = XCTAttachment(
            string: [
                "project=How-to-Filter-Your-Ideal-Type-A-Married-Person-s-Guide",
                "tap_to_shell_ms=\(shellMS)",
                "tap_to_subtitle_surface_ms=\(subtitleMS)",
                "drag_response_ms=\(dragResponseMS)",
                "tap_to_video_playable_ms=\(tapToPlayableMS)",
                "playback_request_to_advance_ms=\(playbackResponseMS)",
                "initial_frame=\(initialFrame)",
                "dragged_frame=\(draggedFrame)",
                "playable_frame=\(playableFrame)"
            ].joined(separator: "\n")
        )
        observation.name = "how-to-filter-project-open-latency"
        observation.lifetime = .keepAlways
        add(observation)

        // Keep the real project open and playing long enough for the deferred
        // utility waveform lane to finish. The latency values above are frozen
        // before this wait, so background-completion proof cannot contaminate
        // the project-open measurements.
        RunLoop.current.run(until: Date().addingTimeInterval(10))
        attach(XCUIScreen.main.screenshot(), named: "how-to-filter-open-background-settled")
    }

    /// Long-form physical-device regression for the project reported by the
    /// owner. The former retained-spine route moved prepared subtitle content
    /// until its initial window was exhausted, leaving the main subtitle lane
    /// blank after roughly two viewports even though list/video/overview
    /// subtitles still existed.
    @MainActor
    func testHowToFilterPlaybackKeepsSubtitleSegmentsAndTextVisible() throws {
        let app = launchDeviceProject()
        try openHowToFilterProject(in: app)

        let filename = app.descendants(matching: .any)["label.video.filename"].firstMatch
        XCTAssertTrue(filename.waitForExistence(timeout: 30), "How-to-Filter video filename did not load")
        XCTAssertTrue(
            normalized(filename.label).contains("how to filter"),
            "Wrong physical test candidate loaded: \(filename.label)"
        )

        let globalCanvas = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        let subtitleSurface = app.descendants(matching: .any)[
            "timeline.surface.subtitle_frame_track"
        ].firstMatch
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 20), "Missing global canvas")
        XCTAssertTrue(subtitleSurface.waitForExistence(timeout: 20), "Missing main subtitle timeline surface")
        let frameLabel = app.staticTexts.matching(
            NSPredicate(format: "label MATCHES %@", "F [0-9]+ / [0-9]+")
        ).firstMatch
        XCTAssertTrue(frameLabel.waitForExistence(timeout: 8), "Missing live playback frame label")

        // Seek just before the owner's captured failure region (~01:34 of
        // 28:12). Playback below then crosses more than two visible viewports.
        let seekStart = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.025, dy: 0.5))
        let seekEnd = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.055, dy: 0.5))
        seekStart.press(forDuration: 0.05, thenDragTo: seekEnd)
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))

        let soughtFrame = globalCanvasFrame(globalCanvas)
        let soughtPlaybackFrame = parseFrame(frameLabel.label)
        XCTAssertGreaterThan(
            soughtFrame ?? 0,
            4_500,
            "Global-canvas seek did not reach the long-form regression region: \(globalCanvas.value ?? "")"
        )
        attach(XCUIScreen.main.screenshot(), named: "how-to-filter-after-seek")

        let playButton = app.descendants(matching: .any)["button.video.playPause"].firstMatch
        XCTAssertTrue(playButton.waitForExistence(timeout: 8), "Missing play button")
        playButton.tap()
        XCTAssertTrue(
            waitForLabel(playButton, equalsAny: ["||", "Pause"], timeout: 3),
            "How-to-Filter playback did not start"
        )

        // Do not enumerate the full accessibility tree while the player runs:
        // a physical 1,000-cue project can spend several seconds snapshotting
        // it, making separately read active/tile values represent different
        // playback moments. Preserve real playing-state screenshots instead.
        for checkpoint in [9, 18, 27] {
            RunLoop.current.run(until: Date().addingTimeInterval(9))
            XCTAssertTrue(
                waitForLabel(playButton, equalsAny: ["||", "Pause"], timeout: 1),
                "Playback stopped before the \(checkpoint)-second checkpoint"
            )
            attach(
                XCUIScreen.main.screenshot(),
                named: "how-to-filter-playback-\(checkpoint)s"
            )
        }

        let finalFrame = parseFrame(frameLabel.label)
        playButton.tap()
        XCTAssertTrue(
            waitForLabel(playButton, equalsAny: ["▶", "▶︎", "Play"], timeout: 3),
            "Playback did not pause for a same-frame subtitle comparison"
        )

        let activeSubtitle = app.descendants(matching: .any)[
            "video_player.active_subtitle"
        ].firstMatch
        XCTAssertTrue(activeSubtitle.waitForExistence(timeout: 5), "No active subtitle at the final checkpoint")
        let activeText = activeSubtitle.label
        XCTAssertFalse(normalized(activeText).isEmpty, "Final active subtitle text is empty")

        let matchingTile = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@ AND value CONTAINS %@",
                "tile.subtitle_segment.",
                activeText
            )
        ).firstMatch
        XCTAssertTrue(
            matchingTile.waitForExistence(timeout: 8),
            "Final active subtitle text is absent from the main subtitle lane: \(activeText)"
        )
        XCTAssertTrue(
            matchingTile.frame.intersects(subtitleSurface.frame),
            "Final active subtitle segment exists outside the visible main lane: \(matchingTile.frame)"
        )
        XCTAssertGreaterThan(
            finalFrame ?? 0,
            (soughtPlaybackFrame ?? 0) + 1_000,
            "Playback did not cross the required long-form window: \(soughtPlaybackFrame ?? -1) -> \(finalFrame ?? -1)"
        )
    }

    /// Direct physical-touch regression for the owner's saved long-form
    /// project. It shortens the selected full-length clip, then lengthens the
    /// same edge back to its original boundary so the user's project is left
    /// unchanged when both directions pass.
    @MainActor
    func testHowToFilterSelectedClipTrailingTrimMovesAndRestoresBoundary() throws {
        let app = launchDeviceProject(
            extraEnvironment: [
                "AISS_NLE_CLIP_TRIM_HANDLES": "1",
                "TAPTION_NLE_CLIP_TRIM_DIAGNOSTICS": "1",
                "AISS_FORCE_PROJECT_BROWSER_PRESENT_ONLY": "1"
            ]
        )
        try openHowToFilterProject(in: app)

        let filename = app.descendants(matching: .any)["label.video.filename"].firstMatch
        XCTAssertTrue(filename.waitForExistence(timeout: 30), "How-to-Filter video filename did not load")
        XCTAssertTrue(
            normalized(filename.label).contains("how to filter"),
            "Wrong physical trim candidate loaded: \(filename.label)"
        )

        let selectedClip = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@ AND value CONTAINS %@",
                "button.nle_clip.",
                "Selected clip"
            )
        ).firstMatch
        XCTAssertTrue(selectedClip.waitForExistence(timeout: 12), "Missing selected clip in How-to-Filter")
        let clipID = selectedClip.identifier.replacingOccurrences(of: "button.nle_clip.", with: "")
        XCTAssertFalse(clipID.isEmpty, "Selected How-to-Filter clip id is empty")

        var trailingHandle = app.descendants(matching: .any)[
            "handle.nle_clip.\(clipID).trailing.trim"
        ].firstMatch
        XCTAssertTrue(trailingHandle.waitForExistence(timeout: 8), "Missing trailing clip trim handle")
        // The full-length clip's trailing handle sits at the far end of the
        // strip and can resolve entirely off screen (660: "Failed to determine
        // hittability … Activation point invalid"). Seek the playhead toward
        // that edge FIRST so the playhead-following viewport carries the
        // handle on screen; zoom is untouched, keeping the X comparisons
        // below valid. Runs before `originalX` is captured on purpose — the
        // restore drag must never re-align, because that would shift the
        // viewport and break the `approaching: originalX` comparison.
        trailingHandle = alignTimelineTrimHandleIntoViewport(
            in: app,
            handleIdentifier: "handle.nle_clip.\(clipID).trailing.trim",
            step: "how-to-filter-trailing-trim-shorten"
        )
        // Validate orientation, frame and hittability BEFORE dragging. A stale
        // or offscreen handle resolves to a `{-1, -1}` hit point, and XCTest
        // then sends the gesture nowhere — which reads as a product trim
        // failure instead of the harness precondition it actually is.
        assertDragPrecondition(
            trailingHandle,
            in: app,
            step: "how-to-filter-trailing-trim-shorten"
        )
        // D-3 (663): every decisive handle-frame read leaves a join record so
        // a stale-resident-page frame is attributable against the app JSONL.
        let beforeDragSnapshot = captureHandleQuerySnapshot(
            trailingHandle,
            identifier: "handle.nle_clip.\(clipID).trailing.trim",
            label: "before_drag"
        )
        attachHandleQueryJoinTrail(
            [beforeDragSnapshot],
            in: app,
            name: "how-to-filter-trailing-trim-shorten-handle-join"
        )
        let originalX = beforeDragSnapshot.midX
        attach(XCUIScreen.main.screenshot(), named: "how-to-filter-trim-before")

        // The source clip already spans the complete media. Start from the
        // visible inner quarter of the screen-edge target and shorten left.
        let shortenStart = trailingHandle.coordinate(
            withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5)
        )
        shortenStart.press(
            forDuration: 0.08,
            thenDragTo: shortenStart.withOffset(CGVector(dx: -80, dy: 0)),
            withVelocity: .slow,
            thenHoldForDuration: 0
        )

        let shortenedX = waitForTrimHandleX(
            in: app,
            identifier: "handle.nle_clip.\(clipID).trailing.trim",
            differingFrom: originalX,
            minimumDelta: 20,
            timeout: 8,
            step: "how-to-filter-trailing-trim-shorten"
        )
        attach(XCUIScreen.main.screenshot(), named: "how-to-filter-trim-shortened")

        // Restore before asserting so a later assertion failure cannot leave
        // the saved project deliberately shortened.
        trailingHandle = app.descendants(matching: .any)[
            "handle.nle_clip.\(clipID).trailing.trim"
        ].firstMatch
        XCTAssertTrue(
            trailingHandle.waitForExistence(timeout: 8),
            "Trailing clip trim handle disappeared before the restore drag"
        )
        assertDragPrecondition(
            trailingHandle,
            in: app,
            step: "how-to-filter-trailing-trim-restore"
        )
        let restoreStart = trailingHandle.coordinate(
            withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)
        )
        restoreStart.press(
            forDuration: 0.08,
            thenDragTo: restoreStart.withOffset(CGVector(dx: 80, dy: 0)),
            withVelocity: .slow,
            thenHoldForDuration: 0
        )
        let restoredX = waitForTrimHandleX(
            in: app,
            identifier: "handle.nle_clip.\(clipID).trailing.trim",
            approaching: originalX,
            tolerance: 4,
            timeout: 8,
            step: "how-to-filter-trailing-trim-restore"
        )
        attach(XCUIScreen.main.screenshot(), named: "how-to-filter-trim-restored")

        XCTAssertNotNil(shortenedX, "Direct trailing-edge drag did not shorten the How-to-Filter clip")
        XCTAssertNotNil(restoredX, "Reverse trailing-edge drag did not restore the How-to-Filter clip")
    }

    /// Destructive physical trim proof runs only on a duplicated owner project:
    /// duplicate -> add a clip cut -> shorten the preceding clip's trailing
    /// edge -> verify the following clip ripples onto the same boundary.
    ///
    /// Subtitle auto-trim is asserted from the exported `nle_clip_adjusted`
    /// app-container row after the run, whose contract includes
    /// `subtitle_boundary_sync_outcome=ripple`,
    /// `shifted_subtitle_count>0`, and
    /// `selected_to_following_gap_frames=0`.
    @MainActor
    func testHowToFilterCopyCutTrimRipplesSubtitlesAndKeepsTrackGapless() throws {
        let app = launchDeviceProject(
            extraEnvironment: [
                "AISS_NLE_CLIP_TRIM_HANDLES": "1",
                "TAPTION_NLE_CLIP_TRIM_DIAGNOSTICS": "1",
                "AISS_FORCE_PROJECT_BROWSER_PRESENT_ONLY": "1"
            ]
        )
        let duplicatedProjectLabel = try duplicateAndOpenHowToFilterProject(in: app)

        let filename = app.descendants(matching: .any)["label.video.filename"].firstMatch
        XCTAssertTrue(filename.waitForExistence(timeout: 30), "Duplicated How-to-Filter video did not load")
        XCTAssertTrue(
            normalized(filename.label).contains("how to filter"),
            "Wrong duplicated trim candidate loaded: \(filename.label)"
        )

        let globalCanvas = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(globalCanvas.waitForExistence(timeout: 20), "Missing global canvas in duplicated project")
        let frameLabel = app.staticTexts.matching(
            NSPredicate(format: "label MATCHES %@", "F [0-9]+ / [0-9]+")
        ).firstMatch
        XCTAssertTrue(frameLabel.waitForExistence(timeout: 8), "Missing frame label in duplicated project")

        guard let restoredFrame = parseFrame(frameLabel.label) else {
            XCTFail("Duplicated project frame label is malformed")
            return
        }

        let clipQuery = app.buttons.matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@ AND NOT identifier BEGINSWITH %@",
                "button.nle_clip.",
                "button.nle_clip.delete_cut_boundary."
            )
        )
        let initialClipCount = clipQuery.count
        XCTAssertGreaterThanOrEqual(initialClipCount, 1, "Duplicated project has no clip segment")

        // Create a short, visible middle clip even when the duplicated source
        // restores on an existing cut. This avoids using an accessibility
        // frame clipped at the screen edge as the trim target.
        let nextFrameButton = app.buttons["button.video.nextFrame"].firstMatch
        XCTAssertTrue(nextFrameButton.waitForExistence(timeout: 8), "Missing next-frame transport")
        XCTAssertTrue(nextFrameButton.isEnabled, "Next-frame transport is disabled")
        for _ in 0..<55 {
            nextFrameButton.tap()
        }
        XCTAssertTrue(
            waitForFrameAdvance(frameLabel, from: restoredFrame, minimumDelta: 45, timeout: 3),
            "Copied project did not frame-step before the first clip cut"
        )

        let sliceButton = app.buttons["button.video.slice"].firstMatch
        XCTAssertTrue(sliceButton.waitForExistence(timeout: 8), "Missing scissors button")
        XCTAssertTrue(sliceButton.isEnabled, "Scissors button is disabled at the copied-project playhead")
        guard let firstCutFrame = parseFrame(frameLabel.label) else {
            XCTFail("Missing first copied-project cut frame")
            return
        }
        sliceButton.tap()
        if !waitForElementCount(clipQuery, greaterThan: initialClipCount, timeout: 5) {
            // Project settings can persist the subtitle target. Toggle the
            // scissors target once on the disposable copy, then cut the clip.
            sliceButton.press(forDuration: 0.8)
            sliceButton.tap()
        }
        XCTAssertTrue(
            waitForElementCount(clipQuery, greaterThan: initialClipCount, timeout: 8),
            "Scissors did not add a clip cut in the duplicated How-to-Filter project"
        )

        let firstRightClipElement = app.buttons.matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@ AND identifier CONTAINS %@",
                "button.nle_clip.",
                "_cut_\(firstCutFrame)"
            )
        ).firstMatch
        XCTAssertTrue(
            firstRightClipElement.waitForExistence(timeout: 8),
            "First copied-project cut did not expose its right clip"
        )
        let firstRightClip = firstRightClipElement.identifier.replacingOccurrences(
            of: "button.nle_clip.",
            with: ""
        )
        XCTAssertFalse(firstRightClip.isEmpty, "First cut right clip has an empty id")

        let afterFirstCutFrame = parseFrame(frameLabel.label) ?? firstCutFrame
        for _ in 0..<55 {
            nextFrameButton.tap()
        }
        XCTAssertTrue(
            waitForFrameAdvance(frameLabel, from: afterFirstCutFrame, minimumDelta: 45, timeout: 3),
            "Copied project did not frame-step before the second clip cut"
        )

        let clipCountAfterFirstCut = clipQuery.count
        XCTAssertTrue(sliceButton.isEnabled, "Scissors button is disabled at the second copied-project cut")
        guard let secondCutFrame = parseFrame(frameLabel.label) else {
            XCTFail("Missing second copied-project cut frame")
            return
        }
        sliceButton.tap()
        XCTAssertTrue(
            waitForElementCount(clipQuery, greaterThan: clipCountAfterFirstCut, timeout: 8),
            "Scissors did not create the short middle clip used by the trim proof"
        )

        let splitRightClip = app.buttons.matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@ AND identifier CONTAINS %@",
                "button.nle_clip.",
                "_cut_\(secondCutFrame)"
            )
        ).firstMatch
        XCTAssertTrue(splitRightClip.waitForExistence(timeout: 8), "Second cut's right clip is missing")
        let splitRightClipID = splitRightClip.identifier.replacingOccurrences(
            of: "button.nle_clip.",
            with: ""
        )
        let secondCutSuffix = "_cut_\(secondCutFrame)"
        XCTAssertTrue(
            splitRightClipID.hasSuffix(secondCutSuffix),
            "Second cut right clip has an unexpected id: \(splitRightClipID)"
        )
        let middleClipID = String(splitRightClipID.dropLast(secondCutSuffix.count))
        XCTAssertEqual(
            middleClipID,
            firstRightClip,
            "The two cuts did not create one deterministic middle clip"
        )
        let middleClip = app.buttons["button.nle_clip.\(middleClipID)"].firstMatch
        XCTAssertTrue(middleClip.waitForExistence(timeout: 8), "Short middle clip is missing")
        middleClip.tap()

        let selectedClip = app.buttons.matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@ AND value CONTAINS %@",
                "button.nle_clip.",
                "Selected clip"
            )
        ).firstMatch
        XCTAssertTrue(selectedClip.waitForExistence(timeout: 8), "Cut's preceding clip did not become highlighted")
        let selectedClipID = selectedClip.identifier.replacingOccurrences(
            of: "button.nle_clip.",
            with: ""
        )
        XCTAssertFalse(selectedClipID.isEmpty, "Highlighted copied-project clip id is empty")

        let allTrimHandles = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "handle.nle_clip.")
        )
        XCTAssertEqual(
            allTrimHandles.count,
            2,
            "Only the highlighted clip may expose its leading and trailing trim arrows"
        )
        let trailingHandleIdentifier = "handle.nle_clip.\(selectedClipID).trailing.trim"
        let trailingHandle = app.descendants(matching: .any)[trailingHandleIdentifier].firstMatch
        XCTAssertTrue(trailingHandle.waitForExistence(timeout: 8), "Missing highlighted clip trailing arrow")
        // D-3 (663): join record for the pre-drag boundary read.
        let copyCutBeforeSnapshot = captureHandleQuerySnapshot(
            trailingHandle,
            identifier: trailingHandleIdentifier,
            label: "before_drag"
        )
        attachHandleQueryJoinTrail(
            [copyCutBeforeSnapshot],
            in: app,
            name: "how-to-filter-copy-cut-trim-handle-join"
        )
        let initialBoundaryX = copyCutBeforeSnapshot.midX
        attach(XCUIScreen.main.screenshot(), named: "how-to-filter-copy-cut-before-trim")

        let trimStart = trailingHandle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        trimStart.press(
            forDuration: 0.08,
            thenDragTo: trimStart.withOffset(CGVector(dx: -100, dy: 0)),
            withVelocity: .slow,
            thenHoldForDuration: 0.8
        )
        let shortenedBoundaryX = waitForTrimHandleX(
            in: app,
            identifier: trailingHandleIdentifier,
            differingFrom: initialBoundaryX,
            minimumDelta: 20,
            timeout: 8,
            step: "how-to-filter-copy-cut-trim"
        )
        XCTAssertNotNil(
            shortenedBoundaryX,
            "Highlighted copied-project clip did not shorten through its trailing arrow"
        )

        let committedSelectedClip = app.descendants(matching: .any)[
            "button.nle_clip.\(selectedClipID)"
        ].firstMatch
        XCTAssertTrue(committedSelectedClip.waitForExistence(timeout: 5), "Trimmed selected clip disappeared")
        let followingClip = app.buttons["button.nle_clip.\(splitRightClipID)"].firstMatch
        XCTAssertTrue(followingClip.waitForExistence(timeout: 5), "Missing following clip after ripple trim")
        let gapDeadline = Date().addingTimeInterval(5)
        var visualGap = followingClip.frame.minX - committedSelectedClip.frame.maxX
        while Date() < gapDeadline, abs(visualGap) > 2 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            visualGap = followingClip.frame.minX - committedSelectedClip.frame.maxX
        }
        attach(XCUIScreen.main.screenshot(), named: "how-to-filter-copy-cut-trim-gapless")
        XCTAssertLessThanOrEqual(
            abs(visualGap),
            2,
            "Ripple trim left a visible gap between copied-project clips: \(visualGap)pt"
        )

        let proof = XCTAttachment(
            string: [
                "duplicated_project=\(duplicatedProjectLabel)",
                "clip_count_before_cut=\(initialClipCount)",
                "clip_count_after_cut=\(clipQuery.count)",
                "first_cut_frame=\(firstCutFrame)",
                "second_cut_frame=\(secondCutFrame)",
                "selected_clip_id=\(selectedClipID)",
                "boundary_x_before=\(initialBoundaryX)",
                "boundary_x_after=\(shortenedBoundaryX ?? -1)",
                "following_clip_id=\(followingClip.identifier)",
                "visual_gap_points=\(visualGap)",
                "required_log=event:nle_clip_adjusted,status:ok,subtitle_boundary_sync_outcome:ripple,selected_to_following_gap_frames:0,shifted_subtitle_count>0"
            ].joined(separator: "\n")
        )
        proof.name = "how-to-filter-copy-cut-trim-proof-contract"
        proof.lifetime = .keepAlways
        add(proof)
    }

    // MARK: - Helpers

    private func launchFixture(interfaceSettingsJSON: String? = nil, language: String = "en",
                               locale: String = "en_US") -> XCUIApplication {
        let app = XCUIApplication()
        app.suppressCoreTutorialForUITests()
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_MAX_PRELOAD_SEGMENTS"] = "40"
        app.launchEnvironment["AISS_PRELOAD_BUNDLED_SAMPLE"] = "1"
        app.launchEnvironment["AISS_PRELOAD_VIDEO_PATH"] = localVideoPath
        app.launchEnvironment["AISS_PRELOAD_SRT_PATH"] = localSrtPath
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        if let interfaceSettingsJSON {
            app.launchEnvironment["AISS_FORCE_EDITOR_INTERFACE_SETTINGS_JSON"] = interfaceSettingsJSON
        }
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(\(language))", "-AppleLocale", locale])
        installSystemDialogAllowMonitor()
        app.launch()
        return app
    }

    private func launchDeviceProject(
        extraEnvironment: [String: String] = [:]
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.suppressCoreTutorialForUITests()
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        for (key, value) in extraEnvironment {
            app.launchEnvironment[key] = value
        }
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        installSystemDialogAllowMonitor()
        app.launch()
        return app
    }

    private func duplicateAndOpenHowToFilterProject(
        in app: XCUIApplication
    ) throws -> String {
        let filename = app.descendants(matching: .any)["label.video.filename"].firstMatch
        if filename.exists {
            let exit = app.descendants(matching: .any)["button.exit"].firstMatch
            XCTAssertTrue(exit.waitForExistence(timeout: 5), "Could not leave the current editor before duplication")
            exit.tap()
        }

        let browser = app.descendants(matching: .any)["sheet.project_browser"].firstMatch
        if !browser.waitForExistence(timeout: 8) {
            let projectMenu = app.descendants(matching: .any)["button.project_menu"].firstMatch
            XCTAssertTrue(projectMenu.waitForExistence(timeout: 8), "Missing Project menu before duplication")
            projectMenu.tap()
        }
        XCTAssertTrue(browser.waitForExistence(timeout: 8), "Project browser did not open for duplication")

        let copyCards = app.buttons.matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@ AND label CONTAINS[c] %@ AND label CONTAINS[c] %@",
                "button.project_browser.",
                "How",
                "copy"
            )
        )
        let copyLabelsBefore = Set(copyCards.allElementsBoundByIndex.map(\.label))
        // The browser is lazy. After a previous proof created a copy, that
        // newest How-to card may be visible while the original is outside the
        // instantiated viewport. Either is a valid preserved source because
        // this run duplicates it again before making edits.
        let sourceProject = app.buttons.matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@ AND (label CONTAINS[c] %@ OR label CONTAINS[c] %@)",
                "button.project_browser.",
                "How-to-Filter",
                "How to Filter"
            )
        ).firstMatch
        XCTAssertTrue(sourceProject.waitForExistence(timeout: 8), "Visible How-to-Filter source project is missing")
        sourceProject.press(forDuration: 1.1)
        let duplicate = app.descendants(matching: .any)["menu.project.duplicate"].firstMatch
        XCTAssertTrue(duplicate.waitForExistence(timeout: 5), "Project Duplicate context action is missing")
        duplicate.tap()

        let duplicateDeadline = Date().addingTimeInterval(10)
        var newCopy: XCUIElement?
        while Date() < duplicateDeadline, newCopy == nil {
            newCopy = copyCards.allElementsBoundByIndex.first {
                !copyLabelsBefore.contains($0.label)
            }
            if newCopy == nil {
                RunLoop.current.run(until: Date().addingTimeInterval(0.1))
            }
        }
        guard let newCopy else {
            XCTFail("Duplicating How-to-Filter did not create a uniquely named copy")
            return ""
        }
        let duplicateLabel = newCopy.label
        newCopy.tap()
        XCTAssertTrue(
            filename.waitForExistence(timeout: 30),
            "Duplicated How-to-Filter project did not finish opening"
        )
        return duplicateLabel
    }

    private func openHowToFilterProject(in app: XCUIApplication) throws {
        let filename = app.descendants(matching: .any)["label.video.filename"].firstMatch
        let browser = app.descendants(matching: .any)["sheet.project_browser"].firstMatch

        // This lane launches with AISS_FORCE_PROJECT_BROWSER_PRESENT_ONLY=1, so
        // the browser sheet owns the screen. Tapping `button.recent_project.`
        // or the Project menu underneath a presented sheet delivers nothing and
        // then reads as "project did not finish opening" 30s later. Decide the
        // route from what is actually presented.
        if browser.waitForExistence(timeout: 8) {
            let managedCandidate = scrollToHowToFilterBrowserRow(in: app, browser: browser)
            XCTAssertTrue(
                managedCandidate?.exists == true,
                "Physical How-to-Filter project is absent from the presented project browser"
            )
            managedCandidate?.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            try waitForHowToFilterProjectOpen(in: app, step: "browser-row-open")
            return
        }

        if filename.waitForExistence(timeout: 8),
           normalized(filename.label).contains("how to filter") {
            return
        }

        if filename.exists {
            let exit = app.descendants(matching: .any)["button.exit"].firstMatch
            XCTAssertTrue(exit.waitForExistence(timeout: 5), "Could not leave the currently loaded project")
            exit.tap()
        }

        let recentCandidate = matchingHowToFilterButton(
            in: app,
            identifierPrefix: "button.recent_project."
        )
        if recentCandidate.waitForExistence(timeout: 8) {
            recentCandidate.tap()
        } else {
            let projectMenu = app.descendants(matching: .any)["button.project_menu"].firstMatch
            XCTAssertTrue(projectMenu.waitForExistence(timeout: 8), "Missing Project menu")
            projectMenu.tap()
            XCTAssertTrue(browser.waitForExistence(timeout: 8), "Project browser did not open")
            let managedCandidate = scrollToHowToFilterBrowserRow(in: app, browser: browser)
            XCTAssertTrue(
                managedCandidate?.exists == true,
                "Physical How-to-Filter project is absent from the project browser"
            )
            managedCandidate?.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }

        try waitForHowToFilterProjectOpen(in: app, step: "recent-or-menu-open")
    }

    /// The managed browser is lazy: the owner's preserved project can sit
    /// outside the instantiated viewport, so a single `waitForExistence` on a
    /// never-instantiated row reports "absent" for a project that is present.
    private func scrollToHowToFilterBrowserRow(
        in app: XCUIApplication,
        browser: XCUIElement
    ) -> XCUIElement? {
        for scrollAttempt in 0...10 {
            let candidate = matchingHowToFilterButton(
                in: app,
                identifierPrefix: "button.project_browser."
            )
            if candidate.exists { return candidate }
            guard scrollAttempt < 10 else { break }
            browser.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.82))
                .press(
                    forDuration: 0.05,
                    thenDragTo: browser.coordinate(
                        withNormalizedOffset: CGVector(dx: 0.5, dy: 0.28)
                    ),
                    withVelocity: .fast,
                    thenHoldForDuration: 0
                )
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        }
        return nil
    }

    /// "Finished opening" for a 28-minute project is not one seam. Accept the
    /// editor becoming live on ANY of the loaded-project seams inside a bounded
    /// budget, and on timeout report the measured wait plus which seams did and
    /// did not resolve so the failure is diagnosable without a rerun.
    private func waitForHowToFilterProjectOpen(
        in app: XCUIApplication,
        step: String,
        timeout: TimeInterval = 45,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let filename = app.descendants(matching: .any)["label.video.filename"].firstMatch
        let globalCanvas = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        let clipStrip = app.descendants(matching: .any)["strip.nle_clips"].firstMatch
        let browser = app.descendants(matching: .any)["sheet.project_browser"].firstMatch

        func namedFilenameIsLive() -> Bool {
            filename.exists && normalized(filename.label).contains("how to filter")
        }
        func frameStateIsLive() -> Bool {
            guard globalCanvas.exists else { return false }
            let value = String(describing: globalCanvas.value)
            guard let range = value.range(of: #"frame\s+[0-9]+\s*/\s*([0-9]+)"#, options: .regularExpression),
                  let total = Int(value[range].components(separatedBy: "/").last?.filter(\.isNumber) ?? "") else {
                return false
            }
            return total > 1
        }

        let outcome = waitForHarnessCondition(timeout: timeout, pollInterval: 0.1) {
            namedFilenameIsLive() && frameStateIsLive()
        }
        let summary = [
            "step=\(step)",
            "waited_seconds=" + String(format: "%.3f", outcome.waitedSeconds),
            "budget_seconds=" + String(format: "%.3f", timeout),
            "browser_still_presented=\(browser.exists)",
            "filename_exists=\(filename.exists)",
            "filename_label=\(filename.exists ? filename.label : "none")",
            "global_canvas_exists=\(globalCanvas.exists)",
            "global_canvas_value=\(globalCanvas.exists ? String(describing: globalCanvas.value) : "none")",
            "clip_strip_exists=\(clipStrip.exists)"
        ].joined(separator: " ")
        let attachment = XCTAttachment(string: summary)
        attachment.name = "\(step)-project-open"
        attachment.lifetime = .keepAlways
        add(attachment)

        XCTAssertTrue(
            outcome.satisfied,
            "Physical How-to-Filter project did not finish opening — \(summary)",
            file: file,
            line: line
        )
        guard outcome.satisfied else {
            throw NSError(
                domain: "TaptionUITests.Harness",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "project open precondition unmet: \(summary)"]
            )
        }
    }

    private func matchingHowToFilterButton(
        in app: XCUIApplication,
        identifierPrefix: String
    ) -> XCUIElement {
        app.buttons.matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@ AND (label CONTAINS[c] %@ OR label CONTAINS[c] %@)",
                identifierPrefix,
                "How-to-Filter",
                "How to Filter"
            )
        ).firstMatch
    }

    private func globalCanvasFrame(_ globalCanvas: XCUIElement) -> Int? {
        let text = (globalCanvas.value as? String) ?? ""
        guard let range = text.range(
            of: #"frame\s+([0-9]+)"#,
            options: .regularExpression
        ) else {
            return nil
        }
        return Int(text[range].filter(\.isNumber))
    }

    /// D-3 (663): every poll decides from a `TaptionHandleQuerySnapshot`, and
    /// the changed observations are attached as a timestamp-bracketed join
    /// trail so a stale resident-page frame can be adjudicated against the app
    /// JSONL.
    private func waitForTrimHandleX(
        in app: XCUIApplication,
        identifier: String,
        differingFrom baseline: CGFloat,
        minimumDelta: CGFloat,
        timeout: TimeInterval,
        step: String
    ) -> CGFloat? {
        var joinTrail: [TaptionHandleQuerySnapshot] = []
        defer {
            attachHandleQueryJoinTrail(
                joinTrail,
                in: app,
                name: "\(step)-trim-handle-x-join"
            )
        }
        let deadline = Date().addingTimeInterval(timeout)
        var pollIndex = 0
        while Date() < deadline {
            let handle = app.descendants(matching: .any)[identifier].firstMatch
            let snapshot = captureHandleQuerySnapshot(
                handle,
                identifier: identifier,
                label: "poll[\(pollIndex)]"
            )
            pollIndex += 1
            recordHandleObservationIfChanged(snapshot, into: &joinTrail)
            if snapshot.exists, abs(snapshot.midX - baseline) >= minimumDelta {
                appendTerminalHandleObservation(snapshot, into: &joinTrail)
                return snapshot.midX
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        let handle = app.descendants(matching: .any)[identifier].firstMatch
        appendTerminalHandleObservation(
            captureHandleQuerySnapshot(handle, identifier: identifier, label: "timeout"),
            into: &joinTrail
        )
        return nil
    }

    /// Brings an edge-of-timeline trim handle INSIDE the viewport before any
    /// drag. A full-length clip publishes its trailing trim handle at the far
    /// end of the strip, where XCTest cannot form a valid activation point and
    /// records "Failed to determine hittability … Activation point invalid"
    /// (660). Seeking the product's own global canvas toward the handle's side
    /// moves the playhead — and the playhead-following strip viewport — WITHOUT
    /// changing zoom, so later handle-X comparisons stay valid.
    ///
    /// Fails with the element frame plus the app/window rects when no seek
    /// brings the handle on screen, so a PRODUCT accessibility-placement
    /// defect is decidable straight from the failure text.
    private func alignTimelineTrimHandleIntoViewport(
        in app: XCUIApplication,
        handleIdentifier: String,
        step: String
    ) -> XCUIElement {
        func freshHandle() -> XCUIElement {
            app.descendants(matching: .any)[handleIdentifier].firstMatch
        }

        // D-3 (663): every handle-frame read below is captured as a
        // timestamp-bracketed join snapshot and DECIDED from that same
        // snapshot, so the attached trail is exactly the evidence the
        // viewport decisions ran on.
        var joinTrail: [TaptionHandleQuerySnapshot] = []
        func recordedSnapshot(_ label: String, of element: XCUIElement) -> TaptionHandleQuerySnapshot {
            let snapshot = captureHandleQuerySnapshot(
                element,
                identifier: handleIdentifier,
                label: label
            )
            joinTrail.append(snapshot)
            return snapshot
        }
        func attachAlignmentJoinTrail() {
            attachHandleQueryJoinTrail(
                joinTrail,
                in: app,
                name: "\(step)-handle-viewport-alignment-join"
            )
        }

        var handle = freshHandle()
        let initialSnapshot = recordedSnapshot("before_alignment", of: handle)
        if snapshotCenterIsInsideViewport(initialSnapshot, app: app) {
            attachAlignmentJoinTrail()
            return handle
        }

        var attempts: [String] = [
            "before_alignment="
                + (initialSnapshot.exists ? NSCoder.string(for: initialSnapshot.frame) : "missing")
        ]
        let globalCanvas = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        let seekForward = !initialSnapshot.exists
            || initialSnapshot.midX >= app.frame.midX
        let seekFractions: [CGFloat] = seekForward
            ? [0.92, 0.97, 0.995]
            : [0.08, 0.03, 0.005]
        for (index, fraction) in seekFractions.enumerated() {
            guard globalCanvas.exists else {
                attempts.append("seek[\(index)]: global_canvas_missing")
                break
            }
            let seekStart = globalCanvas.coordinate(
                withNormalizedOffset: CGVector(
                    dx: max(0.005, min(0.995, fraction + (seekForward ? -0.02 : 0.02))),
                    dy: 0.5
                )
            )
            let seekEnd = globalCanvas.coordinate(
                withNormalizedOffset: CGVector(dx: fraction, dy: 0.5)
            )
            seekStart.press(forDuration: 0.05, thenDragTo: seekEnd)
            RunLoop.current.run(until: Date().addingTimeInterval(0.6))
            handle = freshHandle()
            let snapshot = recordedSnapshot("seek[\(index)]", of: handle)
            attempts.append(
                "seek[\(index)] canvas_dx=\(fraction) handle_frame="
                    + (snapshot.exists ? NSCoder.string(for: snapshot.frame) : "missing")
            )
            if snapshotCenterIsInsideViewport(snapshot, app: app) {
                let attachment = XCTAttachment(string: attempts.joined(separator: "\n"))
                attachment.name = "\(step)-handle-viewport-alignment"
                attachment.lifetime = .keepAlways
                add(attachment)
                attachAlignmentJoinTrail()
                return handle
            }
        }

        // Exact refinement: the cut-jump transport lands the playhead ON the
        // nearest clip boundary — for the full-length clip that IS the trim
        // boundary — so the playhead-following strip centers it regardless of
        // the restored zoom level, which the coarse canvas seeks above cannot
        // guarantee.
        let cutJump = app.buttons[seekForward ? "button.video.nextCut" : "button.video.prevCut"]
            .firstMatch
        for jump in 1...2 {
            guard cutJump.exists, cutJump.isEnabled else {
                attempts.append("cut_jump[\(jump)]: transport_unavailable")
                break
            }
            if cutJump.isHittable {
                cutJump.tap()
            } else {
                cutJump.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.6))
            handle = freshHandle()
            let snapshot = recordedSnapshot("cut_jump[\(jump)]", of: handle)
            attempts.append(
                "cut_jump[\(jump)] handle_frame="
                    + (snapshot.exists ? NSCoder.string(for: snapshot.frame) : "missing")
            )
            if snapshotCenterIsInsideViewport(snapshot, app: app) {
                let attachment = XCTAttachment(string: attempts.joined(separator: "\n"))
                attachment.name = "\(step)-handle-viewport-alignment"
                attachment.lifetime = .keepAlways
                add(attachment)
                attachAlignmentJoinTrail()
                return handle
            }
        }

        attachAlignmentJoinTrail()
        let window = app.windows.firstMatch
        XCTFail(
            "\(step): trim handle never entered the viewport, so no valid "
                + "activation point exists; if the frame below is inside the "
                + "app rect this is a PRODUCT accessibility-placement defect. "
                + "handle=\(handleIdentifier) "
                + "frame=" + (handle.exists ? NSCoder.string(for: handle.frame) : "missing") + " "
                + "appFrame=\(NSCoder.string(for: app.frame)) "
                + "windowFrame=\(NSCoder.string(for: window.exists ? window.frame : app.frame)) "
                + "attempts: " + attempts.joined(separator: " | ")
        )
        return handle
    }

    private func waitForFrameChange(
        _ label: XCUIElement,
        from baseline: Int,
        timeout: TimeInterval
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let frame = parseFrame(label.label), frame != baseline {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        return parseFrame(label.label) != baseline
    }

    private func waitForFrameAdvance(
        _ label: XCUIElement,
        from baseline: Int,
        minimumDelta: Int,
        timeout: TimeInterval
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let frame = parseFrame(label.label), frame >= baseline + minimumDelta {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        return (parseFrame(label.label) ?? baseline) >= baseline + minimumDelta
    }

    private func waitForElementCount(
        _ query: XCUIElementQuery,
        greaterThan baseline: Int,
        timeout: TimeInterval
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if query.count > baseline {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return query.count > baseline
    }

    private func waitForTrimHandleX(
        in app: XCUIApplication,
        identifier: String,
        approaching target: CGFloat,
        tolerance: CGFloat,
        timeout: TimeInterval,
        step: String
    ) -> CGFloat? {
        var joinTrail: [TaptionHandleQuerySnapshot] = []
        defer {
            attachHandleQueryJoinTrail(
                joinTrail,
                in: app,
                name: "\(step)-trim-handle-x-join"
            )
        }
        let deadline = Date().addingTimeInterval(timeout)
        var pollIndex = 0
        while Date() < deadline {
            let handle = app.descendants(matching: .any)[identifier].firstMatch
            let snapshot = captureHandleQuerySnapshot(
                handle,
                identifier: identifier,
                label: "poll[\(pollIndex)]"
            )
            pollIndex += 1
            recordHandleObservationIfChanged(snapshot, into: &joinTrail)
            if snapshot.exists, abs(snapshot.midX - target) <= tolerance {
                appendTerminalHandleObservation(snapshot, into: &joinTrail)
                return snapshot.midX
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        let handle = app.descendants(matching: .any)[identifier].firstMatch
        appendTerminalHandleObservation(
            captureHandleQuerySnapshot(handle, identifier: identifier, label: "timeout"),
            into: &joinTrail
        )
        return nil
    }

    private func normalized(_ value: String) -> String {
        value
            .lowercased()
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    /// Extracts the leading integer from a "F <currentFrame> / <totalFrames>" label.
    private func parseFrame(_ label: String) -> Int? {
        let digits = label.drop { !$0.isNumber }.prefix { $0.isNumber }
        return Int(digits)
    }

    private func elapsedMilliseconds(since started: TimeInterval) -> Int {
        max(0, Int(((ProcessInfo.processInfo.systemUptime - started) * 1_000).rounded()))
    }

    private func projectionValue(_ key: String, in label: String) -> Double? {
        guard let keyRange = label.range(of: "\(key)=") else { return nil }
        let suffix = label[keyRange.upperBound...]
        let valueText = suffix.prefix { $0 != ";" && !$0.isWhitespace }
        return Double(valueText)
    }

    private func waitForLabel(
        _ element: XCUIElement,
        equals expected: String,
        timeout: TimeInterval
    ) -> Bool {
        waitForLabel(element, equalsAny: [expected], timeout: timeout)
    }

    /// DEX-206: the play/pause control's accessibility label is the transport
    /// GLYPH (`||` while playing, `▶` while paused) — locale-independent but not
    /// the English words. Accept the glyph and the word so the assertion is
    /// stable across representations.
    private func waitForLabel(
        _ element: XCUIElement,
        equalsAny expected: [String],
        timeout: TimeInterval
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if element.exists && expected.contains(element.label) {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        return element.exists && expected.contains(element.label)
    }

    private func attach(_ screenshot: XCUIScreenshot, named name: String) {
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Emits one `playhead_motion_series` JSONL row so the analyzer + pull tools
    /// can consume the same series the in-test assertions checked.
    private func writeMotionSeries(_ samples: [(t: TimeInterval, frame: Int)]) throws {
        let url = URL(fileURLWithPath: motionSeriesPath)
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let sampleObjects: [[String: Any]] = samples.map { sample in
            ["t": (sample.t * 1000).rounded() / 1000, "frame": sample.frame]
        }
        let advanced = (samples.last?.frame ?? 0) > (samples.first?.frame ?? 0)
        let row: [String: Any] = [
            "event": "playhead_motion_series",
            "timestamp": formatter.string(from: Date()),
            "test": "testPlaybackPlayheadAdvancesAndUIResponsive",
            "owner_pain": "playback_playhead_follow",
            "kpd": "KPD-211",
            "unit": "frame",
            "sample_count": samples.count,
            "advanced": advanced,
            "samples": sampleObjects
        ]
        let data = try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys])
        guard var line = String(data: data, encoding: .utf8) else { return }
        line.append("\n")
        if let existing = FileHandle(forWritingAtPath: motionSeriesPath) {
            existing.seekToEndOfFile()
            existing.write(Data(line.utf8))
            existing.closeFile()
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }

        let attachment = XCTAttachment(data: Data(line.utf8), uniformTypeIdentifier: "public.json")
        attachment.name = "playhead-motion-series"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
