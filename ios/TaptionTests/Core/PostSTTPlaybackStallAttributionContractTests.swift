import XCTest
@testable import Taption

/// Source-contract pin for the 658 post-recognition playback stall.
///
/// On a 28-minute source the legacy recognition lane produced 730 subtitles and
/// `stt_large_playback_heartbeat` failed at p95 103.37 ms / max 178.55 ms
/// (gate 50/120), while the aggregated arm on the same media, model and VAD
/// coverage passed at p95 17.82 ms with 3 subtitles. The heartbeat series
/// (178.5, 60.2, 17.1, 111.0, then a flat ~16.6 ms for the remaining 20
/// samples) proves the cost is a burst inside the first ~370 ms of playback,
/// not a steady per-tick charge.
///
/// Nothing was logged inside that burst: the post-STT prewarm suppresses
/// subtitle static-render diagnostics for 2.5 s and the probe runs entirely
/// inside that window. These pins keep the main-run-loop pass observer armed
/// across the probe and keep the candidate main-actor paths named, so the next
/// device run reports an owning scope instead of leaving the stall unexplained.
final class PostSTTPlaybackStallAttributionContractTests: XCTestCase {

    private static var iosRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private static func sourceFile(_ relativePath: String) throws -> String {
        try String(
            contentsOf: iosRootURL.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    func testPostSTTPlaybackProbeArmsTheMainRunLoopPassObserver() throws {
        let runner = try Self.sourceFile("Taption/test/BetaDeviceTestRunner.swift")
        XCTAssertTrue(
            runner.contains("let stallProbeArmed = !MainActorStallProbe.shared.isArmed"),
            "The playback probe must never steal a window another owner armed"
        )
        XCTAssertTrue(
            runner.contains("MainActorStallProbe.shared.begin()"),
            "The post-STT playback probe must arm the main-run-loop pass observer"
        )
        XCTAssertTrue(
            runner.contains("MainActorStallProbe.shared.end()"),
            "The armed window must close before the probe row is written"
        )
        XCTAssertTrue(
            runner.contains("\"playback_main_thread_busy_attribution\""),
            "The probe row must name the scope that owned the worst pass"
        )
        XCTAssertTrue(
            runner.contains("\"playback_main_thread_busy_unattributed_ms\""),
            "Main-thread time outside every named scope must stay measurable"
        )
        XCTAssertTrue(
            runner.contains("\"playback_timeline_full_rebuild_count\""),
            "A full O(subtitle count) timeline rebuild inside playback must be countable"
        )
        XCTAssertTrue(
            runner.contains("\"post_stt_static_render_diagnostics_suppressed_at_playback_start\""),
            "The probe must record whether the static-render diagnostics were silenced"
        )
        XCTAssertTrue(
            runner.contains("\"post_stt_residual_recognition_task_active\""),
            "Residual post-recognition work overlapping playback must be recorded"
        )
    }

    func testPlaybackHotPathCarriesNamedMainActorScopes() throws {
        let playback = try Self.sourceFile("Taption/UI/Release/ContentViewModel+Playback.swift")
        XCTAssertTrue(
            playback.contains("MainActorStallProbe.shared.beginScope(\"playback_state_transition\")"),
            "The play/pause transition must be attributable"
        )
        XCTAssertTrue(
            playback.contains("MainActorStallProbe.shared.endScope(\"playback_state_transition\")"),
            "The play/pause transition scope must close on every exit path"
        )
        XCTAssertTrue(
            playback.contains(
                "MainActorStallProbe.shared.beginScope(\"playback_live_position_publish\")"
            ),
            "The narrow playback position publish must be attributable"
        )

        let sync = try Self.sourceFile(
            "Taption/UI/Release/ContentViewModel+PlaybackSubtitleSync.swift"
        )
        XCTAssertTrue(
            sync.contains("MainActorStallProbe.shared.beginScope(\"playback_active_subtitle_sync\")"),
            "The per-tick active-subtitle resolution must be attributable"
        )

        let model = try Self.sourceFile("Taption/UI/Release/ContentViewModel.swift")
        XCTAssertTrue(
            model.contains("MainActorStallProbe.measure(\"timeline_cache_full_rebuild\")"),
            "The O(subtitle count) timeline rebuild must name itself in a stalled pass"
        )

        let host = try Self.sourceFile("Taption/UI/Release/TimelineTrackHostView.swift")
        XCTAssertFalse(
            host.contains("subtitle_segment_vector_prepare"),
            "Project open and gestures must not materialize O(document) subtitle layers"
        )
        XCTAssertTrue(
            host.contains(
                "flatGeometry.project(indices: candidateRange, using: projection)"
            ),
            "Per-input subtitle projection must stay bounded to the visible window"
        )
        XCTAssertTrue(
            host.contains(
                "MainActorStallProbe.shared.beginScope(\"subtitle_segment_vector_render\")"
            ),
            "The per-frame subtitle vector projection must be named"
        )

        let retainedTranscript = try Self.sourceFile(
            "Taption/UI/Release/SubtitleEditorScrubTranscriptSurface.swift"
        )
        let transaction = try Self.sourceFile(
            "Taption/UI/Release/PlaybackActiveSubtitleVisualTransaction.swift"
        )
        XCTAssertTrue(
            transaction.contains(
                "let publishedUptime = ProcessInfo.processInfo.systemUptime"
            ),
            "The retained consumer must distinguish queue wait from apply cost"
        )
        for scope in [
            "subtitle_editor_playback_retained_follow",
            "subtitle_editor_retained_selection",
            "subtitle_editor_retained_center_offset",
            "subtitle_editor_retained_exposure_mask"
        ] {
            XCTAssertTrue(
                retainedTranscript.contains(scope),
                "The retained subtitle boundary path must attribute \(scope)"
            )
        }
        for field in [
            "retained_follow_apply_ms",
            "retained_follow_queue_wait_ms",
            "retained_follow_selection_ms",
            "retained_follow_center_offset_ms",
            "retained_follow_exposure_mask_ms"
        ] {
            XCTAssertTrue(
                retainedTranscript.contains(field),
                "The retained boundary diagnostic must publish \(field)"
            )
        }
        XCTAssertFalse(
            retainedTranscript.contains(".receive(on: DispatchQueue.main)"),
            "The retained playback boundary must not add a delayed main-queue hop"
        )
        XCTAssertTrue(
            transaction.contains("@MainActor\n    static func publish"),
            "Direct retained delivery is safe only while the bus publish owner is MainActor"
        )
        XCTAssertTrue(
            retainedTranscript.contains("followStarted - transaction.publishedUptime"),
            "The boundary row must report visual-bus queue latency"
        )
        XCTAssertTrue(
            retainedTranscript.contains(
                "abs(collectionView.contentOffset.y - targetY) > 0.01"
            ),
            "An already-centered retained row must not reapply the collection offset"
        )
    }

    /// The probe is a pure diagnostic: while it is disarmed every scope call
    /// must return before doing any work, so the shipped playback path pays
    /// nothing for the instrumentation.
    @MainActor
    func testNamedScopesAreFreeWhileTheProbeIsDisarmed() {
        let probe = MainActorStallProbe.shared
        // Another suite in the same process may have left a window open.
        _ = probe.end()
        XCTAssertFalse(probe.isArmed)
        probe.beginScope("playback_state_transition")
        probe.endScope("playback_state_transition")
        var ran = false
        MainActorStallProbe.measure("timeline_cache_full_rebuild") { ran = true }
        XCTAssertTrue(ran, "A disarmed probe must still run the measured body")
        XCTAssertFalse(probe.isArmed, "Scope calls must never arm the probe")
    }
}
