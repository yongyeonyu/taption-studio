import Foundation

#if DEBUG

/// Static catalog for the "Taption Tests" console (KPD-151 slice ③).
///
/// This is the pure, device-free source of truth the console renders: every
/// runnable in-app `BetaDeviceTestPlan` with a human title/summary, plus the
/// honest list of real-touch XCUI flows that remain Mac-lane (driven by
/// `Scripts/*xcui*` harnesses, never runnable inside the app). It holds no
/// `FileManager`/UIKit state so it can be unit-tested in `TaptionTests`.
///
/// `BetaDeviceTestPlan` is a raw-value enum without `CaseIterable`, so the
/// canonical set of plans lives here in `allPlans`. The unit test pins the
/// known raw values so adding a plan without updating the catalog fails.
nonisolated enum TestConsoleCatalog {
    /// A single runnable console item: one in-app beta device-test plan.
    struct PlanItem: Equatable, Sendable, Identifiable {
        let plan: BetaDeviceTestPlan
        let title: String
        let summary: String
        /// Group heading in the console (Basics / Editor / STT / Media).
        let group: Group
        /// True if the plan reaches the Photos library at runtime. All 23
        /// current plans operate on staged file media or local Whisper models,
        /// so none require Photos — the console never triggers a Photos prompt.
        /// Kept explicit so a future Photos-touching plan flips one flag and the
        /// preflight (see `TestConsolePreflight`) starts guarding it.
        let usesPhotos: Bool
        /// True if the plan needs media staged into the test directory by the
        /// Mac lane (`Scripts/run_beta_device_test.sh`) or a currently-open
        /// video. Surfaced so an unattended console run over a bare container
        /// records an honest "media missing" outcome instead of looking broken.
        let requiresStagedMedia: Bool

        var id: String { plan.rawValue }

        enum Group: String, Equatable, Sendable, CaseIterable {
            case basics = "Basics & Regression"
            case editor = "Editor & NLE"
            case stt = "Speech-to-Text"
            case media = "Media & Codec"
        }
    }

    /// A real-touch XCUI flow that cannot run inside the app: it needs
    /// `XCUIApplication` driving physical touch/keyboard/trackpad. Listed so the
    /// console is honest about what it does NOT cover.
    struct MacLaneFlow: Equatable, Sendable, Identifiable {
        let id: String
        let title: String
        let reason: String
        /// The `Scripts/` harness that runs it on the Mac lane.
        let macLaneHarness: String
        /// SF Symbol shown as the flow's tile icon in the console (KPD-221).
        var iconSystemName: String = "hand.tap"
        /// Owner-pain real-touch tests get a highlighted tile so the owner can
        /// see the four "안 됨" flows (playback / cut-boundary / project-open /
        /// scrub) surfaced as icons, even though execution stays Mac-driven.
        var isOwnerPain: Bool = false
        /// Key matched against the pushed real-touch results (KPD-225) so the
        /// tile can show the latest pass/fail read in-app. Empty = no result
        /// binding.
        var resultKey: String = ""
    }

    /// Canonical list of every in-app plan, in console display order.
    static let allPlans: [BetaDeviceTestPlan] = [
        .basicFeatures,
        .deviceRegression,
        .editorWorkflow,
        .realDeviceBasicValidation,
        .realDeviceFullValidation,
        .nlePlayback,
        .nleClipEditingAssertions,
        .speechRecognition,
        .modelStorageDeleteUnusedAssertions,
        .voicePanelAssertions,
        .cutBoundaryAdjustmentAssertions,
        .sttMenuActions,
        .sttInstalledSmallPrewarm,
        .sttLargeDocumentPickerRepro,
        .sttModelLifecycleRelaunch,
        .touchKeyboardFixture,
        .videoAnalysis,
        .speakerDiarization,
        .codecInspection,
        .codecTranscode,
        .codecTranscodeCancel,
        .previewProxy,
        .av1Route,
        .av1CancelCleanup,
        .burnedSubtitleExport
    ]

    /// The descriptor for a plan, or nil if the plan is not catalogued (which
    /// the completeness unit test forbids).
    static func planItem(for plan: BetaDeviceTestPlan) -> PlanItem? {
        planItems.first { $0.plan == plan }
    }

    static let planItems: [PlanItem] = [
        PlanItem(
            plan: .basicFeatures,
            title: "Basic features",
            summary: "Media prep, subtitle load, and background cut-boundary detection readiness.",
            group: .basics,
            usesPhotos: false,
            requiresStagedMedia: true
        ),
        PlanItem(
            plan: .deviceRegression,
            title: "Device regression suite",
            summary: "Basic features + editor workflow + speech recognition + NLE playback, back to back.",
            group: .basics,
            usesPhotos: false,
            requiresStagedMedia: true
        ),
        PlanItem(
            plan: .editorWorkflow,
            title: "Editor workflow",
            summary: "Open staged media, drive subtitle-row edits, and verify editor state transitions.",
            group: .editor,
            usesPhotos: false,
            requiresStagedMedia: true
        ),
        PlanItem(
            plan: .realDeviceBasicValidation,
            title: "Real-device basic validation",
            summary: "Staged media and paired subtitles load and render on the device.",
            group: .basics,
            usesPhotos: false,
            requiresStagedMedia: true
        ),
        PlanItem(
            plan: .realDeviceFullValidation,
            title: "Real-device full validation",
            summary: "Basic validation plus per-segment subtitle proof over the staged track.",
            group: .basics,
            usesPhotos: false,
            requiresStagedMedia: true
        ),
        PlanItem(
            plan: .nlePlayback,
            title: "NLE timeline playback",
            summary: "Retained-engine timeline playback follows the playhead without stalls.",
            group: .editor,
            usesPhotos: false,
            requiresStagedMedia: true
        ),
        PlanItem(
            plan: .nleClipEditingAssertions,
            title: "NLE clip-editing assertions",
            summary: "In-process forced-fixture proof of clip merge-proposal, merge-popup delete, and close-button selected-clip delete.",
            group: .editor,
            usesPhotos: false,
            requiresStagedMedia: true
        ),
        PlanItem(
            plan: .speechRecognition,
            title: "Speech recognition (Whisper)",
            summary: "Local Whisper recognition end-to-end over the staged media.",
            group: .stt,
            usesPhotos: false,
            requiresStagedMedia: true
        ),
        PlanItem(
            plan: .modelStorageDeleteUnusedAssertions,
            title: "Model-storage delete-unused assertions",
            summary: "In-process forced-fixture proof that delete-unused removes the unused Large model while the selected Small model stays intact.",
            group: .stt,
            usesPhotos: false,
            requiresStagedMedia: false
        ),
        PlanItem(
            plan: .voicePanelAssertions,
            title: "Voice-input panel assertions",
            summary: "In-process proof that the boundary panel creates a placeholder segment, the speech panel applies a recognized transcript, and the live-VAD panel inserts detected segments.",
            group: .editor,
            usesPhotos: false,
            requiresStagedMedia: true
        ),
        PlanItem(
            plan: .cutBoundaryAdjustmentAssertions,
            title: "Cut-boundary adjustment assertions",
            summary: "In-process proof that a seeded timeline cut boundary can be moved to a new frame, deleted, and a new manual boundary added — the pin drag / long-press-delete / long-press-add ruler adjustments.",
            group: .editor,
            usesPhotos: false,
            // DEX-190: seeds the cut-boundary store directly and never plays the
            // video, so it must run without staged media (else it fails the media
            // gate before any assertion executes).
            requiresStagedMedia: false
        ),
        PlanItem(
            plan: .sttMenuActions,
            title: "STT menu actions",
            summary: "Recognition model menu open/close and install/prewarm menu transitions.",
            group: .stt,
            usesPhotos: false,
            requiresStagedMedia: true
        ),
        PlanItem(
            plan: .sttInstalledSmallPrewarm,
            title: "STT installed-small prewarm",
            summary: "Prewarm the installed small Whisper model and verify the prewarm task.",
            group: .stt,
            usesPhotos: false,
            requiresStagedMedia: true
        ),
        PlanItem(
            plan: .sttLargeDocumentPickerRepro,
            title: "STT large document-picker repro",
            summary: "Large multilingual model repro of the document-picker recognition path.",
            group: .stt,
            usesPhotos: false,
            requiresStagedMedia: true
        ),
        PlanItem(
            plan: .sttModelLifecycleRelaunch,
            title: "STT model lifecycle across relaunch",
            summary: "Model install/prewarm state survives an app relaunch.",
            group: .stt,
            usesPhotos: false,
            requiresStagedMedia: true
        ),
        PlanItem(
            plan: .touchKeyboardFixture,
            title: "Touch-keyboard fixture",
            summary: "Stage media + subtitles so the Mac-lane touch-keyboard edit proof has a fixture.",
            group: .editor,
            usesPhotos: false,
            requiresStagedMedia: true
        ),
        PlanItem(
            plan: .videoAnalysis,
            title: "Video analysis",
            summary: "Video-analysis menu progress and storage-audit readiness.",
            group: .media,
            usesPhotos: false,
            requiresStagedMedia: true
        ),
        PlanItem(
            plan: .speakerDiarization,
            title: "Speaker diarization",
            summary: "Run on-device speaker analysis and verify timing, assignments, and completion.",
            group: .stt,
            usesPhotos: false,
            requiresStagedMedia: true
        ),
        PlanItem(
            plan: .codecInspection,
            title: "Media codec inspection",
            summary: "Inspect WebM metadata through libwebm and identify VP8/VP9 plus Opus tracks.",
            group: .media,
            usesPhotos: false,
            requiresStagedMedia: true
        ),
        PlanItem(
            plan: .codecTranscode,
            title: "WebM compatibility transcode",
            summary: "Decode VP8/VP9 with libvpx and Opus audio with Opus, produce HEVC/AAC media through Apple frameworks, and verify managed cache reuse.",
            group: .media,
            usesPhotos: false,
            requiresStagedMedia: true
        ),
        PlanItem(
            plan: .codecTranscodeCancel,
            title: "WebM transcode cancellation",
            summary: "Cancel an active VP8/VP9 conversion and verify all temporary output is reclaimed.",
            group: .media,
            usesPhotos: false,
            requiresStagedMedia: true
        ),
        PlanItem(
            plan: .previewProxy,
            title: "Preview proxy",
            summary: "Generate and reuse a tier-sized local preview proxy while preserving the original project source.",
            group: .media,
            usesPhotos: false,
            requiresStagedMedia: true
        ),
        PlanItem(
            plan: .av1Route,
            title: "AV1 decode route",
            summary: "AV1 decode route selection proof over the staged media.",
            group: .media,
            usesPhotos: false,
            requiresStagedMedia: true
        ),
        PlanItem(
            plan: .av1CancelCleanup,
            title: "AV1 cancel + cleanup",
            summary: "Cancel an AV1 transcode and verify the intermediate artifacts are cleaned up.",
            group: .media,
            usesPhotos: false,
            requiresStagedMedia: true
        ),
        PlanItem(
            plan: .burnedSubtitleExport,
            title: "Burned subtitle export",
            summary: "Render styled subtitles into staged video, preserve audio and metadata, then verify cancellation cleanup.",
            group: .media,
            usesPhotos: true,
            requiresStagedMedia: true
        )
    ]

    /// Real-touch XCUI flows that stay Mac-lane. This is a curated, honest
    /// subset naming the physical-device proofs and the keyboard/trackpad audit
    /// families; the full XCUI suite (see `ios/TaptionUITests`, 90+ methods) is
    /// run by the `Scripts/*xcui*` / `run_*_device_test.sh` harnesses, never
    /// inside this app.
    static let macLaneFlows: [MacLaneFlow] = [
        MacLaneFlow(
            id: "owner_pain_playback_motion",
            title: "Playback advances the playhead",
            reason: "Real Play tap; samples the frame badge to prove the playhead advances (owner: 재생 먹통).",
            macLaneHarness: "Scripts/run_all_taption_tests.sh (PlaybackMotionUITests)",
            iconSystemName: "play.circle",
            isOwnerPain: true,
            resultKey: "PlaybackMotionUITests"
        ),
        MacLaneFlow(
            id: "owner_pain_cut_boundary_drag",
            title: "Cut-boundary drag moves the pin",
            reason: "Real press-drag of a ruler cut-boundary pin; asserts the boundary moves (owner: 컷 경계 조정 안 됨).",
            macLaneHarness: "Scripts/run_all_taption_tests.sh (CutBoundaryDragUITests)",
            iconSystemName: "scissors",
            isOwnerPain: true,
            resultKey: "CutBoundaryDragUITests"
        ),
        MacLaneFlow(
            id: "owner_pain_project_open_video",
            title: "Project open loads a usable video",
            reason: "Opens the project fixture; asserts positive frames + Play advances (owner: 프로젝트 영상 안 뜸).",
            macLaneHarness: "Scripts/run_all_taption_tests.sh (ProjectOpenVideoLoadUITests)",
            iconSystemName: "folder",
            isOwnerPain: true,
            resultKey: "ProjectOpenVideoLoadUITests"
        ),
        MacLaneFlow(
            id: "owner_pain_scrub_responsiveness",
            title: "Scrub tracks a real drag",
            reason: "Stepped press-drag across the canvas; asserts the frame tracks the scrub (owner: 동작속도).",
            macLaneHarness: "Scripts/run_all_taption_tests.sh (ScrubResponsivenessUITests)",
            iconSystemName: "slider.horizontal.below.rectangle",
            isOwnerPain: true,
            resultKey: "ScrubResponsivenessUITests"
        ),
        MacLaneFlow(
            id: "trackpad_multitouch_pinch",
            title: "Trackpad multi-touch pinch",
            reason: "Needs two real trackpad fingers; no in-app equivalent.",
            macLaneHarness: "Scripts/run_multitouch_xcui_device_test.sh",
            iconSystemName: "hand.pinch"
        ),
        MacLaneFlow(
            id: "trackpad_two_finger_slice",
            title: "Trackpad two-finger slice replay",
            reason: "Replays a recorded physical two-finger slice gesture.",
            macLaneHarness: "Scripts/run_two_finger_slice_xcui_device_test.sh"
        ),
        MacLaneFlow(
            id: "timeline_touch_keyboard_edit",
            title: "Timeline touch-keyboard edit proof",
            reason: "Drives the on-screen/hardware keyboard through XCUI; the touch_keyboard_fixture plan only stages the fixture.",
            macLaneHarness: "Scripts/run_touch_keyboard_xcui_device_test.sh"
        ),
        MacLaneFlow(
            id: "stt_prewarm_overlap_trackpad_drag",
            title: "STT prewarm overlapping a real trackpad drag",
            reason: "The prewarm is re-expressed by stt_installed_small_prewarm; the overlapping real drag is XCUI-only.",
            macLaneHarness: "Scripts/run_stt_prewarm_touch_overlap_xcui_device_test.sh"
        ),
        MacLaneFlow(
            id: "video_analysis_menu_storage_audit",
            title: "Video-analysis menu + storage audit (physical)",
            reason: "The pipeline is re-expressed by video_analysis; the physical menu tap + storage audit is XCUI-only.",
            macLaneHarness: "Scripts/run_video_analysis_device_test.sh"
        ),
        MacLaneFlow(
            id: "playhead_snap_drag",
            title: "Playhead-snap drag interactions",
            reason: "Requires dragging real timeline handles to the centered playhead.",
            macLaneHarness: "Scripts/run_ui_tests.sh (PlayheadSnapInteractionUITests)"
        ),
        MacLaneFlow(
            id: "l_handle_actual_drag_no_steal",
            title: "L-handle actual-drag no-steal proofs",
            reason: "Real drag of the L-handle to prove it never steals adjacent touch targets.",
            macLaneHarness: "Scripts/run_ui_tests.sh (L-handle proofs)"
        ),
        MacLaneFlow(
            id: "keyboard_audit_family",
            title: "Landscape/portrait timeline & editor keyboard audits",
            reason: "The testTimelineEditModeKeyboardAudit* / testLandscape* / testPortrait* family needs a real hardware keyboard + trackpad.",
            macLaneHarness: "Scripts/run_comprehensive_xcui_device_validation.sh"
        )
    ]
}
#endif
