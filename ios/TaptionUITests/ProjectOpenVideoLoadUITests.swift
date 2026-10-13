import Foundation
import UIKit
import XCTest

/// LANE A (real-touch) — OWNER PAIN #3: "프로젝트 불러오면 영상 안 나와" — open a
/// saved project and the video does not appear / is not usable (KPD-197/203).
///
/// A function-level restore test can prove the project graph decodes, but it
/// cannot see whether the LIVE editor actually shows a loaded video with a
/// usable playhead. This test opens the multi-clip project fixture — the
/// owner-free launchable equivalent of a saved-project open (it drives the same
/// `nle_multiclip_forced_fixture` project-restore/mapping path that a real
/// project open uses) — and asserts the editor screen is present, the video
/// frame badge reports a POSITIVE total frame count (the video loaded, not a
/// blank preview), and the playhead is USABLE: tapping Play advances the frame.
/// A screenshot proves the non-blank video, and the sampled playhead frames are
/// emitted both as a `playhead_motion_series` row (consumed unchanged by
/// ios/Scripts/analyze_playhead_motion.py) and a `project_open_video_series`
/// provenance row.
///
/// Seam note: consumes ONLY already-existing a11y seams (`panel.global_canvas`
/// as the editor-ready seam, the live "F <frame> / <total>" playhead text —
/// `label.video.frame` when the time/frame widget sits on the video, otherwise
/// the playhead widget's own static text — and `button.video.playPause`). No
/// app-side change.
///
/// Blocker flagged for review: a fully real project-BROWSER open flow (tap a
/// saved entry in `projectBrowserSheet`) has no owner-free launch env that seeds
/// a saved project on disk, so this uses the closest launch-reproducible path —
/// the multi-clip project fixture. If a "preload+auto-open saved project" env is
/// added later, swap `launchProjectFixture()`'s env for it.
final class ProjectOpenVideoLoadUITests: XCTestCase {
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
    private var seriesPath: String {
        ProcessInfo.processInfo.environment["AISS_PROJECT_OPEN_VIDEO_SERIES_PATH"]
            ?? (NSTemporaryDirectory() as NSString).appendingPathComponent("project_open_video_series.jsonl")
    }

    private let sampleCount = 12
    private let sampleIntervalSeconds: TimeInterval = 0.2

    private enum NSF922RunMode: String {
        case vad
        case startAll
    }

    private struct NSF922Fixture {
        let source: String
        let expectedName: String
        let expectedIdentifier: String?
        let pickerIndex: Int?
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
        attachLifecycle(stage: "setup_completed")
    }

    @MainActor
    func testSilenceCutTimingSlidersCommitAndReopenInAutoCaptionMenu() throws {
        let fixture = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Reports/Fixtures/no_audio_fallback_8s.mp4")
        let app = XCUIApplication()
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_PRELOAD_VIDEO_PATH"] = fixture.path
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        app.launch()

        let translationClose = app.buttons.matching(NSPredicate(
            format: "label IN %@", ["Close", "닫기"]
        )).firstMatch
        if translationClose.waitForExistence(timeout: 3), translationClose.isHittable {
            translationClose.tap()
        }

        // A restored queue panel overlays the phone's popup content. Dismiss
        // that panel through its normal control while retaining queue results.
        let queueStop = app.buttons["button.batch_caption_queue.stop"].firstMatch
        if queueStop.waitForExistence(timeout: 3), queueStop.isHittable {
            queueStop.tap()
            XCTAssertFalse(app.descendants(matching: .any)["panel.batch_caption_queue"].firstMatch
                .waitForExistence(timeout: 2))
        }

        let menu = app.descendants(matching: .any)[UIDevice.current.userInterfaceIdiom == .phone
            ? "button.phone.tab.stt" : "button.stt_recognition"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 20))
        menu.tap()
        let popup = app.descendants(matching: .any)["popup.waveform_vad_run"].firstMatch
        XCTAssertTrue(popup.waitForExistence(timeout: 5))
        let cutTab = app.buttons["button.video_analysis.tab.cut"].firstMatch
        XCTAssertTrue(cutTab.waitForExistence(timeout: 5))
        cutTab.tap()

