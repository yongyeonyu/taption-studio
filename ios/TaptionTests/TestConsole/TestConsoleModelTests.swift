import Foundation
import Testing
@testable import Taption

#if DEBUG

/// Unit tests for the pure "Taption Tests" console logic (KPD-151 slice ③+⑦).
/// Deterministic, no device: catalog completeness, run-store results parsing +
/// verdict fold (zero-execution gate), permission preflight decisions, and the
/// console run-request environment/run-id construction.
struct TestConsoleModelTests {

    // The canonical in-app plan raw values. If another plan is added to
    // `BetaDeviceTestPlan`, this list and `TestConsoleCatalog` must both grow —
    // the completeness tests below are the tripwire.
    static let canonicalPlanRawValues: Set<String> = [
        "basic_features",
        "device_regression",
        "editor_workflow",
        "real_device_basic_validation",
        "real_device_full_validation",
        "nle_playback",
        "nle_clip_editing_assertions",
        "speech_recognition",
        "model_storage_delete_unused_assertions",
        "voice_panel_assertions",
        "cut_boundary_adjustment_assertions",
        "stt_menu_actions",
        "stt_installed_small_prewarm",
        "stt_large_document_picker_repro",
        "stt_model_lifecycle_relaunch",
        "touch_keyboard_fixture",
        "video_analysis",
        "speaker_diarization",
        "codec_inspection",
        "codec_transcode",
        "codec_transcode_cancel",
        "preview_proxy",
        "av1_route",
        "av1_cancel_cleanup",
        "burned_subtitle_export"
    ]

    // MARK: - Catalog completeness

    @Test func catalogListsAllPlans() {
        #expect(TestConsoleCatalog.allPlans.count == 25)
        #expect(Set(TestConsoleCatalog.allPlans.map(\.rawValue)) == Self.canonicalPlanRawValues)
        // Every canonical raw value round-trips to a real plan case.
        for raw in Self.canonicalPlanRawValues {
            #expect(BetaDeviceTestPlan(rawValue: raw) != nil)
        }
    }

    @Test func planItemsCoverEveryPlanExactlyOnce() {
        #expect(TestConsoleCatalog.planItems.count == 25)
        let itemPlans = TestConsoleCatalog.planItems.map(\.plan.rawValue)
        #expect(Set(itemPlans) == Self.canonicalPlanRawValues)
        #expect(itemPlans.count == Set(itemPlans).count) // no duplicates
        for plan in TestConsoleCatalog.allPlans {
            #expect(TestConsoleCatalog.planItem(for: plan) != nil)
        }
    }

    @Test func onlyBurnedExportPlanRequiresPhotos() {
        let photoPlans = TestConsoleCatalog.planItems.filter(\.usesPhotos).map(\.plan)
        #expect(photoPlans == [.burnedSubtitleExport])
    }

    @Test func macLaneFlowsAreListedHonestly() {
        #expect(!TestConsoleCatalog.macLaneFlows.isEmpty)
        let ids = TestConsoleCatalog.macLaneFlows.map(\.id)
        #expect(ids.count == Set(ids).count)
        // KPD-221: every flow has a tile icon; the four owner-pain real-touch
        // tests are surfaced and flagged.
        #expect(TestConsoleCatalog.macLaneFlows.allSatisfy { !$0.iconSystemName.isEmpty })
        let ownerPainIDs = Set(TestConsoleCatalog.macLaneFlows.filter(\.isOwnerPain).map(\.id))
        #expect(ownerPainIDs == [
            "owner_pain_playback_motion",
            "owner_pain_cut_boundary_drag",
            "owner_pain_project_open_video",
            "owner_pain_scrub_responsiveness",
        ])
    }

    // MARK: - real-touch latest results (KPD-225)

    @Test func parseRealTouchLatestMapsPerTestOutcomes() {
        let json = """
        {"lane":"real-touch","per_test":[
          {"method":"testPlayback","filter":"TaptionUITests/PlaybackMotionUITests/testPlayback","outcome":"passed"},
          {"name":"TaptionUITests/CutBoundaryDragUITests/testDrag","outcome":"failed"}
        ]}
        """
        let map = TestConsoleResultsModel.parseRealTouchLatest(Data(json.utf8))
        #expect(map["testplayback"] == "passed")
        #expect(map["taptionuitests/playbackmotionuitests/testplayback"] == "passed")
        #expect(TestConsoleResultsModel.realTouchOutcome(forKey: "PlaybackMotionUITests", in: map) == "passed")
        #expect(TestConsoleResultsModel.realTouchOutcome(forKey: "CutBoundaryDragUITests", in: map) == "failed")
        #expect(TestConsoleResultsModel.realTouchOutcome(forKey: "ScrubResponsivenessUITests", in: map) == nil)
    }

    @Test func parseRealTouchLatestHandlesGarbage() {
        #expect(TestConsoleResultsModel.parseRealTouchLatest(Data("not json".utf8)).isEmpty)
        #expect(TestConsoleResultsModel.parseRealTouchLatest(Data("{}".utf8)).isEmpty)
        #expect(TestConsoleResultsModel.realTouchOutcome(forKey: "", in: ["x": "passed"]) == nil)
    }

    @Test func ownerPainFlowsAllBindResultKeys() {
        let ownerPain = TestConsoleCatalog.macLaneFlows.filter(\.isOwnerPain)
        #expect(ownerPain.allSatisfy { !$0.resultKey.isEmpty })
    }

    @Test func realTouchRequestRoundTrips() {
        let data = TestConsoleResultsModel.encodeRealTouchRequest(
            selectedKeys: ["PlaybackMotionUITests", "ScrubResponsivenessUITests", ""]
        )
        let parsed = TestConsoleResultsModel.parseRealTouchRequest(data)
        // Empty keys dropped, order normalized (sorted).
        #expect(parsed == ["PlaybackMotionUITests", "ScrubResponsivenessUITests"])
    }

    @Test func parseRealTouchRequestHandlesGarbage() {
        #expect(TestConsoleResultsModel.parseRealTouchRequest(Data("nope".utf8)).isEmpty)
        #expect(TestConsoleResultsModel.parseRealTouchRequest(Data("{}".utf8)).isEmpty)
    }

    // MARK: - index.jsonl parsing

    @Test func parseIndexSkipsBlankAndMalformedLines() {
        let jsonl = """
        {"artifact_count":2,"ended_at":"2026-07-11T00:00:02.000Z","outcome":"completed","plan":"nle_playback","run_id":"a","started_at":"2026-07-11T00:00:00.000Z"}

        not-json
        {"artifact_count":0,"ended_at":"2026-07-11T00:00:05.000Z","outcome":"failed","plan":"av1_route","run_id":"b","started_at":"2026-07-11T00:00:03.000Z"}
        """
        let entries = TestConsoleResultsModel.parseIndex(Data(jsonl.utf8))
        #expect(entries.count == 2)
        #expect(entries.map(\.runID) == ["a", "b"])
        #expect(entries[0].plan == "nle_playback")
        #expect(entries[1].outcome == "failed")
    }

    @Test func indexEntriesSortNewestFirstByStartedAt() {
        let jsonl = """
        {"artifact_count":0,"ended_at":"","outcome":"completed","plan":"p","run_id":"old","started_at":"2026-07-11T00:00:00.000Z"}
        {"artifact_count":0,"ended_at":"","outcome":"completed","plan":"p","run_id":"new","started_at":"2026-07-11T09:00:00.000Z"}
        """
        let sorted = TestConsoleResultsModel.indexEntriesNewestFirst(
            TestConsoleResultsModel.parseIndex(Data(jsonl.utf8))
        )
        #expect(sorted.map(\.runID) == ["new", "old"])
    }

    // MARK: - Executed-unit tally (mirrors the Python zero-execution gate)

    @Test func tallyCountsAssertionsWorkflowCompletionsAndSnapshotsOnly() {
        let jsonl = """
        {"event":"beta_device_test_requested"}
        {"event":"beta_device_test_assertion","status":"ok"}
        {"event":"beta_device_test_assertion","status":"failed"}
        {"event":"beta_device_test_touch_keyboard_fixture_ready_completed"}
        {"event":"beta_device_test_visual_snapshot"}
        {"event":"beta_device_test_completed"}
        {"event":"beta_device_test_failed"}
        garbage line
        """
        let tally = TestConsoleResultsModel.tallyExecution(proofLogJSONL: jsonl)
        #expect(tally.assertionCount == 2)
        #expect(tally.workflowCompletedCount == 1)
        #expect(tally.visualSnapshotCount == 1)
        #expect(tally.terminalCompletedCount == 1)
        #expect(tally.terminalFailedCount == 1)
        #expect(tally.malformedLineCount == 1)
        // Terminal markers never count toward execution.
        #expect(tally.executedUnitCount == 4)
    }

    @Test func terminalCompletedIsNotAWorkflowCompletion() {
        #expect(TestConsoleResultsModel.isWorkflowCompletedEvent("beta_device_test_completed") == false)
        #expect(TestConsoleResultsModel.isWorkflowCompletedEvent("beta_device_test_editor_workflow_completed"))
        #expect(TestConsoleResultsModel.isWorkflowCompletedEvent("unrelated_completed") == false)
    }

    // MARK: - Verdict fold

    @Test func verdictRunningWhenNoEndedAt() {
        let verdict = TestConsoleResultsModel.verdict(
            outcome: BetaDeviceTestRunStore.Outcome(status: .aborted, reason: "run_did_not_finish"),
            endedAt: nil,
            executedUnitCount: 0
        )
        #expect(verdict == .running)
        #expect(verdict.isSuccess == false)
    }

    @Test func verdictCompletedWithExecutionPasses() {
        let verdict = TestConsoleResultsModel.verdict(
            outcome: BetaDeviceTestRunStore.Outcome(status: .completed, reason: nil),
            endedAt: "2026-07-11T00:00:05.000Z",
            executedUnitCount: 3
        )
        #expect(verdict == .passed(executedUnitCount: 3))
        #expect(verdict.isSuccess)
    }

    @Test func verdictCompletedWithZeroExecutionIsNotSuccess() {
        let verdict = TestConsoleResultsModel.verdict(
            outcome: BetaDeviceTestRunStore.Outcome(status: .completed, reason: nil),
            endedAt: "2026-07-11T00:00:05.000Z",
            executedUnitCount: 0
        )
        #expect(verdict == .zeroExecution(executedUnitCount: 0, minExecuted: 1))
        #expect(verdict.isSuccess == false)
        #expect(verdict.token == "zero_execution")
    }

    @Test func verdictFailedAndAbortedSurfaceReasons() {
        let failed = TestConsoleResultsModel.verdict(
            outcome: BetaDeviceTestRunStore.Outcome(status: .failed, reason: "failed_stage_preflight_storage"),
            endedAt: "2026-07-11T00:00:05.000Z",
            executedUnitCount: 0
        )
        #expect(failed == .failed(reason: "failed_stage_preflight_storage"))
        let aborted = TestConsoleResultsModel.verdict(
            outcome: BetaDeviceTestRunStore.Outcome(status: .aborted, reason: "no_terminal_event"),
            endedAt: "2026-07-11T00:00:05.000Z",
            executedUnitCount: 5
        )
        #expect(aborted == .aborted(reason: "no_terminal_event"))
    }

    @Test func runResultWithMissingProofLogFailsClosedToZeroExecution() {
        let identity = BetaDeviceTestRunStore.RunIdentity(
            appVersion: "1", appBuild: "1", commitSHA: "abc", buildTag: "t", automationSessionID: "s"
        )
        let manifest = BetaDeviceTestRunStore.finalManifest(
            runID: "console-nle_playback-20260711T000000Z",
            plan: "nle_playback",
            startedAt: Date(timeIntervalSince1970: 0),
            endedAt: Date(timeIntervalSince1970: 5),
            identity: identity,
            outcome: BetaDeviceTestRunStore.Outcome(status: .completed, reason: nil),
            files: [BetaDeviceTestRunStore.FileEntry(path: "beta-device-test.jsonl", bytes: 10, md5: "x")],
            skippedFiles: []
        )
        // Completed lifecycle, but no proof-log text available → 0 executed
        // units → NOT a PASS (fails closed like the Python gate).
        let result = TestConsoleResultsModel.runResult(manifest: manifest, proofLogJSONL: nil)
        #expect(result.verdict == .zeroExecution(executedUnitCount: 0, minExecuted: 1))
        #expect(result.artifactCount == 1)
        #expect(result.plan == "nle_playback")
    }

    @Test func runResultWithAssertionProofLogPasses() {
        let identity = BetaDeviceTestRunStore.RunIdentity(
            appVersion: "1", appBuild: "1", commitSHA: "abc", buildTag: "t", automationSessionID: "s"
        )
        let manifest = BetaDeviceTestRunStore.finalManifest(
            runID: "console-basic_features-20260711T000000Z",
            plan: "basic_features",
            startedAt: Date(timeIntervalSince1970: 0),
            endedAt: Date(timeIntervalSince1970: 5),
            identity: identity,
            outcome: BetaDeviceTestRunStore.Outcome(status: .completed, reason: nil),
            files: [],
            skippedFiles: []
        )
        let proof = """
        {"event":"beta_device_test_requested"}
        {"event":"beta_device_test_assertion","status":"ok"}
        {"event":"beta_device_test_completed"}
        """
        let result = TestConsoleResultsModel.runResult(manifest: manifest, proofLogJSONL: proof)
        #expect(result.verdict == .passed(executedUnitCount: 1))
        #expect(result.verdict.isSuccess)
    }

    // MARK: - Permission preflight

    @Test func photosPreflightNotRequiredIsReady() {
        let decision = TestConsolePreflight.photosDecision(planUsesPhotos: false, status: .notDetermined)
        #expect(decision == .ready(reason: "photos_not_required"))
        #expect(decision.allowsRun)
    }

    @Test func photosPreflightNotDeterminedWouldPromptIsSkippedNotHung() {
        let decision = TestConsolePreflight.photosDecision(planUsesPhotos: true, status: .notDetermined)
        #expect(decision == .wouldPromptSkipped(reason: "photos_would_prompt_skipped"))
        #expect(decision.allowsRun == false)
        #expect(decision.token == "would_prompt_skipped")
    }

    @Test func photosPreflightDeniedIsBlocked() {
        #expect(TestConsolePreflight.photosDecision(planUsesPhotos: true, status: .denied)
            == .blocked(reason: "photos_denied"))
        #expect(TestConsolePreflight.photosDecision(planUsesPhotos: true, status: .restricted)
            == .blocked(reason: "photos_restricted"))
        #expect(TestConsolePreflight.photosDecision(planUsesPhotos: true, status: .authorized).allowsRun)
        #expect(TestConsolePreflight.photosDecision(planUsesPhotos: true, status: .limited).allowsRun)
    }

    @Test func storagePreflightBlocksLowAndUnknownButAllowsAmpleRoom() {
        #expect(TestConsolePreflight.storageDecision(availableBytes: 1_000_000_000, requiredBytes: 300_000_000).allowsRun)
        let low = TestConsolePreflight.storageDecision(availableBytes: 10_000_000, requiredBytes: 300_000_000)
        #expect(low.allowsRun == false)
        #expect(low.token == "blocked")
        // nil capacity fails closed.
        #expect(TestConsolePreflight.storageDecision(availableBytes: nil).allowsRun == false)
    }

    @Test func deviceLockNoteIsInformationalWhenForeground() {
        let note = TestConsolePreflight.deviceLockNote(appIsForeground: true)
        #expect(note == .note(reason: "device_unlocked_app_foreground"))
        #expect(note.allowsRun)
    }

    @Test func reportBlocksOnFirstFailingCheckAndNamesIt() {
        let blocked = TestConsolePreflight.report(
            planUsesPhotos: false,
            photoStatus: .authorized,
            availableBytes: 1_000, // far below floor
            requiredBytes: 300_000_000,
            appIsForeground: true
        )
        #expect(blocked.allowsRun == false)
        #expect(blocked.blockingRow?.check == "storage")

        let ok = TestConsolePreflight.report(
            planUsesPhotos: false,
            photoStatus: .notDetermined,
            availableBytes: 1_000_000_000,
            requiredBytes: 300_000_000,
            appIsForeground: true
        )
        #expect(ok.allowsRun)
        #expect(ok.blockingRow == nil)
        #expect(ok.rows.count == 3)
    }

    // MARK: - Console run-request construction

    @Test func consoleEnvironmentSetsPlanDirAndUndisableableTrigger() {
        let env = ContentViewModel.betaDeviceTestConsoleEnvironment(
            plan: .videoAnalysis,
            runID: "console-video_analysis-20260101T000000Z",
            extraEnvironment: [
                "TAPTION_BETA_DEVICE_TEST": "0", // must NOT win
                "TAPTION_CUSTOM": "bar"
            ],
            processEnvironment: ["EXISTING": "1"]
        )
        #expect(env["TAPTION_BETA_DEVICE_TEST"] == "1")
        #expect(env["TAPTION_BETA_DEVICE_TEST_PLAN"] == "video_analysis")
        #expect(env["TAPTION_BETA_DEVICE_TEST_DIRECTORY"]
            == "Library/Caches/TaptionBetaDeviceTest/console-video_analysis-20260101T000000Z")
        #expect(env["EXISTING"] == "1")
        #expect(env["TAPTION_CUSTOM"] == "bar")
    }

    @Test func consoleRunIDIsPrefixedAndPullSafe() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let runID = ContentViewModel.betaDeviceTestConsoleRunID(plan: .sttLargeDocumentPickerRepro, now: date)
        #expect(runID.hasPrefix("console-stt_large_document_picker_repro-"))
        // Every character must be in the pull script's safe set [A-Za-z0-9._-].
        let safe = CharacterSet(charactersIn:
            "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        #expect(runID.unicodeScalars.allSatisfy { safe.contains($0) })
    }

    @Test func consoleStatusMapsFromRunStoreOutcome() {
        #expect(ContentViewModel.betaDeviceTestConsoleStatus(from: .completed) == .completed)
        #expect(ContentViewModel.betaDeviceTestConsoleStatus(from: .failed) == .failed)
        #expect(ContentViewModel.betaDeviceTestConsoleStatus(from: .aborted) == .aborted)
    }

    // MARK: - Option 1 internal-entry gating (KPD-151)

    /// The main-app "Test Console" entry (KPD-151 Option 1) must appear under the
    /// SAME runtime condition the beta-device-test runner admits a run:
    /// `channel == .internalBuild`. Anything else (release) must hide it. This is
    /// the runtime half of the entry's gate; the other half is the compile-time
    /// `#if DEBUG` shared with the runner (and enforced by the fact that
    /// `TestConsoleRootView` only exists in DEBUG).
    @Test func testConsoleEntryShownOnlyOnInternalChannel() {
        #expect(EditorSettingsPopupView.shouldShowTestConsoleEntry(channel: .internalBuild))
        #expect(EditorSettingsPopupView.shouldShowTestConsoleEntry(channel: .release) == false)
    }

    /// The exact predicate must match the runner's runtime gate: it admits iff
    /// the channel is internal, for every channel value. Guards against the
    /// predicate ever drifting to a broader (leaky) or narrower condition.
    @Test func testConsoleEntryPredicateMatchesRunnerChannelGate() {
        for channel in [AppChannel.release, AppChannel.internalBuild] {
            let runnerAdmits = channel == .internalBuild
            #expect(EditorSettingsPopupView.shouldShowTestConsoleEntry(channel: channel) == runnerAdmits)
        }
    }

    /// Compile-adjacent smoke: the console view moved into the main Taption
    /// target links and constructs from the test target (DEBUG), no device
    /// required. Constructing the root only reads `AppEnvironment.current`; it
    /// does not build the body or spin up a `ContentViewModel`. `@MainActor`
    /// because `TestConsoleRootView` is a `View` (main-actor-isolated).
    @MainActor
    @Test func testConsoleRootViewConstructsFromMainTarget() {
        _ = TestConsoleRootView()
    }
}
#endif