        let minimum = app.descendants(matching: .any)[
            "slider.auto_caption_menu.silence_minimum"
        ].firstMatch
        let margin = app.descendants(matching: .any)[
            "slider.auto_caption_menu.speech_margin"
        ].firstMatch
        XCTAssertTrue(minimum.waitForExistence(timeout: 5))
        XCTAssertTrue(margin.waitForExistence(timeout: 5))
        XCTAssertEqual(minimum.label, "Minimum Silence Duration")
        XCTAssertEqual(margin.label, "Speech Margin")
        let scroll = popup.scrollViews.firstMatch
        for _ in 0..<24 where !minimum.isHittable || !scroll.frame.insetBy(dx: 0, dy: 8).contains(minimum.frame) {
            let down = minimum.frame.midY < scroll.frame.midY
            scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.05, thenDragTo: scroll.coordinate(
                    withNormalizedOffset: CGVector(dx: 0.5, dy: down ? 0.7 : 0.3)))
        }
        attach(XCUIScreen.main.screenshot(), named: "QEP013B448-minimum-scroll-target")
        XCTAssertTrue(minimum.isHittable)
        XCTAssertTrue(minimum.isEnabled)
        attach(XCUIScreen.main.screenshot(), named: "QEP013B448-minimum-before-adjustment")
        minimum.adjust(toNormalizedSliderPosition: 0.1)
        let lowMinimum = minimum.value as? String
        minimum.adjust(toNormalizedSliderPosition: 0.8)
        let changedMinimum = minimum.value as? String
        XCTAssertNotNil(changedMinimum)
        XCTAssertNotEqual(changedMinimum, lowMinimum)
        for _ in 0..<24 where !margin.isHittable || !scroll.frame.insetBy(dx: 0, dy: 8).contains(margin.frame) {
            let down = margin.frame.midY < scroll.frame.midY
            scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.05, thenDragTo: scroll.coordinate(
                    withNormalizedOffset: CGVector(dx: 0.5, dy: down ? 0.7 : 0.3)))
        }
        attach(XCUIScreen.main.screenshot(), named: "QEP013B448-margin-scroll-target")
        XCTAssertTrue(margin.isHittable)
        XCTAssertTrue(margin.isEnabled)
        attach(XCUIScreen.main.screenshot(), named: "QEP013B448-margin-before-adjustment")
        margin.adjust(toNormalizedSliderPosition: 0.1)
        let lowMargin = margin.value as? String
        margin.adjust(toNormalizedSliderPosition: 0.8)
        let changedMargin = margin.value as? String
        XCTAssertNotNil(changedMargin)
        XCTAssertNotEqual(changedMargin, lowMargin)
        attach(XCUIScreen.main.screenshot(), named: "silence-cut-timing-sliders")

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.09)).tap()
        XCTAssertFalse(popup.waitForExistence(timeout: 2))
        menu.tap()
        XCTAssertTrue(popup.waitForExistence(timeout: 5))
        cutTab.tap()
        XCTAssertEqual(minimum.value as? String, changedMinimum)
        XCTAssertEqual(margin.value as? String, changedMargin)
    }

    @MainActor
    func testOpeningProjectLoadsVideoAndPlayheadIsUsable() throws {
        attachLifecycle(stage: "before_app_launch")
        let app = launchProjectFixture()
        attachLifecycle(stage: "after_app_launch", app: app)

        // DEX-203: `screen.editor` is a `.contain` container that does not
        // reliably surface as a queryable element; its child `panel.global_canvas`
        // does, so use it as the editor-ready seam.
        let editorReady = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(editorReady.waitForExistence(timeout: 15), "Editor not ready: panel.global_canvas missing")
        attachLifecycle(stage: "editor_ready", app: app)

        let frameLabel = resolveVideoFrameLabel(in: app)
        XCTAssertTrue(
            frameLabel.waitForExistence(timeout: 12),
            "Missing playhead frame seam after project open "
                + "(label.video.frame or the \"F <current> / <total>\" playhead widget text)"
        )

        // Video LOADED proof: the frame badge reports a positive total.
        let totalFrames = waitForPositiveTotalFrames(frameLabel, timeout: 12)
        XCTAssertNotNil(
            totalFrames,
            "Video did not load after project open (total frames not positive): label=\(frameLabel.label)"
        )

        attach(XCUIScreen.main.screenshot(), named: "project-open-video-loaded")

        let playButton = app.descendants(matching: .any)["button.video.playPause"].firstMatch
        XCTAssertTrue(playButton.waitForExistence(timeout: 5), "Missing play button after project open")

        // Playhead USABLE proof: press Play and sample the frame advancing.
        playButton.tap()

        var samples: [(t: TimeInterval, frame: Int)] = []
        let startUptime = ProcessInfo.processInfo.systemUptime
        for _ in 0..<sampleCount {
            RunLoop.current.run(until: Date().addingTimeInterval(sampleIntervalSeconds))
            let t = ProcessInfo.processInfo.systemUptime - startUptime
            if let frame = parseCurrentFrame(frameLabel.label) {
                samples.append((t: t, frame: frame))
            }
        }

        XCTAssertGreaterThanOrEqual(
            samples.count,
            sampleCount - 2,
            "Too few playhead frame samples; the frame badge may not be updating after project open"
        )
        for index in 1..<samples.count {
            XCTAssertGreaterThanOrEqual(
                samples[index].frame,
                samples[index - 1].frame,
                "Playhead frame went backward after project open: \(samples.map { $0.frame })"
            )
        }
        if let first = samples.first, let last = samples.last {
            XCTAssertGreaterThan(
                last.frame,
                first.frame,
                "Playhead did not advance after project open (video loaded but not playable): \(samples.map { $0.frame })"
            )
        } else {
            XCTFail("No playhead frame samples captured after project open")
        }

        attach(XCUIScreen.main.screenshot(), named: "project-open-playhead-advanced")

        try writeSeries(samples, totalFrames: totalFrames ?? 0)
    }

    @MainActor
    func testProjectBrowserSharedPopupChromePreservesActionsAndCancel() throws {
        let app = launchProjectBrowserFixture()

        let browser = app.descendants(matching: .any)["sheet.project_browser"].firstMatch
        XCTAssertTrue(browser.waitForExistence(timeout: 30), "Project browser fixture did not present")

        let cancel = app.buttons["button.project_browser.cancel"].firstMatch
        let importProject = app.buttons["button.project_browser.import"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 5), "Shared project-browser Cancel action is missing")
        XCTAssertTrue(importProject.waitForExistence(timeout: 5), "Shared project-browser Import action is missing")
        XCTAssertEqual(cancel.label, "Cancel", "Existing Cancel label contract changed")
        XCTAssertTrue(cancel.isHittable, "Shared project-browser Cancel action is not tappable")
        XCTAssertTrue(importProject.isHittable, "Shared project-browser Import action is not tappable")

        attach(XCUIScreen.main.screenshot(), named: "project-browser-shared-popup-chrome")
        cancel.tap()
        XCTAssertFalse(browser.waitForExistence(timeout: 3), "Cancel did not dismiss the project browser")
    }

    @MainActor
    func testCanvasSettingsPopoverSuppressesPlayheadWidgetsUntilDismiss() throws {
        let app = launchProjectFixture()

        let canvasButton = app.descendants(matching: .any)["button.video.canvas_settings"].firstMatch
        XCTAssertTrue(canvasButton.waitForExistence(timeout: 30), "Canvas settings button did not appear")

        let timeWidget = app.descendants(matching: .any)["widget.playhead.time_frame"].firstMatch
        let subtitlePreview = app.descendants(matching: .any)["widget.playhead.subtitle_preview"].firstMatch
        XCTAssertTrue(
            timeWidget.waitForExistence(timeout: 10),
            "Playhead time/frame widget missing before opening canvas settings"
        )
        XCTAssertTrue(
            subtitlePreview.waitForExistence(timeout: 10),
            "Subtitle preview widget missing before opening canvas settings"
        )

        canvasButton.tap()
        let panel = app.descendants(matching: .any)["panel.video.canvas_settings"].firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 5), "Canvas settings panel did not open")
        attach(XCUIScreen.main.screenshot(), named: "canvas-settings-open")
        XCTAssertFalse(
            timeWidget.exists,
            "Playhead widgets must be suppressed while the canvas settings panel is open"
        )
        XCTAssertFalse(
            subtitlePreview.exists,
            "Subtitle preview widget must be suppressed while the canvas settings panel is open"
        )

        let applyAll = app.buttons["button.video.canvas_apply_all"].firstMatch
        XCTAssertTrue(applyAll.waitForExistence(timeout: 5), "Apply All action is missing")
        XCTAssertTrue(applyAll.isHittable, "Apply All must be reachable in the compact canvas settings panel")

        applyAll.tap()
        XCTAssertFalse(panel.waitForExistence(timeout: 3), "Apply All did not dismiss the canvas settings panel")
        XCTAssertTrue(
            timeWidget.waitForExistence(timeout: 5),
            "Playhead time/frame widget must restore after Apply All"
        )
        XCTAssertTrue(
            subtitlePreview.waitForExistence(timeout: 5),
            "Subtitle preview widget must restore after Apply All"
        )
    }

    @MainActor
    func testProjectBrowserRowTapOpensSavedLargeProject() throws {
        attachLifecycle(stage: "browser_before_app_launch")
        let app = launchProjectBrowserFixture()
        attachLifecycle(stage: "browser_after_app_launch", app: app)

        let browser = app.descendants(matching: .any)["sheet.project_browser"].firstMatch
        XCTAssertTrue(browser.waitForExistence(timeout: 30), "Project browser fixture did not present")
        let row = app.descendants(matching: .any)["button.project_browser.0"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Seeded managed project row is missing")
        let rowLabel = row.label
        let normalizedRowLabel = rowLabel.replacingOccurrences(of: "-", with: " ")
        XCTAssertTrue(
            normalizedRowLabel.contains("Taption Project Browser Timing Fixture"),
            "Unexpected first project row: \(rowLabel)"
        )
        attach(XCUIScreen.main.screenshot(), named: "project-browser-saved-large-row")

        let tapStarted = ProcessInfo.processInfo.systemUptime
        // Coordinate input avoids XCUI re-resolving the row after its button
        // action has already dismissed the project browser.
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        // Do not poll `sheet.project_browser.exists` here. On a physical iPad
        // that forces repeated full accessibility snapshots of the newly
        // loaded 320-row editor and can itself starve the app for many seconds.
        // The timing analyzer independently requires the production
        // `project_browser_dismiss_started` event; give the app one budgeted
        // open interval without XCUI snapshot pressure, then query the editor.
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))

        let editorReady = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(editorReady.waitForExistence(timeout: 15), "Editor did not become ready after browser row tap")
        let frameLabel = resolveVideoFrameLabel(in: app)
        XCTAssertTrue(frameLabel.waitForExistence(timeout: 12), "Video frame seam missing after browser row tap")
        let totalFrames = waitForPositiveTotalFrames(frameLabel, timeout: 12)
        XCTAssertNotNil(totalFrames, "Saved project media did not attach after browser row tap")

        let subtitleList = app.descendants(matching: .any)["list.subtitle_segments"].firstMatch
        XCTAssertTrue(subtitleList.waitForExistence(timeout: 8), "Large-project subtitle list is missing")
        attach(XCUIScreen.main.screenshot(), named: "project-browser-saved-large-opened")
        attachLifecycle(stage: "browser_project_opened", app: app)

        let attachment = XCTAttachment(
            string: [
                "tap_to_editor_observed_ms=\(Int((ProcessInfo.processInfo.systemUptime - tapStarted) * 1000))",
                "total_frames=\(totalFrames ?? 0)",
                "row_label=\(rowLabel)",
                "frame_label=\(frameLabel.label)"
            ].joined(separator: "\n")
        )
        attachment.name = "project-browser-open-observation"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Physical-device owner fixture: opens the preserved 28-minute project
    /// from the real managed-project browser, then proves the first timeline
    /// drag is accepted. No synthetic project is staged or substituted.
    @MainActor
    func testPhysicalHowToFilterProjectOpenAndImmediateTimelineDrag() throws {
        let app = XCUIApplication()
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_FORCE_PROJECT_BROWSER_PRESENT_ONLY"] = "1"
        app.launchEnvironment["AISS_PROOF_SESSION_LOG_RESET"] = "1"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        installSystemDialogAllowMonitor()
        app.launch()

        let browser = app.descendants(matching: .any)["sheet.project_browser"].firstMatch
        XCTAssertTrue(browser.waitForExistence(timeout: 20), "Managed project browser did not present")
        let projectName = ProcessInfo.processInfo.environment["TAPTION_UI_TEST_PROJECT_NAME"]
            ?? "How-to-Filter-Your-Ideal-Type-A-Married-Person-s-Guide-mp4"
        let row = try XCTUnwrap(
            findManagedProjectRow(named: projectName, in: app, browser: browser),
            "Named physical project is missing from the managed browser: \(projectName)"
        )

        let tapStarted = ProcessInfo.processInfo.systemUptime
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let projectTapReturned = ProcessInfo.processInfo.systemUptime

        // 660 precision read: an APPLICATION-element coordinate press makes
        // XCTest snapshot the ENTIRE app accessibility hierarchy for every
        // event leg — six unscoped snapshots at ~720 ms each accounted for
        // ~6.0 s of the 6.41 s "blocked" reading, while the product accepted
        // the pan 85 ms after the touch actually arrived. Resolve the SCOPED
        // timeline trackpad instead (the same pattern the passing 0/50/100
        // drag lane uses); a scoped identifier find measures 13–18 ms on the
        // same device, so this no longer distorts the immediacy signal.
        let immediateTrackpad = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier == %@ OR label == %@",
                "trackpad.timeline",
                "Timeline Trackpad"
            )
        ).firstMatch
        let trackpadResolveStarted = ProcessInfo.processInfo.systemUptime
        XCTAssertTrue(
            immediateTrackpad.waitForExistence(timeout: 10),
            "Timeline trackpad did not resolve for the immediate first drag"
        )
        let trackpadResolveSeconds =
            ProcessInfo.processInfo.systemUptime - trackpadResolveStarted
        let immediateDragStarted = ProcessInfo.processInfo.systemUptime
        immediateTrackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.5))
            .press(
                forDuration: 0.05,
                thenDragTo: immediateTrackpad.coordinate(
                    withNormalizedOffset: CGVector(dx: 0.38, dy: 0.5)
                )
            )
        let immediateDragFinished = ProcessInfo.processInfo.systemUptime
        let immediateDragActionSeconds = immediateDragFinished - immediateDragStarted
        // This bound is a HARNESS sanity tripwire over XCUI gesture synthesis
        // (scoped resolution + press/drag legs), not a product verdict: the
        // product's open-to-first-pan latency is judged from the device-log
        // `project_open_to_first_pan_callback_ms` field on the FIRST
        // `input_touch_trackpad_drag_summary` row of the run.
        XCTAssertLessThan(
            immediateDragActionSeconds,
            2.5,
            "Immediate first-drag XCUI synthesis took "
                + "\(Int(immediateDragActionSeconds * 1_000))ms; PRODUCT verdict "
                + "comes from project_open_to_first_pan_callback_ms in the "
                + "device log, not from this bound"
        )

        let editorReady = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(
            editorReady.waitForExistence(timeout: 20),
            "Editor did not become responsive after opening \(projectName)"
        )
        let beforeFrame = try requirePositiveTimelineFrameState(
            editorReady,
            step: "how-to-project-open-immediate-drag"
        ).current
        let expectedInitialFrame = Int(
            ProcessInfo.processInfo.environment["TAPTION_UI_TEST_PROJECT_INITIAL_FRAME"]
                ?? "48083"
        ) ?? 48_083
        XCTAssertNotEqual(
            beforeFrame,
            expectedInitialFrame,
            "The immediate first drag was ignored: frame stayed at the saved project frame \(expectedInitialFrame)"
        )

        let timeline = app.descendants(matching: .any)["timeline.surface.waveform_panel"].firstMatch
        XCTAssertTrue(timeline.waitForExistence(timeout: 8), "Timeline is missing after project open")
        let dragStarted = ProcessInfo.processInfo.systemUptime
        // Use the ruler band. The lower half belongs to clip reorder/trim and
        // intentionally must not scrub the playhead.
        timeline.coordinate(withNormalizedOffset: CGVector(dx: 0.68, dy: 0.18))
            .press(
                forDuration: 0.05,
                thenDragTo: timeline.coordinate(
                    withNormalizedOffset: CGVector(dx: 0.34, dy: 0.18)
                )
            )
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        let afterFrame = try XCTUnwrap(
            parseTimelineFrameState(String(describing: editorReady.value))?.current,
            "Global-canvas frame state disappeared after drag: value=\(String(describing: editorReady.value))"
        )
        XCTAssertNotEqual(
            afterFrame,
            beforeFrame,
            "First timeline drag did not update the playhead: before=\(beforeFrame), after=\(afterFrame)"
        )

        attach(XCUIScreen.main.screenshot(), named: "how-to-project-open-and-drag")
        let observation = XCTAttachment(
            string: [
                "project=\(projectName)",
                "tap_to_editor_ms=\(Int((ProcessInfo.processInfo.systemUptime - tapStarted) * 1_000))",
                "project_tap_action_ms=\(Int((projectTapReturned - tapStarted) * 1_000))",
                "tap_return_to_immediate_drag_ms=\(Int((immediateDragStarted - projectTapReturned) * 1_000))",
                "trackpad_resolve_ms=\(Int(trackpadResolveSeconds * 1_000))",
                "immediate_drag_action_ms=\(Int((immediateDragFinished - immediateDragStarted) * 1_000))",
                // The ms values above measure XCUI-side synthesis only. The
                // PRODUCT open-to-first-pan verdict is the device-log field
                // project_open_to_first_pan_callback_ms on the first
                // input_touch_trackpad_drag_summary row (reported once, first
                // drag after project open).
                "product_verdict=project_open_to_first_pan_callback_ms"
                    + " (input_touch_trackpad_drag_summary, first drag only)",
                "expected_initial_frame=\(expectedInitialFrame)",
                "frame_after_immediate_drag=\(beforeFrame)",
                "drag_elapsed_ms=\(Int((ProcessInfo.processInfo.systemUptime - dragStarted) * 1_000))",
                "before_frame=\(beforeFrame)",
                "after_frame=\(afterFrame)",
                "global_canvas_value=\(String(describing: editorReady.value))"
            ].joined(separator: "\n")
        )
        observation.name = "how-to-project-open-responsiveness"
        observation.lifetime = .keepAlways
        add(observation)
    }

    /// Exact physical-device 0/20/50/100 zoom sweep over the owner's preserved
    /// How-to project. Each lane uses real UIKit touch injection on the product
    /// trackpad and leaves `input_touch_trackpad_drag_summary` rows in the app
    /// container for the 240 Hz budget analyzer.
    @MainActor
    func testPhysicalHowToFilterTimelineDragAtZeroTwentyFiftyHundredPercent() throws {
        let projectName = ProcessInfo.processInfo.environment["TAPTION_UI_TEST_PROJECT_NAME"]
            ?? "How-to-Filter-Your-Ideal-Type-A-Married-Person-s-Guide-mp4"
        var observations: [String] = []

        for (laneIndex, zoomPercent) in [0, 20, 50, 100].enumerated() {
            let app = XCUIApplication()
            app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
            app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
            app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
            app.launchEnvironment["AISS_FORCE_PROJECT_BROWSER_PRESENT_ONLY"] = "1"
            app.launchEnvironment["AISS_PROOF_SESSION_LOG_RESET"] = laneIndex == 0 ? "1" : "0"
            app.launchEnvironment["TAPTION_TIMELINE_DRAG_TRACE"] = "1"
            app.launchEnvironment["TAPTION_UI_TEST_TIMELINE_ZOOM_PERCENT"] = "\(zoomPercent)"
            app.launchArguments.append(
                contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
            )
            installSystemDialogAllowMonitor()
            app.launch()

            let browser = app.descendants(matching: .any)["sheet.project_browser"].firstMatch
            XCTAssertTrue(
                browser.waitForExistence(timeout: 20),
                "Managed project browser did not present at \(zoomPercent)%"
            )
            let row = try XCTUnwrap(
                findManagedProjectRow(named: projectName, in: app, browser: browser),
                "Named physical project is missing at \(zoomPercent)%: \(projectName)"
            )
            row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

            let editorReady = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
            XCTAssertTrue(
                editorReady.waitForExistence(timeout: 25),
                "Editor did not become queryable at \(zoomPercent)%"
            )
            let openState = try requirePositiveTimelineFrameState(
                editorReady,
                step: "how-to-\(zoomPercent)-percent-open"
            )
            let zoomButton = app.descendants(matching: .any)[
                "button.trackpad.fit_timeline"
            ].firstMatch
            XCTAssertTrue(
                zoomButton.waitForExistence(timeout: 12),
                "Zoom percentage button is missing at \(zoomPercent)%"
            )
            XCTAssertTrue(
                waitForAccessibilityValue(
                    zoomButton,
                    containing: "\(zoomPercent)%",
                    timeout: 8
                ),
                "Requested \(zoomPercent)% zoom was not applied; value=\(String(describing: zoomButton.value))"
            )
            let timelinePanel = app.descendants(matching: .any)["panel.timeline"].firstMatch
            XCTAssertTrue(
                timelinePanel.waitForExistence(timeout: 8),
                "Timeline panel is missing at \(zoomPercent)%"
            )
            XCTAssertTrue(
                waitForPositiveWaveformPeakCount(timelinePanel, timeout: 15),
                "Waveform cache did not become resident before \(zoomPercent)% drag; "
                    + "value=\(String(describing: timelinePanel.value))"
            )

            let trackpad = app.descendants(matching: .any).matching(
                NSPredicate(
                    format: "identifier == %@ OR label == %@",
                    "trackpad.timeline",
                    "Timeline Trackpad"
                )
            ).firstMatch
            XCTAssertTrue(
                trackpad.waitForExistence(timeout: 12),
                "Timeline trackpad is missing at \(zoomPercent)%"
            )

            let beforeState = try XCTUnwrap(
                parseTimelineFrameState(String(describing: editorReady.value)),
                "Frame state disappeared before \(zoomPercent)% drag"
            )
            let dragStarted = ProcessInfo.processInfo.systemUptime
            let left = trackpad.coordinate(
                withNormalizedOffset: CGVector(dx: 0.16, dy: 0.5)
            )
            let right = trackpad.coordinate(
                withNormalizedOffset: CGVector(dx: 0.84, dy: 0.5)
            )
            left.press(
                forDuration: 0.05,
                thenDragTo: right,
                withVelocity: .slow,
                thenHoldForDuration: 0
            )
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            let afterForwardState = try XCTUnwrap(
                parseTimelineFrameState(String(describing: editorReady.value)),
                "Frame state disappeared after forward \(zoomPercent)% drag"
            )
            XCTAssertNotEqual(
                afterForwardState.current,
                beforeState.current,
                "\(zoomPercent)% physical drag did not update the project frame"
            )
            right.press(
                forDuration: 0.05,
                thenDragTo: left,
                withVelocity: .slow,
                thenHoldForDuration: 0
            )
            RunLoop.current.run(until: Date().addingTimeInterval(0.35))
            let dragFinished = ProcessInfo.processInfo.systemUptime
            let afterState = try XCTUnwrap(
                parseTimelineFrameState(String(describing: editorReady.value)),
                "Frame state disappeared after \(zoomPercent)% drag"
            )

            attach(
                XCUIScreen.main.screenshot(),
                named: "how-to-timeline-drag-\(zoomPercent)-percent"
            )
            observations.append(
                [
                    "zoom_percent=\(zoomPercent)",
                    "zoom_value=\(String(describing: zoomButton.value))",
                    "before_frame=\(beforeState.current)",
                    "after_forward_frame=\(afterForwardState.current)",
                    "after_frame=\(afterState.current)",
                    "total_frames=\(openState.total)",
                    "two_drag_action_ms=\(Int((dragFinished - dragStarted) * 1_000))"
                ].joined(separator: " ")
            )
            app.terminate()
        }

        let attachment = XCTAttachment(
            string: (["project=\(projectName)"] + observations).joined(separator: "\n")
        )
        attachment.name = "how-to-0-20-50-100-physical-drag-summary"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Physical-device high-zoom proof while the software-keyboard subtitle
    /// editor owns the timeline. This intentionally does not query the inline
    /// text view: the waveform contract depends on the live edit-mode surface,
    /// keyboard and trackpad, while text-view accessibility materialization is
    /// a separate editor concern that can fail before a valid drag is issued.
    @MainActor
    func testPhysicalHowToFilterHundredPercentEditModeWaveformDrag() throws {
        let app = XCUIApplication()
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_FORCE_PROJECT_BROWSER_PRESENT_ONLY"] = "1"
        app.launchEnvironment["AISS_PROOF_SESSION_LOG_RESET"] = "1"
        app.launchEnvironment["TAPTION_TIMELINE_DRAG_TRACE"] = "1"
        app.launchEnvironment["TAPTION_UI_TEST_TIMELINE_ZOOM_PERCENT"] = "100"
        app.launchArguments.append(
            contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        )
        installSystemDialogAllowMonitor()
        app.launch()

        let projectName = ProcessInfo.processInfo.environment["TAPTION_UI_TEST_PROJECT_NAME"]
            ?? "How-to-Filter-Your-Ideal-Type-A-Married-Person-s-Guide-mp4"
        let browser = app.descendants(matching: .any)["sheet.project_browser"].firstMatch
        XCTAssertTrue(browser.waitForExistence(timeout: 20), "Managed project browser did not present")
        let row = try XCTUnwrap(
            findManagedProjectRow(named: projectName, in: app, browser: browser),
            "Named physical project is missing: \(projectName)"
        )
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        let editorReady = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(
            editorReady.waitForExistence(timeout: 25),
            "Editor did not become queryable at 100%"
        )
        let openState = try requirePositiveTimelineFrameState(
            editorReady,
            step: "how-to-edit-100-percent-open"
        )
        let zoomButton = app.descendants(matching: .any)[
            "button.trackpad.fit_timeline"
        ].firstMatch
        XCTAssertTrue(zoomButton.waitForExistence(timeout: 12), "Zoom percentage button is missing")
        XCTAssertTrue(
            waitForAccessibilityValue(zoomButton, containing: "100%", timeout: 8),
            "Requested 100% zoom was not applied; value=\(String(describing: zoomButton.value))"
        )
        let timelinePanel = app.descendants(matching: .any)["panel.timeline"].firstMatch
        XCTAssertTrue(timelinePanel.waitForExistence(timeout: 8), "Timeline panel is missing")
        XCTAssertTrue(
            waitForPositiveWaveformPeakCount(timelinePanel, timeout: 15),
            "Waveform cache did not become resident; value=\(String(describing: timelinePanel.value))"
        )

        let pencil = app.buttons["button.video.editSubtitle"].firstMatch
        XCTAssertTrue(pencil.waitForExistence(timeout: 8), "Missing subtitle edit pencil")
        pencil.tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(
            keyboard.waitForExistence(timeout: 20),
            "Edit-mode proof requires the real software keyboard"
        )

        let trackpad = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier == %@ OR label == %@",
                "trackpad.timeline",
                "Timeline Trackpad"
            )
        ).firstMatch
        XCTAssertTrue(trackpad.waitForExistence(timeout: 12), "Missing edit-mode timeline trackpad")
        let beforeState = try XCTUnwrap(
            parseTimelineFrameState(String(describing: editorReady.value)),
            "Frame state disappeared before edit-mode drag"
        )
        let left = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.5))
        let right = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.5))
        left.press(
            forDuration: 0.05,
            thenDragTo: right,
            withVelocity: .fast,
            thenHoldForDuration: 0
        )
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        let afterForwardState = try XCTUnwrap(
            parseTimelineFrameState(String(describing: editorReady.value)),
            "Frame state disappeared after forward edit-mode drag"
        )
        XCTAssertNotEqual(
            afterForwardState.current,
            beforeState.current,
            "100% edit-mode drag did not update the project frame"
        )
        right.press(
            forDuration: 0.05,
            thenDragTo: left,
            withVelocity: .fast,
            thenHoldForDuration: 0
        )
        RunLoop.current.run(until: Date().addingTimeInterval(0.35))
        XCTAssertTrue(keyboard.exists, "Edit-mode timeline drag dismissed the software keyboard")

        attach(
            XCUIScreen.main.screenshot(),
            named: "how-to-edit-mode-timeline-drag-100-percent"
        )
        let observation = XCTAttachment(
            string: [
                "project=\(projectName)",
                "zoom_percent=100",
                "before_frame=\(beforeState.current)",
                "after_forward_frame=\(afterForwardState.current)",
                "total_frames=\(openState.total)",
                "keyboard_visible=\(keyboard.exists)"
            ].joined(separator: "\n")
        )
        observation.name = "how-to-edit-mode-100-percent-waveform-drag"
        observation.lifetime = .keepAlways
        add(observation)
    }

    /// Physical-device editor RETIME lane.
    ///
    /// The 657 cycle could not verify "editor retime drag suppresses the
    /// viewport-index rebuild" because no lane ever performed a retime RELEASE
    /// on the representative project — the existing lanes only open the project
    /// and drag the playhead, so `rebuild_reason` / `cache_instance` never had a
    /// retime window to describe.
    ///
    /// This drags a real subtitle boundary and releases it, leaving the
    /// app-container `subtitle_editor_viewport_index_incremental_spliced` /
    /// `subtitle_editor_viewport_index_rebuild_suppressed` rows (which carry
    /// `cache_instance`, `rebuild_reason` and `rebuild_reason_histogram`) inside
    /// a recorded gesture window. The XCTest runner cannot read the app sandbox
    /// on a physical device, so the numeric verdict stays a host-side audit of
    /// those rows; this lane proves the gesture happened and scopes the window.
    @MainActor
    func testPhysicalHowToFilterSubtitleRetimeDragLeavesViewportIndexEvidence() throws {
        let app = XCUIApplication()
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_FORCE_PROJECT_BROWSER_PRESENT_ONLY"] = "1"
        app.launchEnvironment["AISS_PROOF_SESSION_LOG_RESET"] = "1"
        app.launchEnvironment["TAPTION_TIMELINE_DRAG_TRACE"] = "1"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        installSystemDialogAllowMonitor()
        app.launch()

        let projectName = ProcessInfo.processInfo.environment["TAPTION_UI_TEST_PROJECT_NAME"]
            ?? "How-to-Filter-Your-Ideal-Type-A-Married-Person-s-Guide-mp4"
        let browser = app.descendants(matching: .any)["sheet.project_browser"].firstMatch
        XCTAssertTrue(browser.waitForExistence(timeout: 20), "Managed project browser did not present")
        let row = try XCTUnwrap(
            findManagedProjectRow(named: projectName, in: app, browser: browser),
            "Named physical project is missing from the managed browser: \(projectName)"
        )
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        let editorReady = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(
            editorReady.waitForExistence(timeout: 25),
            "Editor did not become queryable before the retime drag"
        )
        let openState = try requirePositiveTimelineFrameState(
            editorReady,
            step: "how-to-retime-open"
        )

        let timelinePanel = app.descendants(matching: .any)["panel.timeline"].firstMatch
        XCTAssertTrue(timelinePanel.waitForExistence(timeout: 8), "Timeline panel is missing before retime")
        XCTAssertTrue(
            waitForPositiveWaveformPeakCount(timelinePanel, timeout: 20),
            "Waveform cache did not become resident before the retime drag; "
                + "value=\(String(describing: timelinePanel.value))"
        )

        // A boundary handle only exists while a subtitle is selected — and a
        // selection RESTORED with the project can publish its handle far
        // outside the viewport (660: handle existed, hittable=false, drag
        // aborted). Select through the product's own tile touch, preferring a
        // tile that lies FULLY inside the viewport so its end handle owns a
        // valid on-screen activation point, then nudge the playhead-following
        // strip when the handle still resolves off screen.
        var handle = subtitleBoundaryEndHandle(in: app)
        _ = handle.waitForExistence(timeout: 6)
        // D-3 (663): every boundary-handle frame read below is captured as a
        // timestamp-bracketed join snapshot and DECIDED from that snapshot, so
        // a stale resident-page frame is attributable against the app JSONL
        // (see the join contract in XCUITestSystemDialogHandling.swift).
        var joinTrail: [TaptionHandleQuerySnapshot] = []
        func recordedBoundarySnapshot(_ label: String) -> TaptionHandleQuerySnapshot {
            let snapshot = captureHandleQuerySnapshot(
                handle,
                identifier: "handle.diamond.end|handle.subtitle_arrow.end",
                label: label
            )
            joinTrail.append(snapshot)
            return snapshot
        }
        var handleSnapshot = recordedBoundarySnapshot("restored_handle")
        var alignmentAudit: [String] = [
            "restored_handle="
                + (handleSnapshot.exists ? NSCoder.string(for: handleSnapshot.frame) : "missing")
        ]
        if !snapshotCenterIsInsideViewport(handleSnapshot, app: app) {
            let viewport = app.frame.insetBy(dx: 8, dy: 8)
            let tiles = app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "tile.subtitle_segment."))
                .allElementsBoundByIndex
            let fullyVisibleTiles = tiles.filter { tile in
                guard tile.exists else { return false }
                let frame = tile.frame
                // 24 pt of right margin keeps the END handle itself inside the
                // viewport, not just the tile body.
                return frame.width > 8 && frame.height > 4
                    && viewport.contains(CGPoint(x: frame.minX, y: frame.midY))
                    && viewport.contains(CGPoint(x: frame.maxX + 24, y: frame.midY))
            }
            alignmentAudit.append(
                "fully_visible_tiles=\(fullyVisibleTiles.count) of=\(tiles.count)"
            )
            for (index, tile) in fullyVisibleTiles.prefix(4).enumerated() {
                tile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                RunLoop.current.run(until: Date().addingTimeInterval(0.4))
                handle = subtitleBoundaryEndHandle(in: app)
                handleSnapshot = recordedBoundarySnapshot("tile_tap[\(index)]")
                alignmentAudit.append(
                    "tile_tap[\(index)] tile=\(NSCoder.string(for: tile.frame)) handle="
                        + (handleSnapshot.exists ? NSCoder.string(for: handleSnapshot.frame) : "missing")
                )
                if snapshotCenterIsInsideViewport(handleSnapshot, app: app) { break }
            }
        }
        // Scroll alignment: the strip viewport follows the playhead, so a
        // bounded global-canvas seek toward the handle's side pulls an
        // off-screen handle into view without touching zoom.
        if handleSnapshot.exists, !snapshotCenterIsInsideViewport(handleSnapshot, app: app) {
            for nudge in 1...3 {
                guard let liveState = parseTimelineFrameState(
                    String(describing: editorReady.value)
                ), liveState.total > 0 else {
                    alignmentAudit.append("nudge[\(nudge)]: frame_state_unreadable")
                    break
                }
                let fraction = Double(liveState.current) / Double(liveState.total)
                let direction: Double = handleSnapshot.midX >= app.frame.midX ? 1 : -1
                let target = CGFloat(
                    min(0.99, max(0.01, fraction + direction * 0.05 * Double(nudge)))
                )
                let seekStart = editorReady.coordinate(
                    withNormalizedOffset: CGVector(
                        dx: max(0.005, min(0.995, target - CGFloat(direction) * 0.02)),
                        dy: 0.5
                    )
                )
                let seekEnd = editorReady.coordinate(
                    withNormalizedOffset: CGVector(dx: target, dy: 0.5)
                )
                seekStart.press(forDuration: 0.05, thenDragTo: seekEnd)
                RunLoop.current.run(until: Date().addingTimeInterval(0.6))
                handle = subtitleBoundaryEndHandle(in: app)
                handleSnapshot = recordedBoundarySnapshot("nudge[\(nudge)]")
                alignmentAudit.append(
                    "nudge[\(nudge)] canvas_dx=\(target) handle="
                        + (handleSnapshot.exists ? NSCoder.string(for: handleSnapshot.frame) : "missing")
                )
                if snapshotCenterIsInsideViewport(handleSnapshot, app: app) { break }
            }
        }
        let alignmentAttachment = XCTAttachment(
            string: alignmentAudit.joined(separator: "\n")
        )
        alignmentAttachment.name = "how-to-retime-handle-viewport-alignment"
        alignmentAttachment.lifetime = .keepAlways
        add(alignmentAttachment)
        // Attach the alignment-phase join trail BEFORE the asserts below so
        // the evidence survives a continueAfterFailure=false abort; the
        // drag-phase queries start a fresh trail.
        attachHandleQueryJoinTrail(
            joinTrail,
            in: app,
            name: "how-to-retime-handle-alignment-join"
        )
        joinTrail.removeAll()

        XCTAssertTrue(
            handle.waitForExistence(timeout: 8),
            "No subtitle boundary handle became available for the retime drag "
                + "(handle.diamond.end / handle.subtitle_arrow.end); "
                + alignmentAudit.joined(separator: " | ")
        )
        handleSnapshot = recordedBoundarySnapshot("before_drag")
        if !snapshotCenterIsInsideViewport(handleSnapshot, app: app) {
            attachHandleQueryJoinTrail(
                joinTrail,
                in: app,
                name: "how-to-retime-handle-drag-join"
            )
            let window = app.windows.firstMatch
            XCTFail(
                "how-to-retime-boundary-handle: handle never entered the "
                    + "viewport, so no valid activation point exists; if the "
                    + "frame below is inside the app rect this is a PRODUCT "
                    + "accessibility-placement defect. "
                    + "frame=" + (handleSnapshot.exists ? NSCoder.string(for: handleSnapshot.frame) : "missing") + " "
                    + "appFrame=\(NSCoder.string(for: app.frame)) "
                    + "windowFrame=\(NSCoder.string(for: window.exists ? window.frame : app.frame)) "
                    + alignmentAudit.joined(separator: " | ")
            )
        }
        assertDragPrecondition(handle, in: app, step: "how-to-retime-boundary-handle")

        let beforeHandleFrame = handleSnapshot.frame
        let beforeState = try XCTUnwrap(
            parseTimelineFrameState(String(describing: editorReady.value)),
            "Frame state disappeared before the retime drag"
        )

        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let gestureStartedAt = isoFormatter.string(from: Date())
        let gestureStartedUptime = ProcessInfo.processInfo.systemUptime

        // Drag toward screen center so the retime never leaves the viewport.
        let dragOffsetX: CGFloat = beforeHandleFrame.midX < app.frame.midX ? 72 : -72
        let dragStart = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        dragStart.press(
            forDuration: 0.14,
            thenDragTo: dragStart.withOffset(CGVector(dx: dragOffsetX, dy: 0)),
            withVelocity: .slow,
            thenHoldForDuration: 0
        )
        let releasedUptime = ProcessInfo.processInfo.systemUptime

        // D-3 (663): the post-release settle poll is where a resident page
        // lagging the live offset would surface as a stale/jumping frame, so
        // every changed observation is recorded with its query bracket.
        handle = subtitleBoundaryEndHandle(in: app)
        let firstPostDragSnapshot = recordedBoundarySnapshot("post_drag[0]")
        var movedFrame = firstPostDragSnapshot.exists
            ? firstPostDragSnapshot.frame
            : beforeHandleFrame
        let moveDeadline = Date().addingTimeInterval(6)
        var postDragPollIndex = 1
        while Date() < moveDeadline {
            let refreshed = captureHandleQuerySnapshot(
                subtitleBoundaryEndHandle(in: app),
                identifier: "handle.diamond.end|handle.subtitle_arrow.end",
                label: "post_drag[\(postDragPollIndex)]"
            )
            postDragPollIndex += 1
            recordHandleObservationIfChanged(refreshed, into: &joinTrail)
            if refreshed.exists {
                movedFrame = refreshed.frame
                if abs(movedFrame.midX - beforeHandleFrame.midX) > 2 {
                    appendTerminalHandleObservation(refreshed, into: &joinTrail)
                    break
                }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        let settledAt = isoFormatter.string(from: Date())
        attachHandleQueryJoinTrail(
            joinTrail,
            in: app,
            name: "how-to-retime-handle-drag-join"
        )

        XCTAssertGreaterThan(
            abs(movedFrame.midX - beforeHandleFrame.midX),
            2,
            "The retime drag did not move the subtitle boundary: "
                + "before=\(NSCoder.string(for: beforeHandleFrame)) "
                + "after=\(NSCoder.string(for: movedFrame))"
        )
        let afterState = try XCTUnwrap(
            parseTimelineFrameState(String(describing: editorReady.value)),
            "Frame state disappeared after the retime drag"
        )

        attach(XCUIScreen.main.screenshot(), named: "how-to-retime-drag-released")
        let observation = XCTAttachment(
            string: [
                "project=\(projectName)",
                "total_frames=\(openState.total)",
                "before_frame=\(beforeState.current)",
                "after_frame=\(afterState.current)",
                "before_handle=\(NSCoder.string(for: beforeHandleFrame))",
                "after_handle=\(NSCoder.string(for: movedFrame))",
                "drag_offset_x=\(dragOffsetX)",
                "gesture_started_at=\(gestureStartedAt)",
                "gesture_settled_at=\(settledAt)",
                "gesture_action_ms=\(Int((releasedUptime - gestureStartedUptime) * 1_000))",
                "settle_ms=\(Int((ProcessInfo.processInfo.systemUptime - releasedUptime) * 1_000))",
                // Host-side audit contract for this window:
                "audit_events=subtitle_editor_viewport_index_incremental_spliced,"
                    + "subtitle_editor_viewport_index_rebuild_suppressed",
                "audit_fields=cache_instance,rebuild_reason,rebuild_reason_histogram,"
                    + "installed_index_generation"
            ].joined(separator: "\n")
        )
        observation.name = "how-to-retime-viewport-index-window"
        observation.lifetime = .keepAlways
        add(observation)
    }

    /// The subtitle boundary retime handle. Newer layouts publish the diamond
    /// handle; older ones publish the arrow handle.
    private func subtitleBoundaryEndHandle(in app: XCUIApplication) -> XCUIElement {
        let diamond = app.descendants(matching: .any)["handle.diamond.end"].firstMatch
        if diamond.exists { return diamond }
        return app.descendants(matching: .any)["handle.subtitle_arrow.end"].firstMatch
    }

    /// One-time physical-device setup for the warm-cache benchmark. The app is
    /// deliberately kept alive without accessibility polling while the
    /// background waveform extractor finishes and stores the exact NLE
    /// composition peaks in the project's asset directory.
    @MainActor
    func testPhysicalHowToFilterProjectWaveformCacheSeed() throws {
        let app = XCUIApplication()
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_FORCE_PROJECT_BROWSER_PRESENT_ONLY"] = "1"
        app.launchEnvironment["AISS_PROOF_SESSION_LOG_RESET"] = "1"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        installSystemDialogAllowMonitor()
        app.launch()

        let browser = app.descendants(matching: .any)["sheet.project_browser"].firstMatch
        XCTAssertTrue(browser.waitForExistence(timeout: 20), "Managed project browser did not present")
        let projectName = ProcessInfo.processInfo.environment["TAPTION_UI_TEST_PROJECT_NAME"]
            ?? "How-to-Filter-Your-Ideal-Type-A-Married-Person-s-Guide-mp4"
        let row = try XCTUnwrap(
            findManagedProjectRow(named: projectName, in: app, browser: browser),
            "Exact named physical project is missing from the managed browser: \(projectName)"
        )
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        let editorReady = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(
            editorReady.waitForExistence(timeout: 25),
            "Editor did not become queryable while seeding waveform cache"
        )
        let openState = try requirePositiveTimelineFrameState(
            editorReady,
            step: "how-to-waveform-cache-seed-open"
        )

        let seedStarted = ProcessInfo.processInfo.systemUptime
        RunLoop.current.run(until: Date().addingTimeInterval(55))
        XCTAssertEqual(app.state, .runningForeground, "App exited while seeding waveform cache")
        attach(XCUIScreen.main.screenshot(), named: "how-to-waveform-cache-seed")
        let observation = XCTAttachment(
            string: [
                "project=\(projectName)",
                "waited_ms=\(Int((ProcessInfo.processInfo.systemUptime - seedStarted) * 1_000))",
                "total_frames=\(openState.total)"
            ].joined(separator: "\n")
        )
        observation.name = "how-to-waveform-cache-seed"
        observation.lifetime = .keepAlways
        add(observation)
    }

    /// Benchmarks the owner's preserved project while the subtitle editor owns
    /// a real software keyboard. The project is opened read-only; the gesture
    /// changes only the playhead and therefore does not create an autosave.
    @MainActor
    func testPhysicalHowToFilterSoftwareKeyboardEditDragBenchmark() throws {
        try runPhysicalHowToFilterEditDragBenchmark(mode: .softwareKeyboard)
    }

    /// Same benchmark with an actually connected external keyboard. This test
    /// fails closed when the iPad does not report the hardware-keyboard layout;
    /// a forced layout or missing software keyboard is not accepted as proof.
    @MainActor
    func testPhysicalHowToFilterExternalKeyboardEditDragBenchmark() throws {
        try runPhysicalHowToFilterEditDragBenchmark(mode: .externalKeyboard)
    }

    @MainActor
    func testProjectBrowserRowTapOpensSavedPhotosProject() throws {
        attachLifecycle(stage: "photos_browser_before_app_launch")
        let app = launchPhotosProjectBrowserFixture()
        attachLifecycle(stage: "photos_browser_after_app_launch", app: app)

        let browser = app.descendants(matching: .any)["sheet.project_browser"].firstMatch
        XCTAssertTrue(browser.waitForExistence(timeout: 45), "Photos project browser fixture did not present")
        let row = app.descendants(matching: .any)["button.project_browser.0"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Seeded Photos-backed project row is missing")
        XCTAssertTrue(
            row.label.contains("Taption Photos Project Browser Fixture"),
            "Unexpected Photos-backed project row: \(row.label)"
        )
        attach(XCUIScreen.main.screenshot(), named: "project-browser-photos-row")

        row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))

        let editorReady = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(editorReady.waitForExistence(timeout: 20), "Photos project did not reach the editor")
        let frameLabel = resolveVideoFrameLabel(in: app)
        XCTAssertTrue(frameLabel.waitForExistence(timeout: 12), "Photos project frame seam is missing")
        let totalFrames = waitForPositiveTotalFrames(frameLabel, timeout: 15)
        XCTAssertNotNil(totalFrames, "Photos-backed project media did not reattach")

        let initialFrame = parseCurrentFrame(frameLabel.label) ?? 0
        let playButton = app.descendants(matching: .any)["button.video.playPause"].firstMatch
        XCTAssertTrue(playButton.waitForExistence(timeout: 5), "Photos project play button is missing")
        playButton.tap()
        let deadline = Date().addingTimeInterval(5)
        var advancedFrame = initialFrame
        while Date() < deadline, advancedFrame <= initialFrame {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            advancedFrame = parseCurrentFrame(frameLabel.label) ?? advancedFrame
        }
        XCTAssertGreaterThan(
            advancedFrame,
            initialFrame,
            "Photos-backed project loaded but its playhead did not advance"
        )
        attach(XCUIScreen.main.screenshot(), named: "project-browser-photos-opened")
        attachLifecycle(stage: "photos_browser_project_opened", app: app)
    }

    @MainActor
    func testPhotosProjectCanApplyVoiceFilter() throws {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allowPhotos = springboard.buttons.matching(NSPredicate(
            format: "label IN %@", ["전체 접근 허용", "Allow Full Access", "Allow Access to All Photos"]
        )).firstMatch
        if allowPhotos.exists { allowPhotos.tap() }
        let app = launchProjectFixture()
        let editorReady = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(editorReady.waitForExistence(timeout: 30), "Editor did not load before Photos import")
        let openPhotos = app.descendants(matching: .any)["button.openVideo"].firstMatch
        XCTAssertTrue(openPhotos.waitForExistence(timeout: 10), "Open Video button is missing")
        openPhotos.tap()

        let pickerCancel = app.buttons.matching(
            NSPredicate(format: "label == %@ OR label == %@", "Cancel", "취소")
        ).firstMatch
        if allowPhotos.waitForExistence(timeout: 3) {
            allowPhotos.tap()
            _ = allowPhotos.waitForNonExistence(timeout: 5)
            // Granting full access closes the transitional permission UI on
            // recent runtimes. Reopen PHPicker when that transition consumed
            // the original Open Video tap.
            if !pickerCancel.waitForExistence(timeout: 2) {
                openPhotos.tap()
            }
        }
        XCTAssertTrue(pickerCancel.waitForExistence(timeout: 15), "Photos picker did not present")
        let firstVideo = app.images["PXGGridLayout-Info"].firstMatch
        XCTAssertTrue(firstVideo.waitForExistence(timeout: 15), "Photos picker has no selectable video")
        tapElementCenter(firstVideo, in: app)

        let doneButton = app.buttons.matching(
            NSPredicate(format: "label == %@ OR label == %@", "Done", "완료")
        ).firstMatch
        if doneButton.waitForExistence(timeout: 3) {
            XCTAssertTrue(doneButton.isEnabled, "Photos picker Done button stayed disabled")
            doneButton.tap()
        }
        XCTAssertTrue(pickerCancel.waitForNonExistence(timeout: 30), "Photos picker did not dismiss")
        XCTAssertTrue(editorReady.waitForExistence(timeout: 30), "Photos video did not return to the editor")
        let frameLabel = resolveVideoFrameLabel(in: app)
        XCTAssertNotNil(
            waitForPositiveTotalFrames(frameLabel, timeout: 30),
            "Photos video did not publish a positive frame count"
        )

        print("NSF922V001 hierarchy before Auto Caption: \(app.debugDescription)")
        let menu = app.descendants(matching: .any)["button.stt_recognition"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10), "Auto Caption menu is missing")
        tapElementCenter(menu, in: app)

        let popup = app.descendants(matching: .any)["popup.waveform_vad_run"].firstMatch
        XCTAssertTrue(popup.waitForExistence(timeout: 10), "Auto Caption popup did not open")
        let scroll = popup.scrollViews.firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 5), "Auto Caption scroll view is missing")
        let vad = app.buttons["button.video_analysis.tab.vad"].firstMatch
        XCTAssertTrue(vad.waitForExistence(timeout: 5), "VAD tab is missing")
        vad.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        let engine = app.descendants(matching: .any)[
            "toggle.audio_enhancement.webrtc-audio-processing"
        ].firstMatch
        for _ in 0..<20 where !scroll.frame.insetBy(dx: 2, dy: 2).contains(engine.frame) {
            scroll.swipeUp()
        }
        XCTAssertTrue(engine.waitForExistence(timeout: 5), "Voice filter engine toggle is missing")
        if (engine.value as? String)?.lowercased() != "on" {
            tapElementCenter(engine, in: app)
        }

        let applyFilter = app.descendants(matching: .any)[
            "toggle.audio_enhancement.apply_filter"
        ].firstMatch
        for _ in 0..<20 where !scroll.frame.insetBy(dx: 2, dy: 2).contains(applyFilter.frame) {
            scroll.swipeUp()
        }
        XCTAssertTrue(applyFilter.waitForExistence(timeout: 5), "Apply voice filter toggle is missing")
        if (applyFilter.value as? String)?.lowercased() == "on" {
            tapElementCenter(applyFilter, in: app)
        }
        XCTAssertTrue(applyFilter.isEnabled, "Photos video did not enable voice filtering")
        applyFilter.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        let progress = app.descendants(matching: .any)["progress.audio_enhancement"].firstMatch
        XCTAssertEqual((applyFilter.value as? String)?.lowercased(), "on")
        XCTAssertFalse(progress.waitForExistence(timeout: 2), "Apply voice filter started processing before VAD")

        let startVAD = app.descendants(matching: .any)["button.waveform_vad_run.start"].firstMatch
        for _ in 0..<20 where !startVAD.isHittable { scroll.swipeDown() }
        XCTAssertTrue(startVAD.isHittable, "VAD start button is not reachable")
        startVAD.tap()
        XCTAssertFalse(popup.waitForExistence(timeout: 5), "VAD start did not dismiss the popup")
        XCTAssertFalse(
            app.debugDescription.contains("Open a local video before running Noise Filter."),
            "Photos video was rejected by the former local-file-only guard"
        )
        XCTAssertTrue(menu.waitForExistence(timeout: 10), "Auto Caption menu disappeared after VAD start")
        XCTAssertEqual(app.state, .runningForeground, "App exited during voice filtering")
        attach(XCUIScreen.main.screenshot(), named: "photos-project-voice-filter-started-by-vad")
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "photos-project-voice-filter-accessibility"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
    }

    /// NSF922V001 Files manifest: one exact filename per line. The file must be
    /// staged in the system document picker; AISS_PRELOAD_VIDEO_PATH is not a
    /// Files import and is deliberately not used here.
    @MainActor
    func testNSF922V001FilesVoiceFilterUsesExplicitVADOrStartAll() throws {
        let names = try nsf922ManifestEntries(
            environmentKey: "TAPTION_UI_TEST_NSF922V001_FILES_MANIFEST",
            source: "files"
        )
        try runNSF922FixtureMatrix(
            fixtures: names.map { name in
                NSF922Fixture(source: "files", expectedName: name, expectedIdentifier: nil, pickerIndex: nil)
            }
        )
    }

    /// NSF922V001 Photos manifest: twelve tab-separated rows of
    /// `<localIdentifier><TAB><displayName><TAB><pickerIndex>`. The test proves
    /// the selected source by matching both the post-import filename and the
    /// local identifier published by `photo_video_open_requested`.
    @MainActor
    func testNSF922V001PhotosVoiceFilterUsesExplicitVADOrStartAll() throws {
        let entries = try nsf922PhotosManifestEntries(
            environmentKey: "TAPTION_UI_TEST_NSF922V001_PHOTOS_MANIFEST",
            source: "photos"
        )
        try runNSF922FixtureMatrix(
            fixtures: entries.enumerated().map { index, entry in
                NSF922Fixture(
                    source: "photos",
                    expectedName: entry.displayName,
                    expectedIdentifier: entry.localIdentifier,
                    pickerIndex: entry.pickerIndex
                )
            }
        )
    }

    @MainActor
    func testCombinedCutAnalysisKeepsPlaybackAdvancing() throws {
        let app = launchProjectFixture()
        app.setValue(false, forKey: "idleAnimationWaitEnabled")
        let editorReady = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(editorReady.waitForExistence(timeout: 30), "Editor did not load")

        let frameLabel = resolveVideoFrameLabel(in: app)
        XCTAssertNotNil(
            waitForPositiveTotalFrames(frameLabel, timeout: 20),
            "Video did not publish a positive frame count"
        )

        print("NSF922V001 hierarchy before Auto Caption: \(app.debugDescription)")
        let menu = app.descendants(matching: .any)["button.stt_recognition"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10), "Auto Caption menu is missing")
        menu.tap()
        let popup = app.descendants(matching: .any)["popup.waveform_vad_run"].firstMatch
        XCTAssertTrue(popup.waitForExistence(timeout: 10), "Auto Caption popup did not open")

        func setGate(tabID: String, toggleID: String, enabled: Bool) {
            let tab = app.buttons[tabID].firstMatch
            XCTAssertTrue(tab.waitForExistence(timeout: 5), "Missing tab \(tabID)")
            tapElementCenter(tab, in: app)
            let toggle = app.buttons[toggleID].firstMatch
            XCTAssertTrue(toggle.waitForExistence(timeout: 5), "Missing gate \(toggleID)")
            if ((toggle.value as? String)?.lowercased() == "on") != enabled {
                tapElementCenter(toggle, in: app)
            }
            XCTAssertEqual(
                (toggle.value as? String)?.lowercased(),
                enabled ? "on" : "off",
                "Gate did not reach the requested state: \(toggleID)"
            )
        }

        setGate(
            tabID: "button.video_analysis.tab.auto_caption",
            toggleID: "toggle.auto_caption_menu.auto_caption",
            enabled: false
        )
        setGate(
            tabID: "button.video_analysis.tab.vad",
            toggleID: "toggle.auto_caption_menu.vad",
            enabled: false
        )
        setGate(
            tabID: "button.video_analysis.tab.speaker",
            toggleID: "toggle.auto_caption_menu.speaker_recognition",
            enabled: false
        )
        setGate(
            tabID: "button.video_analysis.tab.cut",
            toggleID: "toggle.auto_caption_menu.cut_analysis",
            enabled: true
        )

        let precisionIncrease = app.buttons["button.clip_analysis.precision.increase"].firstMatch
        XCTAssertTrue(precisionIncrease.waitForExistence(timeout: 5), "Cut precision control is missing")
        for _ in 0..<20 where precisionIncrease.isEnabled {
            tapElementCenter(precisionIncrease, in: app)
        }

        let runPlan = app.descendants(matching: .any)["text.auto_caption_menu.run_plan"].firstMatch
        XCTAssertTrue(runPlan.waitForExistence(timeout: 5), "Combined run plan is missing")
        XCTAssertTrue(
            runPlan.label.contains("Cut Analysis"),
            "Combined run plan did not include Cut Analysis: \(runPlan.label)"
        )
        attach(XCUIScreen.main.screenshot(), named: "combined-cut-analysis-plan")

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.08)).tap()
        XCTAssertFalse(popup.waitForExistence(timeout: 3), "Auto Caption popup did not dismiss")

        let playButton = app.buttons["button.video.playPause"].firstMatch
        XCTAssertTrue(playButton.waitForExistence(timeout: 5), "Play button is missing")
        tapElementCenter(playButton, in: app)
        let playbackDeadline = Date().addingTimeInterval(3)
        while Date() < playbackDeadline, playButton.label != "Pause" {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTAssertEqual(playButton.label, "Pause", "Playback did not start")

        tapElementCenter(menu, in: app)
        XCTAssertTrue(popup.waitForExistence(timeout: 5), "Auto Caption popup did not reopen")
        XCTAssertEqual(playButton.label, "Pause", "Opening Auto Caption stopped playback")
        let start = app.buttons["button.auto_caption_menu.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 5), "Combined Start button is missing")
        XCTAssertTrue(start.isEnabled, "Combined Start button is disabled")
        let frameBeforeRun = parseCurrentFrame(frameLabel.label) ?? 0
        tapElementCenter(start, in: app)
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        XCTAssertFalse(popup.exists, "Combined run did not start")

        var frames: [Int] = []
        var playbackLabels: [String] = []
        var stagnantSamples = 0
        var maximumStagnantSamples = 0
        for _ in 0..<8 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            if let frame = parseCurrentFrame(frameLabel.label) {
                if frame == frames.last {
                    stagnantSamples += 1
                    maximumStagnantSamples = max(maximumStagnantSamples, stagnantSamples)
                } else {
                    stagnantSamples = 0
                }
                frames.append(frame)
            }
            playbackLabels.append(playButton.label)
        }

        let summary = XCTAttachment(
            string: [
                "run_plan=Cut Analysis",
                "frame_before_run=\(frameBeforeRun)",
                "frames=\(frames.map(String.init).joined(separator: ","))",
                "maximum_stagnant_samples=\(maximumStagnantSamples)",
                "playback_labels=\(playbackLabels.joined(separator: ","))"
            ].joined(separator: "\n")
        )
        summary.name = "combined-cut-analysis-playback-series"
        summary.lifetime = .keepAlways
        add(summary)
        attach(XCUIScreen.main.screenshot(), named: "combined-cut-analysis-playback-continuing")

        XCTAssertTrue(
            playbackLabels.allSatisfy { $0 == "Pause" },
            "Playback left the playing state during Cut Analysis: \(playbackLabels)"
        )
        XCTAssertGreaterThanOrEqual(frames.count, 7, "Too few frame samples: \(frames)")
        XCTAssertGreaterThan(
            frames.last ?? frameBeforeRun,
            frameBeforeRun,
            "Playback stopped advancing during the combined Cut Analysis run: \(frames)"
        )
        XCTAssertLessThanOrEqual(
            maximumStagnantSamples,
            5,
            "Playback stalled for more than one second during Cut Analysis: \(frames)"
        )
        tapElementCenter(menu, in: app)
        if popup.waitForExistence(timeout: 3) {
            let stop = app.buttons["button.auto_caption_menu.stop"].firstMatch
            if stop.isEnabled {
                tapElementCenter(stop, in: app)
            }
        }
    }

    // MARK: - NSF922V001 controlled audio-filter matrix

    private func nsf922ManifestEntries(
        environmentKey: String,
        source: String
    ) throws -> [String] {
        guard let rawPath = ProcessInfo.processInfo.environment[environmentKey],
              !rawPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw XCTSkip(
                "Harness precondition unmet — provide \(environmentKey) with 12 controlled \(source) fixtures"
            )
        }
        let manifestURL = URL(fileURLWithPath: rawPath)
        guard FileManager.default.fileExists(atPath: manifestURL.path) else {
            let message = "NSF922V001 required \(source) manifest is unreachable at \(manifestURL.path)"
            XCTFail(message)
            throw NSError(domain: "NSF922V001Harness", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: message])
        }
        let entries = try String(contentsOf: manifestURL, encoding: .utf8)
            .split(whereSeparator: { $0.isNewline })
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
        guard entries.count == 12 else {
            let message = "NSF922V001 required \(source) manifest must contain exactly 12 fixtures; found \(entries.count)"
            XCTFail(message)
            throw NSError(domain: "NSF922V001Harness", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: message])
        }
        return entries
    }

    private func nsf922PhotosManifestEntries(
        environmentKey: String,
        source: String
    ) throws -> [(localIdentifier: String, displayName: String, pickerIndex: Int)] {
        let lines = try nsf922ManifestEntries(environmentKey: environmentKey, source: source)
        return try lines.enumerated().map { index, line in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard fields.count == 3, let pickerIndex = Int(fields[2]), pickerIndex >= 0 else {
                let message = "NSF922V001 Photos manifest row \(index + 1) must be <localIdentifier><TAB><displayName><TAB><pickerIndex>"
                XCTFail(message)
                throw NSError(domain: "NSF922V001Harness", code: 3,
                              userInfo: [NSLocalizedDescriptionKey: message])
            }
            let localIdentifier = String(fields[0]).trimmingCharacters(in: .whitespacesAndNewlines)
            let displayName = String(fields[1]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !localIdentifier.isEmpty, !displayName.isEmpty else {
                let message = "NSF922V001 Photos manifest row \(index + 1) has an empty identifier or display name"
                XCTFail(message)
                throw NSError(domain: "NSF922V001Harness", code: 4,
                              userInfo: [NSLocalizedDescriptionKey: message])
            }
            return (localIdentifier: localIdentifier, displayName: displayName, pickerIndex: pickerIndex)
        }
    }

    private func runNSF922FixtureMatrix(fixtures: [NSF922Fixture]) throws {
        executionTimeAllowance = 3_600
        guard fixtures.count == 12 else {
            let message = "NSF922V001 requires 12 fixtures; found \(fixtures.count)"
            XCTFail(message)
            throw NSError(domain: "NSF922V001Harness", code: 5,
                          userInfo: [NSLocalizedDescriptionKey: message])
        }

        let requestedStartIndex = Int(
            ProcessInfo.processInfo.environment["TAPTION_UI_TEST_NSF922V001_START_INDEX"] ?? "0"
        ) ?? 0
        guard fixtures.indices.contains(requestedStartIndex) else {
            let message = "NSF922V001 start index must be between 0 and 11; found \(requestedStartIndex)"
            XCTFail(message)
            throw NSError(domain: "NSF922V001Harness", code: 12,
                          userInfo: [NSLocalizedDescriptionKey: message])
        }

        var completedModes: [NSF922RunMode] = []
        for (index, fixture) in fixtures.enumerated().dropFirst(requestedStartIndex) {
            let mode: NSF922RunMode = index.isMultiple(of: 2) ? .vad : .startAll
            let engines = [["webrtc-audio-processing"], ["taption-clear-voice"],
                           ["webrtc-audio-processing", "taption-clear-voice"]][index % 3]
            let logURL = try nsf922LogURL(source: fixture.source, index: index)
            let app = launchNSF922EditorFixture(logURL: logURL)
            defer { app.terminate() }

            let editorReady = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
            XCTAssertTrue(
                editorReady.waitForExistence(timeout: 30),
                "NSF922V001 \(fixture.source) \(index + 1)/12 editor did not load"
            )

            var actualSourceName = ""
            var sourceIdentityProof = "unproved"
            if fixture.source == "photos", let pickerIndex = fixture.pickerIndex {
                let selection = try selectNSF922PhotosVideo(
                    at: pickerIndex,
                    expectedDisplayName: fixture.expectedName,
                    expectedIdentifier: fixture.expectedIdentifier ?? "",
                    in: app,
                    logURL: logURL
                )
                actualSourceName = selection.actualDisplayName
                sourceIdentityProof = selection.identityProof
            } else if fixture.source == "files" {
                actualSourceName = try selectNSF922FilesDocument(
                    named: fixture.expectedName,
                    in: app,
                    logURL: logURL
                )
                sourceIdentityProof = "screen_file_picker_selected_and_file_open_completed_log_matched"
            }
            let frameLabel = resolveVideoFrameLabel(in: app)
            XCTAssertNotNil(
                waitForPositiveTotalFrames(frameLabel, timeout: 30),
                "NSF922V001 \(fixture.source) \(index + 1)/12 video did not load"
            )

            print("NSF922V001 hierarchy before Auto Caption: \(app.debugDescription)")
        let menu = app.descendants(matching: .any)["button.stt_recognition"].firstMatch
            XCTAssertTrue(menu.waitForExistence(timeout: 10), "Auto Caption menu is missing")
            tapElementCenter(menu, in: app)
            let popup = app.descendants(matching: .any)["popup.waveform_vad_run"].firstMatch
            XCTAssertTrue(popup.waitForExistence(timeout: 10), "VAD popup did not open")
            let scroll = popup.scrollViews.firstMatch
            XCTAssertTrue(scroll.waitForExistence(timeout: 5), "VAD popup scroll view is missing")

            configureNSF922NoiseFilter(in: app, popup: popup, scroll: scroll, mode: mode, engines: engines)
            assertNSF922IntentOnlyDidNotRun(in: app, logURL: logURL, source: fixture.source, index: index)
            startNSF922Run(mode: mode, in: app, popup: popup, scroll: scroll)

            let completion = waitForNSF922Completion(
                at: logURL,
                mode: mode,
                timeout: 600
            )
            tapElementCenter(menu, in: app)
            XCTAssertTrue(popup.waitForExistence(timeout: 10), "VAD popup did not reopen after \(mode.rawValue)")
            let loadState = String(describing: popup.value ?? "")
            XCTAssertTrue(
                loadState.hasPrefix("loaded "),
                "NSF922V001 \(fixture.source) \(index + 1)/12 completion was not published in reopen state: \(loadState)"
            )

            let routeStatuses = completion.compactMap { event -> String? in
                guard event["event"] as? String == "audio_enhancement_playback_route" else { return nil }
                return event["status"] as? String
            }
            XCTAssertFalse(
                routeStatuses.contains("unavailable"),
                "NSF922V001 \(fixture.source) \(index + 1)/12 audio route became unavailable: \(routeStatuses)"
            )
            let actualRoutes = completion.compactMap { event -> String? in
                guard event["event"] as? String == "audio_enhancement_run_started" else { return nil }
                return event["engine_route"] as? String
            }
            XCTAssertEqual(actualRoutes, [engines.joined(separator: " -> ")])
            let completionEventNames = completion
                .compactMap { $0["event"] as? String }
                .joined(separator: ",")
            let report = XCTAttachment(
                string: [
                    "request=NSF922V001",
                    "source=\(fixture.source)",
                    "fixture_index=\(index + 1)/12",
                    "run_mode=\(mode.rawValue)",
                    "expected_identifier=\(fixture.expectedIdentifier ?? "not_applicable")",
                    "expected_display_name=\(fixture.expectedName)",
                    "actual_display_name=\(actualSourceName)",
                    "source_identity_proof=\(sourceIdentityProof)",
                    "requested_engines=\(engines.joined(separator: ","))",
                    "enabled_engine_raw_noise_level=5",
                    "actual_engine_routes=\(actualRoutes.joined(separator: ","))",
                    "intent_only_run_started=false",
                    "completion_events=\(completionEventNames)",
                    "reopen_state=\(loadState)",
                    "playback_route_statuses=\(routeStatuses.joined(separator: ","))",
                    "export_route_report=UI_matrix_does_not_execute_export;_original_audio_contract_covered_by_owner_regression"
                ].joined(separator: "\n")
            )
            report.name = "NSF922V001-\(fixture.source)-\(index + 1)-\(mode.rawValue)"
            report.lifetime = .keepAlways
            add(report)
            completedModes.append(mode)
        }

        let expectedModes = fixtures.indices.dropFirst(requestedStartIndex).map {
            $0.isMultiple(of: 2) ? NSF922RunMode.vad : .startAll
        }
        XCTAssertEqual(completedModes, expectedModes)
    }

    private func nsf922LogURL(source: String, index: Int) throws -> URL {
        let root = ProcessInfo.processInfo.environment["TAPTION_UI_TEST_NSF922V001_LOG_DIR"]
            .map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
                .appendingPathComponent("NSF922V001", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let url = root.appendingPathComponent("\(source)-\(index + 1).jsonl")
        try? FileManager.default.removeItem(at: url)
        return url
    }

    private func launchNSF922EditorFixture(logURL: URL) -> XCUIApplication {
        let app = XCUIApplication()
        app.applyTaptionTestDefaults()
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_PRELOAD_BUNDLED_SAMPLE"] = "1"
        app.launchEnvironment["AISS_MAX_PRELOAD_SEGMENTS"] = "40"
        app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "0"
        app.launchEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] = "premium"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_AUTOMATION_LOG_PATH"] = logURL.path
        installSystemDialogAllowMonitor()
        app.launch()
        return app
    }

    private func selectNSF922PhotosVideo(
        at index: Int,
        expectedDisplayName: String,
        expectedIdentifier: String,
        in app: XCUIApplication,
        logURL: URL
    ) throws -> (actualDisplayName: String, identityProof: String) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allowPhotos = springboard.buttons.matching(NSPredicate(
            format: "label IN %@", ["전체 접근 허용", "Allow Full Access", "Allow Access to All Photos"]
        )).firstMatch
        if allowPhotos.exists { allowPhotos.tap() }

        // PHPicker's accessibility enumeration can shift after earlier picks
        // even while PHAsset creation-date order stays unchanged. Treat the
        // manifest index as the first candidate, then prove the source from
        // the filename published by the app and probe neighbouring/all rows
        // when the picker order has moved.
        var candidateIndices = [index]
        for delta in 1...2 {
            candidateIndices.append(index + delta)
            if index >= delta { candidateIndices.append(index - delta) }
        }
        var attempted = Set<Int>()
        var actualDisplayName = ""
        var actualIdentifier = ""
        var displayNameMatches = false
        var identifierMatches = false
        var selectedIndex: Int?
        var availableCount = 0
        while let candidate = candidateIndices.first {
            candidateIndices.removeFirst()
            guard candidate >= 0, attempted.insert(candidate).inserted else { continue }

            let openPhotos = app.descendants(matching: .any)["button.openVideo"].firstMatch
            XCTAssertTrue(openPhotos.waitForExistence(timeout: 10), "Open Video button is missing")
            tapElementCenter(openPhotos, in: app)
            let pickerCancel = app.buttons.matching(
                NSPredicate(format: "label == %@ OR label == %@", "Cancel", "취소")
            ).firstMatch
            if allowPhotos.waitForExistence(timeout: 3) {
                allowPhotos.tap()
                _ = allowPhotos.waitForNonExistence(timeout: 5)
                // Granting full access closes the transitional permission UI
                // without presenting PHPicker on recent simulator runtimes.
                if !pickerCancel.waitForExistence(timeout: 2) {
                    tapElementCenter(openPhotos, in: app)
                }
            }
            XCTAssertTrue(pickerCancel.waitForExistence(timeout: 15), "Photos picker did not present")
            let videos = app.images.matching(identifier: "PXGGridLayout-Info")
            let deadline = Date().addingTimeInterval(20)
            while Date() < deadline, videos.count <= candidate {
                RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            }
            availableCount = videos.count
            if candidate >= availableCount {
                pickerCancel.tap()
                continue
            }
            let requestedEventCountBeforeSelection = nsf922AutomationEvents(at: logURL)
                .filter { $0["event"] as? String == "photo_video_open_requested" }
                .count
            tapElementCenter(videos.element(boundBy: candidate), in: app)

            let doneButton = app.buttons.matching(
                NSPredicate(format: "label == %@ OR label == %@", "Done", "완료")
            ).firstMatch
            if doneButton.waitForExistence(timeout: 3) {
                XCTAssertTrue(doneButton.isEnabled, "Photos picker Done button stayed disabled")
                doneButton.tap()
            }
            XCTAssertTrue(pickerCancel.waitForNonExistence(timeout: 30), "Photos picker did not dismiss")

            let filename = app.descendants(matching: .any)["label.video.filename"].firstMatch
            guard filename.waitForExistence(timeout: 30) else {
                let message = "Photos selection did not publish label.video.filename"
                XCTFail(message)
                throw NSError(domain: "NSF922V001Harness", code: 9,
                              userInfo: [NSLocalizedDescriptionKey: message])
            }
            actualDisplayName = filename.label
            displayNameMatches = nsf922DisplayNameExactlyMatches(
                actualDisplayName,
                expected: expectedDisplayName
            )
            let requested = waitForNSF922Event(
                named: "photo_video_open_requested",
                at: logURL,
                afterMatchingCount: requestedEventCountBeforeSelection,
                timeout: 15
            )
            actualIdentifier = requested?["local_identifier"] as? String ?? ""
            identifierMatches = actualIdentifier == expectedIdentifier
            if displayNameMatches && identifierMatches {
                selectedIndex = candidate
                break
            }
            if candidateIndices.isEmpty {
                candidateIndices.append(contentsOf: 0..<availableCount)
            }
        }
        let identityProof = displayNameMatches && identifierMatches
            ? "display_name_exact_match; identifier_exact_match"
            : "source_identity_mismatch"
        let proof = XCTAttachment(
            string: [
                "expected_identifier=\(expectedIdentifier)",
                "actual_identifier=\(actualIdentifier)",
                "expected_display_name=\(expectedDisplayName)",
                "actual_display_name=\(actualDisplayName)",
                "display_name_match=\(displayNameMatches)",
                "manifest_picker_index=\(index)",
                "selected_picker_index=\(selectedIndex.map(String.init) ?? "unproved")",
                "attempted_picker_indices=\(attempted.sorted().map(String.init).joined(separator: ","))",
                "photo_video_open_requested_log=\(!actualIdentifier.isEmpty)",
                "identifier_exact_match=\(identifierMatches)"
            ].joined(separator: "\n")
        )
        proof.name = "NSF922V001-photos-\(index + 1)-source-identity"
        proof.lifetime = .keepAlways
        add(proof)
        XCTAssertTrue(
            displayNameMatches,
            "Photos picker source did not match manifest display name: expected=\(expectedDisplayName), actual=\(actualDisplayName)"
        )
        XCTAssertEqual(
            actualIdentifier,
            expectedIdentifier,
            "Photos picker source identifier did not match the manifest"
        )
        return (actualDisplayName: actualDisplayName, identityProof: identityProof)
    }

    private func selectNSF922FilesDocument(
        named expectedName: String,
        in app: XCUIApplication,
        logURL: URL
    ) throws -> String {
        let openFiles = app.descendants(matching: .any)["button.openFiles"].firstMatch
        guard openFiles.waitForExistence(timeout: 10) else {
            let message = "Files screen-import button.openFiles is unavailable"
            XCTFail(message)
            throw NSError(domain: "NSF922V001Harness", code: 10,
                          userInfo: [NSLocalizedDescriptionKey: message])
        }
        var pickerApps: [XCUIApplication] = []
        for attempt in 0..<3 where pickerApps.isEmpty {
            if attempt > 0 {
                XCTAssertTrue(openFiles.waitForExistence(timeout: 5), "Files import button disappeared before retry")
            }
            tapElementCenter(openFiles, in: app)
            pickerApps = waitForNSF922DocumentPicker(primary: app, timeout: 15)
                .filter { nsf922DocumentPickerChromeExists(in: $0) }
        }
        guard !pickerApps.isEmpty else {
            let message = "Files document picker did not present"
            XCTFail(message)
            throw NSError(domain: "NSF922V001Harness", code: 11,
                          userInfo: [NSLocalizedDescriptionKey: message])
        }
        let selected = tapNSF922Document(named: expectedName, in: pickerApps, timeout: 30)
        guard selected else {
            let proof = XCTAttachment(string: "expected_display_name=\(expectedName)\nselection=unproved_document_picker_item_not_found")
            proof.name = "NSF922V001-files-source-identity-unproved"
            proof.lifetime = .keepAlways
            add(proof)
            let message = "Files picker item \(expectedName) was not found; preload is not accepted"
            XCTFail(message)
            throw NSError(domain: "NSF922V001Harness", code: 6,
                          userInfo: [NSLocalizedDescriptionKey: message])
        }

        // The Files importer allows multiple selection: choosing a row is
        // followed by the system picker's Open confirmation.
        for picker in pickerApps {
            let confirm = picker.buttons.matching(
                NSPredicate(format: "label IN %@", ["Open", "열기"])
            ).firstMatch
            if confirm.exists, confirm.isEnabled, confirm.isHittable {
                confirm.tap()
                break
            }
        }
        let event = waitForNSF922Event(named: "file_open_completed", at: logURL, timeout: 30)
        let selectedFiles = event?["selected_files"] as? String ?? ""
        let resolvedFiles = event?["resolved_files"] as? String ?? ""
        let actualSource = [selectedFiles, resolvedFiles]
            .filter { !$0.isEmpty }
            .joined(separator: " | ")
        let nameMatches = nsf922SourceNameMatches(actualSource, expected: expectedName)
        guard event != nil else {
            let message = "Files file_open_completed log is unavailable; preload is not accepted"
            XCTFail(message)
            throw NSError(domain: "NSF922V001Harness", code: 7,
                          userInfo: [NSLocalizedDescriptionKey: message])
        }
        let actualFiles = actualSource.isEmpty ? "file_open_completed_without_file_fields" : actualSource
        XCTAssertTrue(
            nameMatches,
            "Files import log did not match manifest name: expected=\(expectedName), actual=\(actualFiles)"
        )
        let filename = app.descendants(matching: .any)["label.video.filename"].firstMatch
        guard filename.waitForExistence(timeout: 30) else {
            let message = "Files import did not publish label.video.filename for \(expectedName)"
            XCTFail(message)
            throw NSError(domain: "NSF922V001Harness", code: 8,
                          userInfo: [NSLocalizedDescriptionKey: message])
        }
        XCTAssertTrue(
            nsf922DisplayNameExactlyMatches(filename.label, expected: expectedName),
            "Files picker selection did not replace the preload: expected=\(expectedName), actual=\(filename.label)"
        )
        return filename.label
    }

    private func waitForNSF922DocumentPicker(
        primary app: XCUIApplication,
        timeout: TimeInterval
    ) -> [XCUIApplication] {
        let candidates = [
            XCUIApplication(bundleIdentifier: "com.apple.DocumentManager.DockFolderViewService"),
            XCUIApplication(bundleIdentifier: "com.apple.DocumentsApp"),
            XCUIApplication(bundleIdentifier: "com.apple.DocumentManager"),
            app
        ]
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if candidates.contains(where: { nsf922DocumentPickerChromeExists(in: $0) }) {
                return candidates
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return candidates
    }

    private func nsf922DocumentPickerChromeExists(in app: XCUIApplication) -> Bool {
        if app.collectionViews["File View"].firstMatch.exists { return true }
        let cancel = app.buttons.matching(
            NSPredicate(format: "label IN %@", ["Cancel", "취소"])
        ).firstMatch
        let chrome = app.descendants(matching: .any).matching(
            NSPredicate(format: "label IN %@", ["Browse", "Recents", "Downloads", "둘러보기", "최근 항목", "다운로드"])
        ).firstMatch
        return cancel.exists && (chrome.exists || app.searchFields.firstMatch.exists)
    }

    private func tapNSF922Document(
        named expectedName: String,
        in apps: [XCUIApplication],
        timeout: TimeInterval
    ) -> Bool {
        _ = tapNSF922PickerLabel(["Browse", "둘러보기"], in: apps)
        _ = tapNSF922PickerLabel(["On My iPad", "나의 iPad"], in: apps)
        _ = tapNSF922PickerLabel(["Taption", "Taption Studio"], in: apps)
        _ = tapNSF922PickerLabel(["NSF922V001"], in: apps)

        // Files may hide a known extension. The post-import event still must
        // match the complete filename before this fixture can pass.
        let displayNames = [expectedName, URL(fileURLWithPath: expectedName).deletingPathExtension().lastPathComponent]
        let exactTextPredicate = NSCompoundPredicate(orPredicateWithSubpredicates: displayNames.map { name in
            NSPredicate(format: "label ==[c] %@ OR identifier ==[c] %@ OR value ==[c] %@", name, name, name)
        })
        let stem = URL(fileURLWithPath: expectedName).deletingPathExtension().lastPathComponent
        var searched = false
        var browseScrollCount = 0
        var didScroll = false
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            for picker in apps {
                let fileView = picker.collectionViews["File View"].firstMatch
                let searchResults = picker.scrollViews.matching(
                    NSPredicate(format: "label IN %@", ["Search results", "검색 결과"])
                ).firstMatch
                let roots = searchResults.exists
                    ? [searchResults, picker]
                    : [fileView.exists ? fileView : picker, picker]
                for root in roots {
                    // Restrict the exact query to result labels. A focused
                    // search field has the same value as the filename stem.
                    let exact = root.descendants(matching: .staticText)
                        .matching(exactTextPredicate).firstMatch
                    if exact.exists, exact.isEnabled, exact.isHittable {
                        exact.tap()
                        return true
                    }
                    let contains = root.descendants(matching: .cell).matching(
                        NSPredicate(format: "label CONTAINS[c] %@ OR identifier CONTAINS[c] %@", stem, stem)
                    ).firstMatch
                    if contains.exists, contains.isEnabled, contains.isHittable {
                        contains.tap()
                        return true
                    }
                }
                // File Provider search indexing can lag behind files that the
                // freshly installed test app just staged. Search the visible
                // folder pages first so screen import does not depend on the
                // index being current.
                if !searched, fileView.exists, fileView.isHittable,
                   browseScrollCount < 2 {
                    fileView.swipeUp()
                    browseScrollCount += 1
                    continue
                }
                if !searched {
                    let searchButton = picker.buttons.matching(
                        NSPredicate(format: "label IN %@", ["Search", "검색"])
                    ).firstMatch
                    if searchButton.exists, searchButton.isHittable {
                        searchButton.tap()
                    }
                    let search = picker.searchFields.firstMatch
                    if search.waitForExistence(timeout: 1), search.isHittable {
                        search.tap()
                        let existing = (search.value as? String) ?? ""
                        if !existing.isEmpty,
                           !["Search", "검색"].contains(existing) {
                            search.typeText(String(
                                repeating: XCUIKeyboardKey.delete.rawValue,
                                count: existing.count
                            ))
                        }
                        search.typeText(
                            URL(fileURLWithPath: expectedName)
                                .deletingPathExtension()
                                .lastPathComponent
                        )
                        searched = true
                    }
                }
                let scrollRoot = searchResults.exists ? searchResults : (fileView.exists ? fileView : picker)
                if !didScroll, scrollRoot.exists, scrollRoot.isHittable {
                    scrollRoot.swipeUp()
                    didScroll = true
                }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        for picker in apps {
            let hierarchy = XCTAttachment(string: picker.debugDescription)
            hierarchy.name = "NSF922V001-files-picker-unmatched"
            hierarchy.lifetime = .keepAlways
            add(hierarchy)
        }
        return false
    }

    private func tapNSF922PickerLabel(
        _ labels: [String],
        in apps: [XCUIApplication]
    ) -> Bool {
        for label in labels {
            let predicate = NSPredicate(format: "label == %@ OR identifier == %@ OR value == %@", label, label, label)
            for picker in apps {
                let element = picker.descendants(matching: .any).matching(predicate).firstMatch
                if element.exists, element.isEnabled, element.isHittable {
                    element.tap()
                    RunLoop.current.run(until: Date().addingTimeInterval(0.25))
                    return true
                }
            }
        }
        return false
    }

    private func nsf922SourceNameMatches(_ actual: String, expected: String) -> Bool {
        let normalizedActual = actual
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .lowercased()
        let normalizedExpected = expected
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .lowercased()
        let expectedLastPathComponent = URL(fileURLWithPath: expected).lastPathComponent.lowercased()
        return normalizedActual == normalizedExpected
            || normalizedActual.contains(expectedLastPathComponent)
    }

    private func nsf922DisplayNameExactlyMatches(_ actual: String, expected: String) -> Bool {
        let normalizedActual = URL(fileURLWithPath: actual
            .replacingOccurrences(of: "\u{00A0}", with: " "))
            .lastPathComponent
            .lowercased()
        let normalizedExpected = URL(fileURLWithPath: expected
            .replacingOccurrences(of: "\u{00A0}", with: " "))
            .lastPathComponent
            .lowercased()
        return normalizedActual == normalizedExpected
    }

    private func waitForNSF922Event(
        named eventName: String,
        at url: URL,
        afterMatchingCount: Int = 0,
        timeout: TimeInterval
    ) -> [String: Any]? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let matchingEvents = nsf922AutomationEvents(at: url).filter {
                $0["event"] as? String == eventName
            }
            if matchingEvents.count > afterMatchingCount {
                return matchingEvents.last
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        return nil
    }

    private func configureNSF922NoiseFilter(
        in app: XCUIApplication,
        popup: XCUIElement,
        scroll: XCUIElement,
        mode: NSF922RunMode,
        engines: [String]
    ) {
        let vadTab = app.buttons["button.video_analysis.tab.vad"].firstMatch
        XCTAssertTrue(vadTab.waitForExistence(timeout: 5), "VAD tab is missing")
        tapElementCenter(vadTab, in: app)

        for engine in ["webrtc-audio-processing", "taption-clear-voice"] {
            let enabled = engines.contains(engine)
            let toggle = app.descendants(matching: .any)["toggle.audio_enhancement.\(engine)"].firstMatch
            scrollNSF922To(toggle, in: scroll, direction: .up)
            XCTAssertTrue(toggle.waitForExistence(timeout: 5), "\(engine) toggle is missing")
            if ((toggle.value as? String)?.lowercased() == "on") != enabled {
                tapElementCenter(toggle, in: app)
            }
            XCTAssertEqual((toggle.value as? String)?.lowercased(), enabled ? "on" : "off")
            let level = app.sliders["slider.audio_enhancement.\(engine).noise_reduction"].firstMatch
            if enabled {
                scrollNSF922To(level, in: scroll, direction: .up)
                level.adjust(toNormalizedSliderPosition: engine == "webrtc-audio-processing" ? 0.6 : 2.0 / 3.0)
                XCTAssertEqual(level.value as? String, "3", "Step 3 must select measured raw level 5")
                let speech = app.sliders["slider.audio_enhancement.\(engine).speech_enhancement"].firstMatch
                scrollNSF922To(speech, in: scroll, direction: .up)
                speech.adjust(toNormalizedSliderPosition: 4.0 / 9.0)
                XCTAssertEqual(speech.value as? String, "5")
            } else if engine == "webrtc-audio-processing" {
                XCTAssertEqual(level.value as? String, "0", "Disabled WebRTC must persist raw zero")
            }
        }

        let applyFilter = app.descendants(matching: .any)[
            "toggle.audio_enhancement.apply_filter"
        ].firstMatch
        scrollNSF922To(applyFilter, in: scroll, direction: .up)
        XCTAssertTrue(applyFilter.waitForExistence(timeout: 5), "Apply voice filter toggle is missing")
        if (applyFilter.value as? String)?.lowercased() == "on" {
            tapElementCenter(applyFilter, in: app)
        }
        tapElementCenter(applyFilter, in: app)
        XCTAssertEqual(applyFilter.value as? String, "on")

        if mode == .startAll {
            setNSF922Gate(
                tabID: "button.video_analysis.tab.auto_caption",
                toggleID: "toggle.auto_caption_menu.auto_caption",
                enabled: false,
                in: app,
                popup: popup
            )
            setNSF922Gate(
                tabID: "button.video_analysis.tab.vad",
                toggleID: "toggle.auto_caption_menu.vad",
                enabled: true,
                in: app,
                popup: popup
            )
            setNSF922Gate(
                tabID: "button.video_analysis.tab.cut",
                toggleID: "toggle.auto_caption_menu.cut_analysis",
                enabled: false,
                in: app,
                popup: popup
            )
            setNSF922Gate(
                tabID: "button.video_analysis.tab.speaker",
                toggleID: "toggle.auto_caption_menu.speaker_recognition",
                enabled: false,
                in: app,
                popup: popup
            )
            tapElementCenter(vadTab, in: app)
        }
    }

    private enum NSF922ScrollDirection {
        case up
        case down
    }

    private func scrollNSF922To(
        _ element: XCUIElement,
        in scroll: XCUIElement,
        direction: NSF922ScrollDirection
    ) {
        for _ in 0..<20 where !isNSF922VerticallyVisible(element, in: scroll) {
            let startY: CGFloat = direction == .up ? 0.85 : 0.2
            let endY: CGFloat = direction == .up ? 0.2 : 0.85
            scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: startY))
                .press(forDuration: 0.1, thenDragTo:
                    scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: endY)))
        }
    }

    private func isNSF922VerticallyVisible(
        _ element: XCUIElement,
        in scroll: XCUIElement
    ) -> Bool {
        let viewport = scroll.frame.insetBy(dx: 0, dy: 2)
        let frame = element.frame
        return frame.height > 0
            && frame.midY >= viewport.minY
            && frame.midY <= viewport.maxY
    }

    private func setNSF922Gate(
        tabID: String,
        toggleID: String,
        enabled: Bool,
        in app: XCUIApplication,
        popup: XCUIElement
    ) {
        let tab = app.buttons[tabID].firstMatch
        XCTAssertTrue(tab.waitForExistence(timeout: 5), "Missing NSF922 gate tab \(tabID)")
        tapElementCenter(tab, in: app)
        let toggle = app.buttons[toggleID].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "Missing NSF922 gate \(toggleID)")
        let content = popup.scrollViews.firstMatch
        scrollNSF922To(toggle, in: content, direction: .down)
        guard isNSF922VerticallyVisible(toggle, in: content), toggle.isHittable else {
            XCTFail(
                "Gate must be vertically visible and hittable before tapping: \(toggleID) "
                    + "content=\(content.frame) toggle=\(toggle.frame)"
            )
            return
        }
        if ((toggle.value as? String)?.lowercased() == "on") != enabled {
            toggle.tap()
        }
        XCTAssertEqual(
            (toggle.value as? String)?.lowercased(),
            enabled ? "on" : "off",
            "NSF922 gate did not reach the requested state: \(toggleID)"
        )
    }

    private func assertNSF922IntentOnlyDidNotRun(
        in app: XCUIApplication,
        logURL: URL,
        source: String,
        index: Int
    ) {
        let progress = app.descendants(matching: .any)["progress.audio_enhancement"].firstMatch
        XCTAssertFalse(
            progress.waitForExistence(timeout: 2),
            "NSF922V001 \(source) \(index + 1)/12 intent-only toggle started processing"
        )
        let deadline = Date().addingTimeInterval(2)
        while Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        let started = nsf922AutomationEvents(at: logURL).contains {
            $0["event"] as? String == "audio_enhancement_run_started"
        }
        XCTAssertFalse(
            started,
            "NSF922V001 \(source) \(index + 1)/12 Apply voice filter intent executed before VAD/Start All"
        )
    }

    private func startNSF922Run(
        mode: NSF922RunMode,
        in app: XCUIApplication,
        popup: XCUIElement,
        scroll: XCUIElement
    ) {
        let startID = mode == .vad
            ? "button.waveform_vad_run.start"
            : "button.auto_caption_menu.start"
        let start = app.descendants(matching: .any)[startID].firstMatch
        scrollNSF922To(start, in: scroll, direction: .down)
        XCTAssertTrue(start.waitForExistence(timeout: 5), "NSF922 \(mode.rawValue) start button is missing")
        XCTAssertTrue(start.isEnabled, "NSF922 \(mode.rawValue) start button is disabled")
        tapElementCenter(start, in: app)
        XCTAssertTrue(
            popup.waitForNonExistence(timeout: 10),
            "NSF922 \(mode.rawValue) start did not dismiss the popup"
        )
    }

    private func waitForNSF922Completion(
        at logURL: URL,
        mode: NSF922RunMode,
        timeout: TimeInterval
    ) -> [[String: Any]] {
        let deadline = Date().addingTimeInterval(timeout)
        var events: [[String: Any]] = []
        while Date() < deadline {
            events = nsf922AutomationEvents(at: logURL)
            let filterReady = events.contains {
                $0["event"] as? String == "audio_enhancement_run_finished"
                    && $0["status"] as? String == "ready"
            }
            let vadFinished = events.contains {
                $0["event"] as? String == "waveform_speech_region_loaded"
                    && ($0["status"] as? String == "ok" || $0["status"] as? String == "empty")
            }
            let combinedFinished = events.contains {
                $0["event"] as? String == "auto_caption_menu_combined_run_completed"
                    && $0["status"] as? String == "ok"
            }
            if filterReady && vadFinished && (mode == .vad || combinedFinished) {
                return events
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        XCTFail(
            "NSF922 \(mode.rawValue) completion did not reach audio-ready + VAD/combined log state within \(timeout)s"
        )
        return events
    }

    private func nsf922AutomationEvents(at url: URL) -> [[String: Any]] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return String(decoding: data, as: UTF8.self)
            .split(whereSeparator: { $0.isNewline })
            .compactMap { line in
                guard let lineData = line.data(using: .utf8) else { return nil }
                return try? JSONSerialization.jsonObject(with: lineData) as? [String: Any]
            }
    }

    // MARK: - Owner V1: project card rename / duplicate / delete (data integrity)

    /// Renames the seeded managed project via the card context menu, verifies the
    /// browser reflects the new name, then OPENS the renamed project and asserts
    /// its media/subtitles still load — proving the on-disk `.fcpxml` + `.assets`
    /// rename kept the manifest asset paths valid (the data-integrity risk).
    @MainActor
    func testRenameProjectPersistsAndReopens() throws {
        let app = launchProjectBrowserFixture()
        let browser = app.descendants(matching: .any)["sheet.project_browser"].firstMatch
        XCTAssertTrue(browser.waitForExistence(timeout: 30), "Project browser fixture did not present")

        let card = app.descendants(matching: .any)["button.project_browser.0"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10), "Seeded project card missing")

        let newName = "Renamed Fixture \(Int(ProcessInfo.processInfo.systemUptime))"
        openCardContextMenu(card)
        let renameItem = app.descendants(matching: .any)["menu.project.rename"].firstMatch
        XCTAssertTrue(renameItem.waitForExistence(timeout: 5), "Rename context-menu item missing")
        renameItem.tap()

        // SwiftUI does not propagate .accessibilityIdentifier through an
        // .alert's UIKit layer (device-confirmed: the field renders but
        // "field.project.rename" never appears). Locate the alert's single
        // text field structurally instead.
        let renameAlert = app.alerts.firstMatch
        XCTAssertTrue(renameAlert.waitForExistence(timeout: 5), "Rename alert missing")
        let renameField = renameAlert.textFields.firstMatch
        XCTAssertTrue(renameField.waitForExistence(timeout: 5), "Rename text field missing")
        renameField.tap()
        clearAndType(renameField, text: newName)
        // Alert button identifiers share the propagation problem; match the
        // confirm title in either device language ("OK" / "확인").
        let renameConfirm = renameAlert.buttons.matching(
            NSPredicate(
                format: "identifier == %@ OR label == %@ OR label == %@",
                "button.project.rename_confirm", "OK", "확인"
            )
        ).firstMatch
        XCTAssertTrue(renameConfirm.waitForExistence(timeout: 5), "Rename confirm button missing")
        renameConfirm.tap()

        // Browser recomputes from disk; the renamed card should carry the new name.
        let renamedCard = app.descendants(matching: .any)["button.project_browser.0"].firstMatch
        XCTAssertTrue(
            waitForLabelContains(renamedCard, substring: newName, timeout: 10),
            "Renamed project card did not show the new name: \(renamedCard.label)"
        )
        attach(XCUIScreen.main.screenshot(), named: "v1-project-renamed")

        // Open the renamed project: assets must still resolve (video + subtitles).
        renamedCard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))
        let editorReady = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(editorReady.waitForExistence(timeout: 15), "Renamed project did not reach the editor")
        let frameLabel = resolveVideoFrameLabel(in: app)
        XCTAssertTrue(frameLabel.waitForExistence(timeout: 12), "Renamed project frame seam missing")
        XCTAssertNotNil(
            waitForPositiveTotalFrames(frameLabel, timeout: 12),
            "Renamed project media did not attach — asset paths may be broken after rename"
        )
        let subtitleList = app.descendants(matching: .any)["list.subtitle_segments"].firstMatch
        XCTAssertTrue(subtitleList.waitForExistence(timeout: 8), "Renamed project subtitles missing after reopen")
        attach(XCUIScreen.main.screenshot(), named: "v1-renamed-project-opened")
    }

    /// Duplicates the seeded project and asserts a second card appears.
    @MainActor
    func testDuplicateProjectCreatesSecondCard() throws {
        let app = launchProjectBrowserFixture()
        let browser = app.descendants(matching: .any)["sheet.project_browser"].firstMatch
        XCTAssertTrue(browser.waitForExistence(timeout: 30), "Project browser fixture did not present")

        let card = app.descendants(matching: .any)["button.project_browser.0"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10), "Seeded project card missing")

        openCardContextMenu(card)
        let duplicateItem = app.descendants(matching: .any)["menu.project.duplicate"].firstMatch
        XCTAssertTrue(duplicateItem.waitForExistence(timeout: 5), "Duplicate context-menu item missing")
        duplicateItem.tap()

        let secondCard = app.descendants(matching: .any)["button.project_browser.1"].firstMatch
        XCTAssertTrue(
            secondCard.waitForExistence(timeout: 10),
            "Duplicate did not create a second project card"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["button.project_browser.0"].firstMatch.exists,
            "Original project card disappeared after duplicate"
        )
        attach(XCUIScreen.main.screenshot(), named: "v1-project-duplicated")
    }

    /// Deletes the seeded project through the confirmation dialog and asserts the
    /// card is gone.
    @MainActor
    func testDeleteProjectRemovesCardWithConfirmation() throws {
        let app = launchProjectBrowserFixture()
        let browser = app.descendants(matching: .any)["sheet.project_browser"].firstMatch
        XCTAssertTrue(browser.waitForExistence(timeout: 30), "Project browser fixture did not present")

        let card = app.descendants(matching: .any)["button.project_browser.0"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10), "Seeded project card missing")

        openCardContextMenu(card)
        let deleteItem = app.descendants(matching: .any)["menu.project.delete"].firstMatch
        XCTAssertTrue(deleteItem.waitForExistence(timeout: 5), "Delete context-menu item missing")
        deleteItem.tap()

        let deleteConfirm = app.buttons["button.project.delete_confirm"].firstMatch
        XCTAssertTrue(deleteConfirm.waitForExistence(timeout: 5), "Delete confirmation button missing")
        deleteConfirm.tap()

        // The only seeded project is gone; its card must disappear.
        let cardGone = waitForNonexistence(
            app.descendants(matching: .any)["button.project_browser.0"].firstMatch,
            timeout: 10
        )
        XCTAssertTrue(cardGone, "Project card still present after confirmed delete")
        attach(XCUIScreen.main.screenshot(), named: "v1-project-deleted")
    }

    private func openCardContextMenu(_ card: XCUIElement) {
        card.press(forDuration: 1.1)
    }

    private func clearAndType(_ field: XCUIElement, text: String) {
        if let current = field.value as? String, !current.isEmpty {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
        }
        field.typeText(text)
    }

    private func waitForLabelContains(_ element: XCUIElement, substring: String, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if element.exists, element.label.contains(substring) { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return element.exists && element.label.contains(substring)
    }

    private func waitForNonexistence(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if !element.exists { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return !element.exists
    }

    private func waitForAccessibilityValue(
        _ element: XCUIElement,
        containing expected: String,
        timeout: TimeInterval
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if element.exists,
               String(describing: element.value ?? "").contains(expected) {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return element.exists
            && String(describing: element.value ?? "").contains(expected)
    }

    private func waitForPositiveWaveformPeakCount(
        _ timelinePanel: XCUIElement,
        timeout: TimeInterval
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if positiveWaveformPeakCount(in: timelinePanel) != nil {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return positiveWaveformPeakCount(in: timelinePanel) != nil
    }

    private func positiveWaveformPeakCount(in timelinePanel: XCUIElement) -> Int? {
        guard timelinePanel.exists else { return nil }
        let value = String(describing: timelinePanel.value ?? "")
        guard let peakPrefix = value.components(separatedBy: " peaks").first,
              let peakCount = Int(peakPrefix.trimmingCharacters(in: .whitespacesAndNewlines)),
              peakCount > 0 else {
            return nil
        }
        return peakCount
    }

    // MARK: - Helpers

    private enum PhysicalEditDragBenchmarkMode: String {
        case softwareKeyboard = "software_keyboard"
        case externalKeyboard = "external_keyboard"
    }

    @MainActor
    private func runPhysicalHowToFilterEditDragBenchmark(
        mode: PhysicalEditDragBenchmarkMode
    ) throws {
        let app = XCUIApplication()
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_FORCE_PROJECT_BROWSER_PRESENT_ONLY"] = "1"
        app.launchEnvironment["AISS_PROOF_SESSION_LOG_RESET"] = "1"
        app.launchEnvironment["AISS_ENABLE_KEYBOARD_HIDE_DEBUG"] = "1"
        app.launchEnvironment["TAPTION_TIMELINE_DRAG_TRACE"] = "1"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        installSystemDialogAllowMonitor()
        app.launch()

        let browser = app.descendants(matching: .any)["sheet.project_browser"].firstMatch
        XCTAssertTrue(browser.waitForExistence(timeout: 20), "Managed project browser did not present")
        let projectName = ProcessInfo.processInfo.environment["TAPTION_UI_TEST_PROJECT_NAME"]
            ?? "How-to-Filter-Your-Ideal-Type-A-Married-Person-s-Guide-mp4"
        let row = try XCTUnwrap(
            findManagedProjectRow(named: projectName, in: app, browser: browser),
            "Exact named physical project is missing from the managed browser: \(projectName)"
        )

        let projectTapStarted = ProcessInfo.processInfo.systemUptime
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let editorReady = app.descendants(matching: .any)["panel.global_canvas"].firstMatch
        XCTAssertTrue(
            editorReady.waitForExistence(timeout: 25),
            "Editor did not become queryable after opening exact project \(projectName)"
        )
        let openState = try requirePositiveTimelineFrameState(
            editorReady,
            step: "how-to-\(mode.rawValue)-open"
        )
        let editorReadyUptime = ProcessInfo.processInfo.systemUptime

        let pencil = app.buttons["button.video.editSubtitle"].firstMatch
        XCTAssertTrue(pencil.waitForExistence(timeout: 8), "Missing subtitle edit pencil")
        pencil.tap()

        let keyboard = app.keyboards.firstMatch
        let externalContract = app.descendants(matching: .any)[
            "debug.external_keyboard_layout_contract"
        ].firstMatch
        switch mode {
        case .softwareKeyboard:
            XCTAssertTrue(
                keyboard.waitForExistence(timeout: 20),
                "Software-keyboard benchmark requires the real system keyboard"
            )
        case .externalKeyboard:
            XCTAssertFalse(
                keyboard.waitForExistence(timeout: 2),
                "External-keyboard benchmark must not reserve the software keyboard"
            )
            XCTAssertTrue(
                externalContract.waitForExistence(timeout: 8),
                "Missing external-keyboard layout contract"
            )
            let contractValue = String(describing: externalContract.value ?? "")
            XCTAssertTrue(
                contractValue.contains("hardwareKeyboard 1")
                    && contractValue.contains("layoutKeyboardHeight 0")
                    && contractValue.contains("textEntryMode hardware_keyboard_editing")
                    && contractValue.contains("editing 1"),
                "A real external keyboard is required: \(contractValue)"
            )
        }
        let modeReadyUptime = ProcessInfo.processInfo.systemUptime

        let timelineTextInput = app.textViews.matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@ OR identifier BEGINSWITH %@",
                "field.subtitle_timeline_text.",
                "field.subtitle_segment_text.",
                "row.subtitle_segment."
            )
        ).firstMatch
        XCTAssertTrue(
            timelineTextInput.waitForExistence(timeout: 12),
            "Subtitle editor input did not remain materialized in \(mode.rawValue)"
        )
        let trackpad = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier == %@ OR label == %@",
                "trackpad.timeline",
                "Timeline Trackpad"
            )
        ).firstMatch
        XCTAssertTrue(trackpad.waitForExistence(timeout: 12), "Missing timeline trackpad")

        let beforeState = try XCTUnwrap(
            parseTimelineFrameState(String(describing: editorReady.value)),
            "Frame state disappeared before \(mode.rawValue) drag"
        )
        let dragStarted = ProcessInfo.processInfo.systemUptime
        let left = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.20, dy: 0.5))
        let right = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.80, dy: 0.5))
        let centerLeft = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.5))
        left.press(
            forDuration: 0.05,
            thenDragTo: right,
            withVelocity: .fast,
            thenHoldForDuration: 0
        )
        right.press(
            forDuration: 0.05,
            thenDragTo: centerLeft,
            withVelocity: .fast,
            thenHoldForDuration: 0
        )
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        let afterState = try XCTUnwrap(
            parseTimelineFrameState(String(describing: editorReady.value)),
            "Frame state disappeared after \(mode.rawValue) drag"
        )
        XCTAssertNotEqual(
            afterState.current,
            beforeState.current,
            "\(mode.rawValue) drag did not update the playhead"
        )
        if mode == .softwareKeyboard {
            XCTAssertTrue(
                keyboard.exists,
                "Timeline drag must keep the software keyboard visible"
            )
        } else {
            let contractValue = String(describing: externalContract.value ?? "")
            XCTAssertTrue(
                contractValue.contains("hardwareKeyboard 1")
                    && contractValue.contains("editing 1"),
                "Timeline drag lost external-keyboard editing state: \(contractValue)"
            )
        }

        attach(XCUIScreen.main.screenshot(), named: "how-to-\(mode.rawValue)-drag")
        let observation = XCTAttachment(
            string: [
                "project=\(projectName)",
                "mode=\(mode.rawValue)",
                "tap_to_editor_queryable_ms=\(Int((editorReadyUptime - projectTapStarted) * 1_000))",
                "editor_to_mode_ready_ms=\(Int((modeReadyUptime - editorReadyUptime) * 1_000))",
                "drag_action_ms=\(Int((ProcessInfo.processInfo.systemUptime - dragStarted) * 1_000))",
                "before_frame=\(beforeState.current)",
                "after_frame=\(afterState.current)",
                "total_frames=\(openState.total)"
            ].joined(separator: "\n")
        )
        observation.name = "how-to-\(mode.rawValue)-responsiveness"
        observation.lifetime = .keepAlways
        add(observation)
    }

    @MainActor
    private func findManagedProjectRow(
        named projectName: String,
        in app: XCUIApplication,
        browser: XCUIElement
    ) -> XCUIElement? {
        let expectedLabel = "Open project: \(projectName)"
        for scrollAttempt in 0...12 {
            let row = app.descendants(matching: .any).matching(
                NSPredicate(
                    format: "identifier BEGINSWITH %@ AND label ==[c] %@",
                    "button.project_browser.",
                    expectedLabel
                )
            ).firstMatch
            if row.exists {
                return row
            }
            guard scrollAttempt < 12 else { break }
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

    private func launchProjectFixture(disablePlayer: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        if disablePlayer {
            app.launchEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] = "1"
        }
        app.launchEnvironment["AISS_MAX_PRELOAD_SEGMENTS"] = "40"
        app.launchEnvironment["AISS_PRELOAD_BUNDLED_SAMPLE"] = "1"
        app.launchEnvironment["AISS_PRELOAD_VIDEO_PATH"] = localVideoPath
        app.launchEnvironment["AISS_PRELOAD_SRT_PATH"] = localSrtPath
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        // Multi-clip project fixture: exercises the project-restore/mapping path.
        app.launchEnvironment["AISS_FORCE_NLE_MULTICLIP_FIXTURE"] = "1"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        installSystemDialogAllowMonitor()
        app.launch()
        return app
    }

    private func launchProjectBrowserFixture() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_PRELOAD_BUNDLED_SAMPLE"] = "1"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_FORCE_PROJECT_BROWSER_FIXTURE"] = "1"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        installSystemDialogAllowMonitor()
        app.launch()
        return app
    }

    private func launchPhotosProjectBrowserFixture() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] = "1"
        app.launchEnvironment["AISS_PRELOAD_BUNDLED_SAMPLE"] = "1"
        app.launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        app.launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        app.launchEnvironment["AISS_FORCE_LAUNCH_AD_MODE"] = "0"
        app.launchEnvironment["AISS_FORCE_PROJECT_BROWSER_FIXTURE"] = "1"
        app.launchEnvironment["AISS_FORCE_PROJECT_BROWSER_PHOTOS_FIXTURE"] = "1"
        app.launchEnvironment["AISS_PROOF_SESSION_LOG_RESET"] = "1"
        app.launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        installSystemDialogAllowMonitor()
        app.launch()
        return app
    }

    private func waitForPositiveTotalFrames(_ label: XCUIElement, timeout: TimeInterval) -> Int? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if label.exists, let total = parseTotalFrames(label.label), total > 0 {
                return total
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return (label.exists ? parseTotalFrames(label.label) : nil).flatMap { $0 > 0 ? $0 : nil }
    }

    private func tapElementCenter(_ element: XCUIElement, in app: XCUIApplication) {
        let frame = element.frame
        let appFrame = app.frame
        app.coordinate(withNormalizedOffset: CGVector(
            dx: frame.midX / appFrame.width,
            dy: frame.midY / appFrame.height
        )).tap()
    }

    /// Bounded budget for "the project frame state has published".
    ///
    /// The 0% lane's release path can wait on decoder completion for seconds
    /// (`release_seek_completion_ms=5292.835` on build 653), so an immediate
    /// unwrap after a 12s poll reported a harness precondition failure for a
    /// product delay that is being repaired on its own track. The harness must
    /// TOLERATE that delay inside a bounded budget and, when the budget is
    /// exceeded, record the measured wait so the two are never confused.
    private var timelineFrameStatePublishTimeout: TimeInterval {
        if let raw = ProcessInfo.processInfo
            .environment["TAPTION_UI_TEST_FRAME_STATE_TIMEOUT_SECONDS"],
           let parsed = TimeInterval(raw.trimmingCharacters(in: .whitespacesAndNewlines)),
           parsed > 0 {
            return parsed
        }
        return 45
    }

    /// Polls for a published frame state and FAILS with the measured wait plus
    /// the last raw accessibility value. Never unwraps optimistically.
    private func requirePositiveTimelineFrameState(
        _ element: XCUIElement,
        step: String,
        timeout: TimeInterval? = nil,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> (current: Int, total: Int) {
        let budget = timeout ?? timelineFrameStatePublishTimeout
        let started = ProcessInfo.processInfo.systemUptime
        let deadline = Date().addingTimeInterval(budget)
        var lastValue = "nil"
        var resolved: (current: Int, total: Int)?
        while Date() < deadline {
            if element.exists {
                lastValue = String(describing: element.value)
                if let state = parseTimelineFrameState(lastValue), state.total > 1 {
                    resolved = state
                    break
                }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        if resolved == nil, element.exists {
            lastValue = String(describing: element.value)
            if let state = parseTimelineFrameState(lastValue), state.total > 1 {
                resolved = state
            }
        }
        let waited = ProcessInfo.processInfo.systemUptime - started
        let observation = XCTAttachment(
            string: [
                "step=\(step)",
                "published=\(resolved != nil)",
                "waited_seconds=" + String(format: "%.3f", waited),
                "budget_seconds=" + String(format: "%.3f", budget),
                "last_global_canvas_value=\(lastValue)"
            ].joined(separator: "\n")
        )
        observation.name = "\(step)-frame-state-publish"
        observation.lifetime = .keepAlways
        add(observation)

        guard let resolved else {
            XCTFail(
                "\(step): project frame state did not publish within "
                    + String(format: "%.3f", budget)
                    + "s (measured wait "
                    + String(format: "%.3f", waited)
                    + "s); last global-canvas value=\(lastValue)",
                file: file,
                line: line
            )
            // The XCTFail above is the verdict; this error only unwinds the
            // remaining lane work. It must never downgrade to a skip.
            throw NSError(
                domain: "TaptionUITests.Harness",
                code: 1,
                userInfo: [
                    NSLocalizedDescriptionKey:
                        "\(step): project frame state never published within "
                        + String(format: "%.3f", budget) + "s"
                ]
            )
        }
        return resolved
    }

    /// "frame 48160 / 101555 | ..." -> (48160, 101555).
    private func parseTimelineFrameState(_ value: String) -> (current: Int, total: Int)? {
        guard let frameRange = value.range(of: "frame ", options: [.caseInsensitive]),
              let slashIndex = value[frameRange.upperBound...].firstIndex(of: "/") else {
            return nil
        }
        let currentDigits = value[frameRange.upperBound..<slashIndex]
            .drop { !$0.isNumber }
            .prefix { $0.isNumber }
        let totalDigits = value[value.index(after: slashIndex)...]
            .drop { !$0.isNumber }
            .prefix { $0.isNumber }
        guard let current = Int(currentDigits),
              let total = Int(totalDigits) else {
            return nil
        }
        return (current, total)
    }

    /// Resolves the live "F <current> / <total>" seam for either supported
    /// time/frame-widget placement.
    private func resolveVideoFrameLabel(
        in app: XCUIApplication,
        identifierTimeout: TimeInterval = 2
    ) -> XCUIElement {
        let identified = app.descendants(matching: .any)["label.video.frame"].firstMatch
        if identified.waitForExistence(timeout: identifierTimeout) {
            return identified
        }
        return app.staticTexts.matching(
            NSPredicate(format: "label MATCHES %@", "F [0-9]+ / [0-9]+")
        ).firstMatch
    }

    /// "F <current> / <total>" -> current.
    private func parseCurrentFrame(_ label: String) -> Int? {
        let digits = label.drop { !$0.isNumber }.prefix { $0.isNumber }
        return Int(digits)
    }

    /// "F <current> / <total>" -> total (the integer after the slash).
    private func parseTotalFrames(_ label: String) -> Int? {
        guard let slashIndex = label.firstIndex(of: "/") else { return nil }
        let tail = label[label.index(after: slashIndex)...]
        let digits = tail.drop { !$0.isNumber }.prefix { $0.isNumber }
        return Int(digits)
    }

    private func attach(_ screenshot: XCUIScreenshot, named name: String) {
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func attachLifecycle(stage: String, app: XCUIApplication? = nil) {
        let payload: [String: Any] = [
            "event": "project_open_test_lifecycle",
            "stage": stage,
            "runner_pid": ProcessInfo.processInfo.processIdentifier,
            "app_state": app.map { String(describing: $0.state) } ?? "not_created",
            "timestamp": ISO8601DateFormatter().string(from: Date())
        ]
        guard let data = try? JSONSerialization.data(
            withJSONObject: payload,
            options: [.prettyPrinted, .sortedKeys]
        ) else { return }
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = "project-open-lifecycle-\(stage)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func writeSeries(_ samples: [(t: TimeInterval, frame: Int)], totalFrames: Int) throws {
        let url = URL(fileURLWithPath: seriesPath)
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
        let timestamp = formatter.string(from: Date())
        // Row 1: playhead_motion_series — consumed UNCHANGED by
        // ios/Scripts/analyze_playhead_motion.py (frame-advance verdict).
        let motionRow: [String: Any] = [
            "event": "playhead_motion_series",
            "timestamp": timestamp,
            "test": "testOpeningProjectLoadsVideoAndPlayheadIsUsable",
            "owner_pain": "project_open_video_load",
            "kpd": "KPD-197",
            "series_kind": "project_open_video",
            "unit": "frame",
            "sample_count": samples.count,
            "advanced": advanced,
            "samples": sampleObjects
        ]
        // Row 2: project_open_video_series — provenance (video loaded + advances).
        let projectRow: [String: Any] = [
            "event": "project_open_video_series",
            "timestamp": timestamp,
            "test": "testOpeningProjectLoadsVideoAndPlayheadIsUsable",
            "owner_pain": "project_open_video_load",
            "kpd": "KPD-197",
            "unit": "frame",
            "total_frames": totalFrames,
            "video_loaded": totalFrames > 0,
            "sample_count": samples.count,
            "advanced": advanced,
            "samples": sampleObjects
        ]
        try appendRow(motionRow, to: url)
        try appendRow(projectRow, to: url)
    }

    private func appendRow(_ row: [String: Any], to url: URL) throws {
        let data = try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys])
        guard var line = String(data: data, encoding: .utf8) else { return }
        line.append("\n")
        if let existing = FileHandle(forWritingAtPath: url.path) {
            existing.seekToEndOfFile()
            existing.write(Data(line.utf8))
            existing.closeFile()
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }
        let attachment = XCTAttachment(data: Data(line.utf8), uniformTypeIdentifier: "public.json")
        attachment.name = (row["event"] as? String) ?? "project-open-series"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
