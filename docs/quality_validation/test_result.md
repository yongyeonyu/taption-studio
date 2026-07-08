# test_result.md

This file keeps only the current verification snapshot. Full historical content
was archived to `docs/archive_legacy/live_doc_full_snapshots_20260628/test_result_full.md`.

## Current Verification Snapshot

- date: `2026-07-07`
- branch: `main`
- app version/build: `01.00.64 (121)`
- latest TestFlight delivery: build `121` is `VALID` / `INTERNAL_ONLY`,
  delivery UUID `18992a06-fe29-4f75-8ad4-b54335018996`.
- current release candidate: `01.00.64 (121)` was archived/exported/uploaded;
  build `121` is the latest TestFlight delivery proof.
- current execution source: `docs/planning_queue/ACTION_ITEMS.md`
- latest release note: `docs/release_notes/RELEASE_v01.00.64.md`
- latest release-preflight token: v01.00.64 commercial-NLE source integration,
  marker persistence, context-menu/F7 split-frame policy, manual VAD
  cut-boundary source work, staged trim source/proof slices, Photos reopen
  closeout hygiene, retained-spine health/proof-wrapper hardening, and
  TestFlight build `121` delivery.
- latest v01.00.64 release-candidate validation:
  - KPD full current-HEAD review returned 수정채택 with no release-blocking
    findings:
    `docs/archive_legacy/handoff_packets_20260708/20260707T070506Z-cpd-current-main-head-full-review-before-release.md`.
  - `Scripts/validate_version.sh` passed with `Version OK: 01.00.64`.
  - `git diff --check` passed.
  - Focused retained/version/live-gate script tests passed, and full script
    discovery passed: `python3 -m unittest discover ios/Scripts -p 'test_*.py'`
    (`690 tests`).
  - Focused simulator tests passed:
    `TaptionTests/TimelineRenderSpineTests` and
    `TaptionTests/NLEClipTrimStagedInteractionPolicyTests`.
  - Generic iOS build passed with `COMPILER_INDEX_STORE_ENABLE=NO`.
  - Release archive/export/upload passed:
    `ios/Reports/Archives/Taption-01.00.64-121.xcarchive`,
    `ios/Reports/TestFlightExport/01.00.64-121/Taption.ipa`, delivery UUID
    `18992a06-fe29-4f75-8ad4-b54335018996`.
  - Software codec release gate passed; App Store account probe is safely
    blocked for account-side text/metadata, not stale.
  - Binary size evidence:
    `docs/validation_evidence/release_binary_size_observations_01.00.64_121.json`.
- latest Photos project / refresh-rate / slice-action source slice:
  - Scope: album-backed project restore now accepts project-level Photos
    identifiers for split/multiclip timelines whose video clips do not preserve
    `ph://` source paths, attaches the restored project `AVAsset` to matching
    or unidentified project-photo video clips, and avoids logging cancelled
    reattach work as a false `ok` completion.
  - Scope: full-access `asset_not_found` reattach failures now produce a
    user-visible missing-photo status/log instead of silently returning through
    the limited-library-only recovery branch.
  - Scope: playback/timeline display links now resolve to the device maximum
    refresh rate and use a high frame-rate floor instead of the old 30 Hz
    demotion range for drag/playback render clocks.
  - Scope: upward playhead/subtitle handle gestures now present a
    `Subtitle Delete` / `Clip Split` menu. The `Clip Split` action routes
    through the same subtitle timing alignment path as the existing Tab/current
    playhead alignment behavior.
  - Evidence source: latest connected-iPad diagnostic log
    `ios/Reports/Automation/20260707-004501-album-project-picker-stutter-latest-latest.jsonl`
    showed the pre-fix chain
    `project_photo_video_restore_deferred_to_nle` ->
    `nle_photo_library_runtime_reattachment_completed` with
    `failure_reasons=asset_not_found` and `photo_access_status=granted`, plus a
    cancelled false-ok reattach row.
  - Focused connected-iPad tests passed:
    `TaptionTests/ContentViewModelTests/importingProjectLevelPhotoLibraryAISSProjectRestoresSplitClipsWithoutPHSourcePaths`,
    `TaptionTests/ContentViewModelTests/importingProjectLevelPhotoLibraryAISSProjectDefersMixedUnidentifiedVideoSources`,
    `TaptionTests/ContentViewModelTests/importingPhotoLibraryAISSProjectRestoresPHClipsWithNonVideoTypeLabels`,
    `TaptionTests/ContentViewModelTests/photoLibraryRuntimeReattachmentReportsMissingAssetFailureWithoutFalseOK`,
    `TaptionTests/NLEClipStripTimelineLayoutTests/upwardHandleSlicePresentsDeleteOrClipSplitMenu`,
    and
    `TaptionTests/NLEClipStripTimelineLayoutTests/twoFingerSliceKeepsSelectedNLEClipSplitBeforeSubtitleSplit`.
  - Generic iOS build passed with
    `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination
    'generic/platform=iOS' -derivedDataPath
    ios/build/GenericBuildDerivedData-slice-action-menu
    COMPILER_INDEX_STORE_ENABLE=NO build -quiet`.
  - Connected iPad install/launch passed on
    `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`; logs:
    `ios/Reports/Logs/device-install.log`,
    `ios/Reports/Logs/device-launch.log`.
  - Closeout boundary: `photos-album-project-reopen-video-restore-regression`
    is closed in `docs/planning_queue/complete_action_item.md` as
    `CLOSED — owner device-confirmed` after owner direct iPad confirmation.
    Formal same-trace log capture remains optional follow-up evidence, not a
    live-item blocker.
- latest integration-manager / connected-iPad validation harness slice:
  - Scope: `ACTION_ITEMS.md` now includes execution grouping for Dex-managed
    Group A-F fan-out across 보조 개발 채팅1/2/3 and 크PD, plus the explicit
    rule that Jammini/Antigravity is not used while tokens are unavailable.
    The new grouping is an execution addendum and does not change the live item
    count.
  - Scope: `extract_keyboard_focus_incident.py` now emits additive
    `keyboard_focus_matrix` lanes for software-keyboard edit-mode flicker,
    explicit keyboard hide, hardware-keyboard no software-lift, and external
    keyboard route restoration, with a fail-closed
    `--require-keyboard-focus-matrix` mode for current log proof.
  - Scope: `run_connected_ipad_taption_ui_tests.py` adds a physical-iPad-only
    TaptionUITests/XCUITest harness manifest. When a connected iPad is present,
    dry-run reports the concrete `xcodebuild test` command; when no iPad is
    present, it records `skipped_no_connected_ipad` and never substitutes the
    simulator.
  - Script tests passed:
    `python3 -m unittest ios/Scripts/test_extract_keyboard_focus_incident.py ios/Scripts/test_run_connected_ipad_taption_ui_tests.py`
    (`17 tests`).
  - Connected-iPad harness dry-run passed with
    `ios/Scripts/run_connected_ipad_taption_ui_tests.py --dry-run --run-id connected-ipad-taption-ui-tests-root-smoke --manifest-path /tmp/connected-ipad-taption-ui-tests-root-smoke.json`;
    manifest status was `command_available`, the destination used
    `platform=iOS,id=00008112-000964980E45401E`, and
    `simulator_substituted=false`.
  - `git diff --check` passed and live action gate audit remained accounted:
    `blocked_external_gates`, `item_count=15`,
    `safely_blocked_count=15`, `all_local_gates_accounted=True`.
  - Proof boundary: this is scripts/docs/harness readiness only. It does not
    execute a real XCUITest proof run and does not close physical multi-touch,
    real external-keyboard, manual feel, or connected-iPad behavior gates.
- latest external-keyboard regression diagnostic slice:
  - Scope: `GlobalKeyboardShortcutResponder` now logs
    `input_keyboard_responder_lifecycle` and `input_first_responder_probe` so
    missing key input can be classified as first-responder acquisition failure,
    host/window loss, editor-mode resignation, keyboard-retention interception,
    or an explicitly render-spine-enabled session.
  - Scope: `EditorCanvasView` now passes editor-mode and text-input responder
    diagnostics into the shortcut responder and records hardware-keyboard
    presence plus retained-spine flag state on editor-canvas appear.
  - Focused connected-iPad test passed:
    `xcodebuild test -project ios/taption.xcodeproj -scheme Taption
    -destination 'platform=iOS,id=00008112-000964980E45401E'
    -derivedDataPath ios/build/DeviceFocusedTestDerivedData-external-keyboard-responder
    -parallel-testing-enabled NO
    -only-testing:TaptionTests/GlobalKeyboardShortcutResponderTests -quiet`.
  - Generic iOS build passed:
    `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination
    'generic/platform=iOS'
    -derivedDataPath ios/build/GenericBuildDerivedData-external-keyboard-responder
    COMPILER_INDEX_STORE_ENABLE=NO build -quiet`.
  - `git diff --check` passed.
  - This is local source/test/build proof only; `restore-external-keyboard-input-regression`
    remains open until real external-keyboard route logs on connected iPad cover
    the full segment/timeline and editor text-mode route lists.
- latest NLE slice-0 local prerequisite consolidation:
  - Scope: `AutomationLogger` now reuses a cached ISO8601 formatter and a
    retained append file handle; reset paths close the retained handle before
    truncation/removal.
  - Scope: `AudioWaveformExtractor.appendLinearPCMSamples` now uses
    Accelerate/vDSP for Int16 conversion, scaling, and max-magnitude bucket
    reduction while preserving existing `sampleIndex`, `samplesPerPoint`,
    channel, and `frameStride` semantics.
  - Scope: `analyze_nle_perceived_delay.py` now supports
    `--gate-profile {legacy-c1xx-v1,retained-engine-v1}` and fails closed when
    retained-engine evidence is absent.
  - Scope: `extract_keyboard_focus_incident.py` now exposes keyboard
    zero-height / missing text-focus commit classification fields.
  - Scope: screenshot parity tooling is available through
    `compare_screenshots.py` and `run_screenshot_diff_gate.sh`.
  - Scope: actual simulator screenshot parity was captured for
    `nle_multiclip_editor_default` on `iPad Air 11-inch (M4)`. The first
    4-second baseline captured a blank launch frame and was discarded as setup
    failure; the accepted 8-second stable-frame pass produced
    `diff_pixel_count=0`, `diff_ratio=0.0`, `max_channel_delta=0`, and schema
    v1 harness `different_pixel_count=0`. Tracked summary:
    `docs/validation_evidence/nle_screenshot_diff_capture_20260706.json`;
    local ignored artifacts are under `ios/Reports/ScreenshotDiff/`.
  - Scope: `timeline_drag_preview_updated` no longer builds/logs a full
    preview payload for coalesced touch moves. Coalesced moves increment
    `timelineNavigationCoalescedPreviewCount`; the next actual seek emits the
    existing event schema plus `coalesced_preview_count`. `logAutomation` now
    has a lazy fields overload so payload construction is skipped when the
    automation sink is gated off. Tracked summary:
    `docs/validation_evidence/timeline_drag_preview_payload_guard_20260706.json`.
  - Scope: launch-resolved flag freeze now reads targeted NLE/render rollback
    env flags once via static initialization: `TimelineRenderPerformanceTuning`
    pure env flags, `PlaybackTickLeafIsolationPolicy.isEnabled`, and
    `WaveformRetainedRenderWindowPolicy.isEnabled`. Runtime deferral setpoints
    remain mutable under their lock. `WaveformLowResolutionCacheTests` no
    longer use in-process `setenv`; column mode is injected directly. Tracked
    summary:
    `docs/validation_evidence/launch_resolved_flag_freeze_20260706.json`.
  - Scope: C1xx cache-lane freeze source audit is now tracked by
    `docs/validation_evidence/nle_cache_lane_freeze_20260706.json`; current
    baseline counts are 84 owner keys / 88 owner instances and 8 cache tests,
    with product/source caches scanned but excluded from timeline visual
    freeze failures.
  - Scope: retained-engine slice-1 dark spine landed with new
    `TimelineSnapshot` / `TimelineFrameInput`, `TimelineRenderClock`,
    `TimelineTrackHostView`, and `TimelineRenderSpineTests`. The flag
    `AISS_NLE_RENDER_SPINE` defaults off, so this is local compile/focused-test
    proof and not connected-iPad retained-surface behavior proof.
  - CPD route proof: `cpd_delegate.sh --status` returned `status=ready`, and
    `cpd_delegate.sh --probe` produced a physical handoff packet.
  - Focused script tests passed (`57 tests`):
    `test_extract_keyboard_focus_incident.py`,
    `test_analyze_nle_perceived_delay.py`, `test_compare_screenshots.py`,
    `test_audit_live_action_item_gates.py`, and
    `test_write_nle_project_compatibility_report.py`.
  - Focused simulator tests passed on `iPad Air 11-inch (M4)`:
    `AudioWaveformExtractorTests`, `AutomationLoggerTests`,
    `TimelineScrubSeekCoalescerTests`, and
    `ContentViewModelTests/timelineDragSkimmingLogsPreviewAndSeekWithoutDocumentMutation`.
  - Launch-freeze focused simulator tests passed on `iPad Air 11-inch (M4)`:
    `TimelineRenderPerformanceTuningTests`,
    `WaveformLowResolutionCacheTests`,
    `PlaybackTickLeafIsolationPolicyTests`, and
    `WaveformRetainedRenderWindowPolicyTests`.
  - Retained-spine focused simulator test passed on `iPad Air 11-inch (M4)`:
    `TimelineRenderSpineTests`.
  - Cache-freeze focused script test passed:
    `python3 -m unittest ios/Scripts/test_audit_nle_cache_lane_freeze.py`
    (`8 tests`); standalone audit, py_compile, and JSON validation passed.
  - Analyzer tests passed:
    `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py`
    (`28 tests`).
  - Generic iOS build passed:
    `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination
    'generic/platform=iOS' build -quiet`.
  - `git diff --check` passed.
  - This is local source/test/build plus simulator visual fixture proof only;
    connected-iPad NLE responsiveness proof and retained-surface migration
    remain separate.
- latest fullscreen/global-canvas scrub seek coalescing validation:
  - Scope: fullscreen/global-canvas overview scrub now uses AVPlayer
    completion-based in-flight coalescing for mid-scrub seeks, keeping only the
    latest pending seek while a decode seek is in flight.
  - Scope: global-canvas overview preview cadence now matches the default scrub
    cadence safety net and no longer skips visually meaningful frame moves via a
    coarse frame-delta guard.
  - Focused simulator tests passed on `iPad Air 11-inch (M4)`:
    `TimelineScrubSeekCoalescerTests` and
    `ContentViewModelTests/timelineDragSkimmingLogsPreviewAndSeekWithoutDocumentMutation`.
  - Generic iOS build passed:
    `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination
    'generic/platform=iOS' build -quiet`.
  - `git diff --check` passed.
  - This is source/simulator/build proof only; connected-iPad scrub feel and
    retained-surface render-engine proof remain separate.
- latest NLE render-engine slice-0 runbook/screenshot-diff validation:
  - Scope: `write_live_action_item_runbook.py` now targets the 20260706 live
    gate/runbook by default and includes command aids for
    `nle-render-engine-restructure-retained-surfaces`.
  - Scope: `docs/validation_evidence/live_action_item_gates_20260706.json` and
    `docs/validation_evidence/live_action_item_runbook_20260706.md` were
    regenerated from the current 11-item live gate.
  - Scope: `ios/Scripts/screenshot_diff_harness.py` adds a dependency-free
    simulator screenshot PNG diff harness for the retained-surface visual parity
    prerequisite.
  - Focused tests passed (`21 tests`):
    `python3 -m unittest ios/Scripts/test_write_live_action_item_runbook.py ios/Scripts/test_screenshot_diff_harness.py ios/Scripts/test_audit_live_action_item_gates.py`.
  - Live audit passed:
    `python3 ios/Scripts/audit_live_action_item_gates.py --repo-root .
    --require-accounted`; result `status=blocked_external_gates`,
    `all_local_gates_accounted=True`, `item_count=11`,
    `safely_blocked_count=11`.
  - `python3 ios/Scripts/screenshot_diff_harness.py --help` smoke passed.
  - `git diff --check` passed.
  - This entry is scripts/docs proof for the harness landing only; the latest
    actual screenshot capture summary is recorded above. It does not prove
    retained surfaces, alter app Swift/UI, or replace connected-iPad behavior
    proof.
- latest live action gate audit consolidation:
  - Scope: accounted the new NLE render-engine restructure queue item and
    integrated future-device target-family, STT blocked-gate, RNNoise
    blocked-reason, and App Store account-probe audit hardening.
  - Related audit unittest batch passed (`82 tests`):
    `python3 -m unittest ios/Scripts/test_audit_future_device_readiness.py ios/Scripts/test_audit_high_tier_ensemble_exposure_gate.py ios/Scripts/test_audit_medium_model_enablement_gate.py ios/Scripts/test_audit_stt2_regional_model_catalog.py ios/Scripts/test_audit_whisper_vad_benchmark.py ios/Scripts/test_audit_rnnoise_release_surface.py ios/Scripts/test_audit_rnnoise_source_model_acceptance.py ios/Scripts/test_inspect_rnnoise_model_artifact.py ios/Scripts/test_audit_app_store_connect_account_probe.py ios/Scripts/test_audit_live_action_item_gates.py`.
  - Live audit passed:
    `python3 ios/Scripts/audit_live_action_item_gates.py --repo-root .
    --require-accounted`; result `status=blocked_external_gates`,
    `all_local_gates_accounted=True`, `item_count=11`,
    `safely_blocked_count=11`, `accepted_count=0`,
    `ready_for_device_proof_count=0`.
  - `git diff --check` passed.
  - This is scripts/docs audit proof only; it does not claim new app binary,
    connected-iPad behavior, App Store account-side completion, STT2 public
    exposure approval, or RNNoise device/license acceptance.
- latest C170 CADisplayLink/vsync frame timing validation:
  - Scope: `TimelinePlaybackRenderClock` now records CADisplayLink
    `targetTimestamp` intervals and adds `vsync_*` fields to
    `timeline_playback_tick_coalescing_budget`: sample count, p95/max interval,
    expected interval, jitter, inferred dropped-frame count, and source labels.
  - CPD review packet:
    `docs/archive_legacy/handoff_packets_20260708/20260706T115216Z-cpd-c170-cadisplaylink-vsync-frame-timing-instrument.md`
    was 수정채택.
  - Focused simulator test passed on `iPad Air 11-inch (M4)`:
    `vsyncFrameTimingAccumulatorReportsCADisplayLinkBudgetFields`.
  - `git diff --check` passed.
  - Generic iOS build passed:
    `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination
    'generic/platform=iOS' build -quiet`.
  - Connected-iPad install/launch passed on
    `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`; app-container logs were copied to
    `ios/Reports/Automation/20260706-205911-c170-vsync-frame-timing-install-latest.jsonl`
    and `...-input.jsonl`. Those copied logs do not yet contain a fresh
    `vsync_*` playback sample.
  - This is source/simulator/build plus install/log-copy instrumentation proof.
    It does not claim a connected-iPad vsync threshold, physical touch feel, or
    UITouch closure.
- latest P2 NLE undocumented project format gate validation:
  - Scope: `docs/validation_evidence/nle_project_compatibility_report_20260704.json`
    now records LumaFusion `.lfpackage` and VLLO native project formats as
    `blocked_undocumented_project_format`, with native compatibility claims and
    private bundle synthesis disabled. Allowed workflows remain rendered video,
    SRT sidecar, and FCPXML sidecar until documented schema, vendor permission,
    or accepted user-owned export samples exist.
  - Focused report writer test passed:
    `python3 -m unittest ios/Scripts/test_write_nle_project_compatibility_report.py`.
  - NLE-specific audit assertions passed on current main: undocumented format
    blocks are present and the NLE item still has only
    `connected_device_multiclip_touch_proof_missing` as its blocked reason.
  - Full `test_audit_live_action_item_gates.py` remains red because unrelated
    `high-tier-stt1-stt2-vad-ensemble` gates are still expected-failing in the
    current live queue.
  - `git diff --check` passed.
- latest C169 NLE multisource in-flight rebuild coalescing validation:
  - Scope: `scheduleNLEMultisourcePlayerRebuild` now tracks the active
    composition cache key and generation. Same-signature schedule requests while
    a build is already in flight merge playback/focus/speech intent and emit
    `nle_multisource_composition_rebuild_request_coalesced` instead of
    cancelling and rebuilding the same composition.
  - CPD review packet:
    `docs/archive_legacy/handoff_packets_20260708/20260706T114102Z-cpd-nle-multisource-rebuild-coalescing-c169.md`
    was 수정채택.
  - Focused simulator tests passed on `iPad Air 11-inch (M4)`:
    `nlePlaybackRequestCoalescesWithInFlightMediaOpenRebuild`,
    `nlePlaybackToggleRebuildsMissingMultisourcePlayerAndStartsPlayback`,
    `nleMultisourceCompositionRebuildsPlayerAfterSecondClipMetadata`, and
    `nleMultisourceCompositionSkipsRebuildWhenCurrentSignatureIsReady`.
  - `git diff --check` passed.
  - Generic iOS build passed:
    `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination
    'generic/platform=iOS' build -quiet`.
  - This is source/simulator/build proof only; connected-iPad touch feel and
    measured frame-time proof remain separate.
- latest C168 album project split Photos runtime restore validation:
  - Scope: album-backed AISS/NLE projects whose split video clips all point to
    the same Photos local identifier now restore the project Photos asset
    directly and attach that `AVAsset` to every matching NLE runtime clip before
    rebuilding the multisource player.
  - Connected-iPad diagnostic source:
    `ios/Reports/Automation/20260706-202921-ipad-album-project-restore-check-latest.jsonl`.
    The failing session loaded `BMW iX3`, then logged
    `nle_multisource_composition_rebuild_skipped` with
    `status=missing_runtime_asset`, `project_photo_video_restore_deferred_to_nle`,
    and `nle_photo_library_runtime_reattachment_completed` with
    `requested_clip_count=8`, `reattached_clip_count=0`,
    `failed_clip_count=8`, `status=partial`.
  - Focused simulator tests passed on `iPad Air 11-inch (M4)`:
    `importingSplitPhotoLibraryAISSProjectRestoresSharedAlbumRuntimeToAllClips`,
    `importingMulticlipPhotoLibraryAISSProjectDefersDirectRuntimeRestoreToNLE`,
    and
    `importingPhotoLibraryAISSProjectRestoresVideoRuntimeWithoutReplacingProjectState`.
  - `git diff --check` passed.
  - Generic iOS build passed:
    `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination
    'generic/platform=iOS' build -quiet`.
  - This is source/simulator/build proof plus pre-fix connected-iPad diagnostic
    evidence. Fresh installed-iPad reopen of the album project remains separate
    behavior proof.
- latest C167 playback budget source-FPS audit validation:
  - Scope: `swiftui_playback_publish_budget` now logs `source_fps` alongside
    `observer_fps` and `display_fps`, so the runtime budget event can prove
    which source cadence produced the observer cadence. `interaction_frame_budget`
    now requires all three FPS fields numerically.
  - Playback analyzer unit regression passed:
    `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py`
    (`25` tests).
  - Focused simulator test passed on `iPad Air 11-inch (M4)`:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
    'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
    -only-testing:TaptionTests/ContentViewModelTests/playbackTickCoalescesDuplicateLivePositionFramePublisher
    -quiet`.
  - Simulator UITest passed:
    `TEST_FILTER=TaptionUITests/TaptionUITests/testNLEPlaybackPublishLogsBudgetForcedFixture
    ios/Scripts/run_ui_tests.sh`.
  - Runtime log:
    `ios/Reports/Automation/UITests/tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/uitest/TaptionUITests-testNLEPlaybackPublishLogsBudgetForcedFixture/A7317883-8A14-4C6E-A8FF-CE49DFE0B0C1/latest.jsonl`.
  - Analyzer on that runtime log passed with `failures=[]`:
    `python3 ios/Scripts/analyze_nle_perceived_delay.py --log <latest.jsonl>
    --require-event playback_publish --require-event interaction_frame_budget
    --max-frame-time-p95-ms 250`.
  - Observed simulator budget summary:
    `source_fps=30`, `observer_fps=30`, `display_fps=60`,
    `frame_sample_count max=59`, `playback_position_publish_count max=21`,
    `layout_count max=0`, `avplayer_item_rebuild_count max=2`, and
    `dropped_video_frames=0`.
  - Generic iOS build passed:
    `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination
    'generic/platform=iOS' build -quiet`.
  - This is source/simulator/runtime/build proof only; connected-iPad touch
    feel, physical UITouch proof, measured iPad CADisplayLink/vsync frame time,
    and true layoutSubviews counting remain separate.
- latest C166 playback observer source-FPS validation:
  - Scope: `prepareLoadedMediaPlayer(for:)` now passes source/timeline FPS to
    `VideoPlaybackUXController.preparePlayer` once metadata/NLE composition
    state is available, so `clear()` no longer leaves 30fps playback on display
    cadence. `swiftui_playback_publish_budget` now logs `observer_fps` and
    `display_fps`, and `interaction_frame_budget` requires both numeric fields.
  - Playback analyzer unit regression passed:
    `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py`
    (`25` tests).
  - Focused simulator test passed on `iPad Air 11-inch (M4)`:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
    'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
    -only-testing:TaptionTests/ContentViewModelTests/playbackTickCoalescesDuplicateLivePositionFramePublisher
    -quiet`.
  - Simulator UITest passed:
    `TEST_FILTER=TaptionUITests/TaptionUITests/testNLEPlaybackPublishLogsBudgetForcedFixture
    Scripts/run_ui_tests.sh`.
  - Runtime log:
    `ios/Reports/Automation/UITests/tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/uitest/TaptionUITests-testNLEPlaybackPublishLogsBudgetForcedFixture/F278B4BC-FF56-4D12-8C9D-B91970533104/latest.jsonl`.
  - Analyzer on that runtime log passed with `failures=[]`:
    `python3 ios/Scripts/analyze_nle_perceived_delay.py --log <latest.jsonl>
    --require-event playback_publish --require-event interaction_frame_budget
    --max-frame-time-p95-ms 250`.
  - C165 -> C166 simulator max comparison:
    `frame_sample_count 113 -> 58`,
    `active_subtitle_projection_reuse_count 113 -> 58`,
    `c109_playback_position_publish_coalesced_count 71 -> 36`,
    `playback_position_publish_skip_count 21 -> 1`, `observer_fps=30`,
    `display_fps=60`, and `dropped_video_frames=0`.
  - Generic iOS build passed:
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination
    'generic/platform=iOS' build -quiet`.
  - KPD `20260706T110245Z-cpd` recommended in-flight composition cache-key
    coalescing; this batch instead fixes the directly observed source-FPS
    handoff root cause and leaves coalescing as a next rebuild-reduction
    candidate.
  - This is source/simulator/runtime/build proof only; connected-iPad touch
    feel, physical UITouch proof, measured iPad CADisplayLink/vsync frame time,
    true layoutSubviews counting, and in-flight rebuild coalescing remain
    separate.
- latest C165 playback frame-budget runtime validation:
  - Scope: `TaptionUITests/TaptionUITests/testNLEPlaybackPublishLogsBudgetForcedFixture`
    now waits for C164 fields on the existing `swiftui_playback_publish_budget`
    runtime event with `frame_sample_count >= 1` and
    `frame_time_source=playback_time_observer_callback_interval`.
  - Simulator UITest passed:
    `TEST_FILTER=TaptionUITests/TaptionUITests/testNLEPlaybackPublishLogsBudgetForcedFixture
    Scripts/run_ui_tests.sh`.
  - Runtime log:
    `ios/Reports/Automation/UITests/tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/uitest/TaptionUITests-testNLEPlaybackPublishLogsBudgetForcedFixture/77C5EE82-948C-43DF-B7D5-917102F5144D/latest.jsonl`.
  - Analyzer on that runtime log passed with `failures=[]`:
    `python3 ios/Scripts/analyze_nle_perceived_delay.py --log <latest.jsonl>
    --require-event playback_publish --require-event interaction_frame_budget
    --max-frame-time-p95-ms 250`.
  - Observed simulator budget summary:
    `frame_sample_count max=113`, `frame_time_p95_ms max=24.51`,
    `frame_time_max_ms max=59.11`, `playback_position_publish_count max=21`,
    `dropped_video_frames max=0`, `avplayer_item_rebuild_count max=2`.
  - This is simulator runtime proof only; connected-iPad drag/touch feel,
    physical UITouch proof, measured iPad CADisplayLink/vsync frame time, and
    true layoutSubviews counting remain separate.
- latest C164 per-interaction playback frame-budget validation:
  - Scope: existing `swiftui_playback_publish_budget` logs now include
    playback time-observer callback p95/max proxy fields, sample count,
    dropped-frame access-log window value, SwiftUI publish-pass layout proxy,
    and actual `AVPlayerItem` rebuild count. The analyzer has a new
    `interaction_frame_budget` alias over that existing event plus optional
    `--max-frame-time-p95-ms`.
  - `python3 -m py_compile ios/Scripts/analyze_nle_perceived_delay.py` passed.
  - Playback analyzer unit regression passed:
    `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py`
    (`25` tests).
  - Focused simulator test passed on `iPad Air 11-inch (M4)`:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
    'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
    -only-testing:TaptionTests/ContentViewModelTests/playbackTickCoalescesDuplicateLivePositionFramePublisher
    -quiet`.
  - `git diff --check` passed.
  - Generic iOS build passed:
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination
    'generic/platform=iOS' build -quiet`.
  - KPD `20260706T104618Z-cpd` recommended additive fields on the existing
    `swiftui_playback_publish_budget` event; this patch follows that, with an
    actual `AVPlayerItem` rebuild counter for finer granularity.
  - This is source/simulator/build proof only; connected-iPad touch feel,
    physical UITouch proof, measured CADisplayLink/vsync frame time, and true
    layoutSubviews counting remain separate.
- latest C163 global-canvas primitive batching validation:
  - Scope: `SubtitleGlobalCanvasView.drawSegments` now batches regular and
    overlap segment fill/stroke into lane-level paths instead of issuing
    per-segment `Path(rect)` fill/stroke calls. This reduces global-canvas
    primitive pressure while preserving existing visual semantics.
  - `git diff --check` passed.
  - Focused simulator test passed on `iPad Air 11-inch (M4)`:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
    'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
    -only-testing:TaptionTests/NLEClipStripTimelineLayoutTests/globalCanvasSegmentDrawingBatchesLanePaths
    -quiet`.
  - Adjacent focused suite passed on `iPad Air 11-inch (M4)`:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
    'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
    -only-testing:TaptionTests/NLEClipStripTimelineLayoutTests -quiet`.
  - Generic iOS build passed:
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination
    'generic/platform=iOS' build -quiet`.
  - Playback analyzer unit regression passed:
    `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py`
    (`24` tests).
  - KPD `20260706T103902Z-cpd` recommended per-interaction frame-budget
    instrumentation as the next measurement slice; this C163 patch is the
    smaller fresh primitive-reduction slice and does not replace that next
    instrumentation gate.
  - This is source/simulator/build proof only; connected-iPad drag/touch feel,
    physical UITouch proof, and measured iPad frame budget remain separate.
- latest C162 NLE clip boundary snap validation:
  - Scope: selected NLE clip trim/lengthen now resolves the requested boundary
    frame through the same magnetic snap candidate set used for subtitle/cut
    boundaries, so clip boundaries can snap to nearby subtitle edges and exact
    NLE clip/cut boundaries before the timeline planner applies the delta.
  - `nle_clip_adjusted` now logs `requested_frame_delta`,
    `clip_boundary_snapped`, `clip_boundary_snap_frame`, and
    `clip_boundary_snap_kind` separately from `applied_frame_delta`.
  - `git diff --check` passed.
  - Focused simulator tests passed on `iPad Air 11-inch (M4)`:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
    'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
    -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipTrailingTrimSnapsClipBoundaryToNearbySubtitleEdge
    -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipTrailingLengthenSnapsClipBoundaryToNextClipBoundary
    -quiet`.
  - Existing adjacent NLE tests passed on `iPad Air 11-inch (M4)`:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
    'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
    -only-testing:TaptionTests/ContentViewModelTests/nleClipSplitSnapsNearbySubtitleEdgesToNewClipBoundaryAndUndoRestores
    -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipAdjustmentTrimsVADRangesAndRecordsUndoSnapshot
    -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipSplitCutsManifestClipAtPlayhead
    -only-testing:TaptionTests/ContentViewModelTests/selectedNLEClipSplitReusesVADRangesAndRecordsUndoSnapshot
    -quiet`.
  - Generic iOS build passed:
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination
    'generic/platform=iOS' build -quiet`.
  - A broad `ContentViewModelTests` class-level selection was attempted but
    exited with Xcode/Swift Testing listing every test name as failed; it is not
    counted as product proof. The changed NLE paths are covered by the focused
    tests above.
  - This is source/simulator/build proof only; connected-iPad drag/touch feel
    proof and physical UITouch proof remain separate.
- latest C161 global-canvas / Whisper diagnostic pass validation:
  - Scope: fit-to-view global-canvas scrub now avoids redundant
    `TimelineViewportState` reset/publish churn when the viewport is already
    settled at fit, and progressive Whisper generated-segment diagnostics now
    compute one-line, short-duration, and long-duration counts in one pass.
  - `git diff --check` passed.
  - Focused simulator tests passed on `iPad Air 11-inch (M4)`:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
    'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
    -only-testing:TaptionTests/TimelineViewportStateTests/fitToViewResetReportsSettledStateForNoOpGlobalCanvasScrubs
    -only-testing:TaptionTests/NLEClipStripTimelineLayoutTests/globalCanvasFitToViewScrubAvoidsRedundantViewportResetPublish
    -only-testing:TaptionTests/ContentViewModelTests/whisperProgressiveSnapshotApplyPlanUsesSingleRowStatsPassAndSortedProtectedRanges
    -quiet`.
  - Generic iOS build passed:
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination
    'generic/platform=iOS' build -quiet`.
  - Playback analyzer unit regression passed:
    `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py`
    (`24` tests).
  - This is source/simulator/build proof only; connected-iPad drag/touch
    runtime proof and Recognition latency / STT quality proof remain separate.
- latest v01.00.63 release-candidate validation:
  - `cd ios && Scripts/validate_version.sh` passed with
    `Version OK: 01.00.63`.
  - `git diff --check` passed.
  - Release archive passed with signing enabled:
    `ios/Reports/Archives/Taption-01.00.63-120.xcarchive`.
  - App Store Connect export passed:
    `ios/Reports/TestFlightExport/01.00.63-120/Taption.ipa`.
  - TestFlight upload passed. App Store Connect processing returned
    `VALID` / `INTERNAL_ONLY` for build `120`; delivery UUID
    `11eede48-f022-43b7-83f5-6949bc34aa99`.
  - IPA size: `27M` (`27.0MB`); app bundle `43.4MB`; archive `99.9MB`;
    executable `42.5MB`; IPA sha256
    `2bdaea3649de97fa4606876d9f9383908c13aaaed7671a224c7099231824cfbc`.
    Size evidence:
    `docs/validation_evidence/release_binary_size_observations_01.00.63_120.json`;
    versioned duplicate of the latest generic size observation file.
  - This is TestFlight delivery proof only; connected-iPad runtime drag/touch
    and album-project manual proof remain separate.
- latest C160 editor interaction / album-project restore validation:
  - Scope: two-finger tap no longer triggers trackpad tab-timing, the main
    playback transport now owns the `I` timing-align button, single-finger
    playhead-handle slice routes to subtitle/diamond timing alignment, NLE clip
    split snaps nearby subtitle edges to the new clip boundary, playhead snap
    candidates include NLE clip boundaries, photo-library `.aissproj` restore is
    deferred until project state is applied, and fullscreen/global-canvas drag
    uses the overview seek throttle plus a reference-owned timeline interaction
    state store.
  - `git diff --check` passed.
  - Focused simulator tests passed on `iPad Air 11-inch (M4)`:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
    'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
    -only-testing:TaptionTests/ContentViewModelTests/nleClipSplitSnapsNearbySubtitleEdgesToNewClipBoundaryAndUndoRestores
    -only-testing:TaptionTests/ContentViewModelTests/openingRecentPhotoLibraryAISSProjectRestoresAlbumVideoRuntime
    -only-testing:TaptionTests/ContentViewModelTests/playheadSnapCandidateIndexIncludesNLEClipBoundaries
    -only-testing:TaptionTests/ContentViewModelTests/playheadSnapCandidateCacheInvalidatesWhenNLEClipBoundariesChange
    -only-testing:TaptionTests/EditorCanvasPopupKeyboardCleanupSourceTests/globalCanvasScrubAlwaysUsesOverviewSeekThrottle
    -quiet`.
  - Focused store tests passed on `iPad Air 11-inch (M4)`:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
    'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
    -only-testing:TaptionTests/TimelineInteractionStateStoreTests -quiet`.
  - Generic iOS build passed:
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination
    'generic/platform=iOS' build -quiet`.
  - This is source/simulator/build proof for the changed behavior; connected-iPad
    runtime drag/touch/photo-library manual proof remains separate. The
    v01.00.63 TestFlight delivery above proves distribution only, not runtime
    behavior.
- latest C159 progressive Whisper snapshot apply validation:
  - Scope: progressive Whisper snapshot apply now computes stable/recognizing
    row counts and recognizing row IDs with one `WhisperProgressiveSnapshotRowStats`
    pass, and filters protected generated rows through sorted protected ranges
    with early exit.
  - `git diff --check` passed.
  - Focused simulator tests passed on `iPad Air 11-inch (M4)`:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
    'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
    -only-testing:TaptionTests/ContentViewModelTests/whisperProgressiveSnapshotApplyPlanUsesSingleRowStatsPassAndSortedProtectedRanges
    -only-testing:TaptionTests/ContentViewModelTests/whisperProgressiveUserEditSuppressesLaterOverlappingNewIDRows
    -derivedDataPath /tmp/taption-c159-whisper-progressive-dd
    CODE_SIGNING_ALLOWED=NO -quiet`.
  - Generic iOS build passed:
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination
    'generic/platform=iOS' -derivedDataPath
    /tmp/taption-c159-whisper-progressive-build-dd CODE_SIGNING_ALLOWED=NO
    build -quiet`.
  - Connected-iPad Recognition latency / heartbeat p95 / final STT accuracy is
    not claimed for this source/simulator/build throughput slice.
- latest C158 launch-path built-in subtitle font normalization validation:
  - Scope: built-in subtitle font normalization now returns without touching
    `CustomFontLibraryCatalog.registeredSnapshot()`, and `ContentViewModel.init`
    no longer forces `registeredSnapshot(forceReload: true)`.
  - `git diff --check` passed.
  - Focused simulator test passed on `iPad Air 11-inch (M4)`:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
    'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
    -only-testing:TaptionTests/CustomFontLibraryStoreTests -derivedDataPath
    /tmp/taption-c158-font-launch-dd -quiet`.
  - Generic iOS build first failed from `/tmp` generated DerivedData exhaustion
    (`No space left on device`); after removing generated `/tmp/taption-*dd`
    build directories, the same generic build passed:
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination
    'generic/platform=iOS' -derivedDataPath
    /tmp/taption-c158-font-launch-build-dd CODE_SIGNING_ALLOWED=NO build
    -quiet`.
  - Measured cold-launch p95 / connected-iPad behavior proof is not claimed for
    this source/build-validated hot-path reduction.
- latest C157 launch-path temporary-workspace usage validation:
  - Scope: `ContentViewModel.init` now starts `temporaryWorkspaceUsage` at
    `.empty` and defers `TaptionTemporaryWorkspace.usage()` until Settings popup
    presentation, removing a launch-path file-tree scan while preserving
    Settings display freshness.
  - `git diff --check` passed.
  - Focused simulator source test passed on `iPad Air 11-inch (M4)`:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
    'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
    -only-testing:TaptionTests/EditorCanvasPopupKeyboardCleanupSourceTests
    -derivedDataPath /tmp/taption-c157-launch-usage-dd -quiet`.
  - Generic iOS build passed:
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination
    'generic/platform=iOS' -derivedDataPath
    /tmp/taption-c157-launch-usage-build-dd CODE_SIGNING_ALLOWED=NO build
    -quiet`.
  - Measured cold-launch p95 / connected-iPad behavior proof is not claimed for
    this source/build-validated hot-path reduction.
- latest C156 NLE clip-segment Canvas primitive validation:
  - Scope: `WaveformPanelView.nleClipSegmentBoxes` now renders multiclip
    segment fills/strokes through one SwiftUI `Canvas` instead of per-block
    `RoundedRectangle` fill/overlay primitives. The blue 50% opacity 1-pixel
    separation border remains.
  - `git diff --check` passed.
  - Focused simulator test passed on `iPad Air 11-inch (M4)`:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination
    'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
    -only-testing:TaptionTests/NLEClipStripTimelineLayoutTests -derivedDataPath
    /tmp/taption-c156-clip-canvas-dd -quiet`.
  - Generic iOS build passed:
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination
    'generic/platform=iOS' -derivedDataPath
    /tmp/taption-c156-clip-canvas-build-dd CODE_SIGNING_ALLOWED=NO build
    -quiet`.
  - Connected-iPad physical UITouch / CPU p95 proof is not claimed for this
    simulator-feasible source/render slice.
- latest KPD/NLE 100 transition-structure source validation:
  - KPD/Claude Code route passed `cpd_delegate.sh --status` and produced
    `docs/archive_legacy/handoff_packets_20260708/20260706T002412Z-cpd-nle-100-transition-structure-audit.md`.
  - `git diff --check` passed.
  - Generic iOS build passed:
    `ios/Reports/Logs/vad-speech-region-cache-generic-ios-build.log`.
  - Simulator test-target compile passed:
    `ios/Reports/Logs/vad-speech-region-cache-build-for-testing.log`.
  - Focused runtime execution is not claimed because repeated simulator runs
    failed before test-body execution with `FBSOpenApplicationServiceErrorDomain`
    / `Busy`; latest saved log:
    `ios/Reports/Logs/vad-speech-region-cache-focused-inflight-test.log`.
  - This is source/test/build proof only. Fresh connected-iPad behavior proof
    for dirty waveform/VAD cache provenance and physical UITouch closure remain
    separate gates in `docs/planning_queue/ACTION_ITEMS.md`.
- latest NLE behavior snapshot token: NLE C97 playback projection reuse lineage,
  C130 boundary-stress gate hardening, C129 playback deferral, C128 playback
  boundary snapshot, and playhead/widget guard proof.
- latest connected-iPad NLE playback proof passed for `01.00.48 (104)` in
  `ios/Reports/NLEValidationMatrix/current-head-final-nle-playback-proof-20260702T124801Z/`;
  strict real-device proof gate passed with `status=proved` for
  `current-head-final-nle-real-device-proof-20260702T124801Z-cpu66`.
- latest connected-iPad NLE visual proof reference is
  `ios/Reports/BetaDeviceTest/current-head-av1-audit-visual-proof-20260702T131309Z/`;
  it predates the `01.00.56 (113)` version bump and is not current-head
  behavior proof for this delivery build. The AV1 wording-current-path audit
  quirk is closed by `audit_av1_current_path.py`; the portrait keyboard/touch
  proof is closed by
  `ios/Reports/BetaDeviceTest/portrait-keyboard-touch-basic-current-20260702T133923Z/`;
  current-head NLE behavior proof and representative AV1 route
  thermal/performance/cancel/retry proof remain separate open gates.
- latest v01.00.62 release-candidate validation:
  - `cd ios && Scripts/validate_version.sh` passed with
    `Version OK: 01.00.62`.
  - `git diff --check` passed.
  - Generic iOS compile build passed with SwiftPM package fetch isolated
    through a temporary HOME and code signing disabled for compile-only
    validation:
    `HOME=/tmp/taption-xcode-home-010062-119 xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath /tmp/taption-010062-119-package-dd -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile -skipPackagePluginValidation -skipMacroValidation CODE_SIGNING_ALLOWED=NO build -quiet`.
  - TestFlight archive/export/upload passed:
    archive `ios/Reports/Archives/Taption-01.00.62-119.xcarchive`, IPA
    `ios/Reports/TestFlightExport/01.00.62-119/Taption.ipa` (`27M`,
    `27.0MB`), delivery UUID `383ebe2a-b5bf-4993-9df5-dbee6c8e0c40`,
    App Store Connect `VALID` / `INTERNAL_ONLY`.
  - Connected-iPad install/launch was not rerun for this TestFlight upload;
    build delivery and connected-device runtime behavior remain separate proof
    surfaces.
  - Binary-size observation:
    `docs/validation_evidence/release_binary_size_observations_01.00.62_119.json`;
    app bundle `43.4MB`, archive `99.7MB`, executable `42.4MB`, IPA sha256
    `790779e201d7128281015f2734e9dc98acb15404a3c775e57cbe46af3a10c318`.
- previous v01.00.61 release-candidate validation:
  - `cd ios && Scripts/validate_version.sh` passed with
    `Version OK: 01.00.61`.
  - `git diff --check` passed.
  - Generic iOS build passed with SwiftPM package fetch isolated through a
    temporary HOME to avoid a local keychain credential lookup hang, then reused
    the resolved package artifact cache:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath /tmp/taption-010061-118-package-dd -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile -skipPackagePluginValidation -skipMacroValidation build -quiet`.
  - TestFlight archive/export/upload passed:
    archive `ios/Reports/Archives/Taption-01.00.61-118.xcarchive`, IPA
    `ios/Reports/TestFlightExport/01.00.61-118/Taption.ipa` (`27M`,
    `27.0MB`), delivery UUID `2bf83985-935a-4d82-801e-aba68dc51e5a`,
    App Store Connect `VALID` / `INTERNAL_ONLY`.
  - Connected-iPad install/launch was not rerun for this TestFlight upload;
    build delivery and connected-device runtime behavior remain separate proof
    surfaces.
  - Binary-size observation:
    `docs/validation_evidence/release_binary_size_observations_01.00.61_118.json`;
    app bundle `43.4MB`, archive `99.6MB`, executable `42.4MB`, IPA sha256
    `cbda628f361ebec534f9f3f1e8afc2edf7cc8d2fc0afeefddee08aebfd181868`.
- previous v01.00.60 release-candidate validation:
  - `cd ios && Scripts/validate_version.sh` passed with
    `Version OK: 01.00.60`.
  - `git diff --check` passed.
  - Test target compile passed:
    `cd ios && xcodebuild build-for-testing -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)' -quiet`.
  - Generic iOS build passed:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
  - TestFlight archive/export/upload passed:
    archive `ios/Reports/Archives/Taption-01.00.60-117.xcarchive`, IPA
    `ios/Reports/TestFlightExport/01.00.60-117/Taption.ipa` (`27M`,
    `26.9MB`), delivery UUID `43cb503f-c925-4bd3-87dd-d6040141e4c2`,
    App Store Connect `VALID` / `INTERNAL_ONLY`.
  - Connected-iPad install/launch was not rerun for this TestFlight upload;
    build delivery and connected-device runtime behavior remain separate proof
    surfaces.
  - Binary-size observation:
    `docs/validation_evidence/release_binary_size_observations_01.00.60_117.json`;
    app bundle `43.3MB`, archive `99.3MB`, executable `42.3MB`, IPA sha256
    `098a7f205bb8f595b7c59755e72986643c4ffcfc77da4fa6830d7a5eda5207c7`.
- latest waveform persistent-cache source/build validation:
  - Connected-iPad app-container logs copied from the installed app at
    `ios/Reports/Automation/20260706-084121-ipad-keyboard-trackpad-precommit-existing-app-latest.jsonl`
    show repeated waveform extraction after the previous partial-publish fix:
    `32` `waveform_load_started`, `32` `waveform_loaded`, and `2192`
    historical `waveform_partial_loaded` rows. The repeated long project
    `내 프로젝트 (9).mp4` still ended at `12540ms`, `9565ms`, and `9337ms`
    in later sessions, which points to process-only waveform memoization.
  - `WaveformAsyncLoader` now persists non-empty peak arrays to a capped
    caches-directory store and exposes `cache_hit` / `cache_source` through
    `waveform_loaded` logs. Expected proof after reinstall/reopen is
    `cache_source=disk` for the repeated same file/photo/NLE cache key.
  - Generic iOS build passed:
    `ios/Reports/Logs/waveform-persistent-cache-generic-ios-build.log`.
  - Test bundle compile passed:
    `ios/Reports/Logs/waveform-persistent-cache-build-for-testing.log`.
  - Focused `WaveformAsyncLoaderTests` execution was attempted on iPad Pro
    11-inch (M5) and iPad Air 11-inch (M4) simulators, but each post-build run
    failed before test-body execution with Simulator
    `FBSOpenApplicationServiceErrorDomain` / `Busy` preflight. This is recorded
    in `ios/Reports/Logs/waveform-persistent-cache-focused-tests-rerun.log`
    and `ios/Reports/Logs/waveform-persistent-cache-focused-tests-ipad-air.log`
    as launch noise, not a test assertion failure.
  - Fresh connected-iPad runtime proof of the dirty build is not claimed here:
    the latest install attempt remains blocked by device staging storage
    (`ios/Reports/Logs/cut-boundary-persistence-focused-tests-ipad-storage-blocked.log`).
- latest waveform partial visible-cache validation:
  - Copied iPad app-container log
    `ios/Reports/Automation/20260705-180551-ipad-waveform-canvas-content-invalidation-latest.jsonl`
    showed valid partial peaks (`34429`) arriving within `58-84ms`, while final
    visible closeout waited for `waveform_loaded` around `3.6-4.0s`.
  - `ContentViewModel.applyWaveformLoadProgress` now builds/applies a bounded
    visible `WaveformLowResolutionCache` from valid partial peaks and logs
    `render_applied=true`; final `waveform_loaded` still closes the request.
  - Passed `git diff --check`.
  - Focused simulator tests passed on `iPad (A16)`:
    `ContentViewModelTests/waveformProgressNotificationAppliesPartialToVisibleCacheWhileLoading`
    and `ContentViewModelTests/waveformProgressApplicationCapsNoisyPartialUpdates`.
  - Generic iOS build passed:
    `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath /tmp/taption-waveform-generic-dd build -quiet`.
  - Fresh connected-iPad collection was not available: iCloud `TaptionLogs`
    contained only `.DS_Store`, and `collect_device_automation_log.sh` failed
    with `CoreDeviceError 1011` because the iPad was unavailable.
- latest VAD/speech-region persistent-cache source/build validation:
  - Device-inside baseline logs copied from installed build `116` at
    `ios/Reports/Automation/20260706-092006-ipad-device-inside-*` show `32`
    `waveform_load_started`, `32` `waveform_loaded`, `2192`
    `waveform_partial_loaded`, and one `waveform_speech_region_loaded` event.
    They contain no new VAD cache provenance fields and do not prove this source
    patch.
  - `WaveformSpeechRegionAsyncLoader` now persists non-empty speech ranges in a
    bounded caches-directory store, rehydrates memory on disk hit, skips empty
    VAD results in memory/disk, and reports `cache_hit/cache_source` on
    speech-region results. The combined waveform+speech reader reports
    `combined_memory` / `combined_disk` through top-level, waveform, and
    speech-region diagnostics.
  - `git diff --check`, generic iOS build, and simulator test-target
    `build-for-testing` passed in the KPD/NLE 100 transition validation batch
    above. Focused runtime execution is not claimed because the simulator
    runner failed before test-body execution with `FBSOpenApplicationServiceErrorDomain`
    / `Busy`.
  - Fresh current-HEAD connected-iPad runtime proof remains open until device
    staging storage is freed and same-media relaunch/reopen logs show
    `cache_hit=true` with `cache_source=disk` or `combined_disk`.
- latest dirty keyboard/trackpad/tab-timing source validation:
  - Focused simulator tests passed:
    `ios/Reports/Logs/dirty-keyboard-trackpad-focused-tests.log`. Covered
    selected NLE clip split source shape, Timeline Trackpad two-finger policy,
    popup keyboard cleanup source guard, subtitle boundary overwrite/tolerance,
    and Tab Timing near/far fallback behavior.
  - Generic iOS build passed before the waveform persistent-cache patch:
    `ios/Reports/Logs/dirty-keyboard-trackpad-generic-ios-build.log`; final
    generic iOS build also passed in
    `ios/Reports/Logs/waveform-persistent-cache-generic-ios-build.log`.
  - Connected-iPad logs copied to
    `ios/Reports/Automation/20260706-084121-ipad-keyboard-trackpad-precommit-existing-app-*`
    were collected from the already installed app `01.00.59 (116)`. They are
    current device-inside state evidence only, not dirty-build behavior proof.
- latest NLE waveform clip-block sharing validation:
  - Three read-only subagents were used before closeout: Peirce reviewed
    touch/keyboard proof gaps, Leibniz recommended VAD/speech-region disk cache
    as the next subtitle-generation speed slice, and Gauss reviewed safe
    device-inside log collection plus the current iPad storage blocker.
  - `WaveformPanelView` now computes NLE clip-strip blocks once per render pass
    and shares them between the waveform overlay and widget segment boxes,
    avoiding duplicate clip filter/sort/map work on the waveform/timeline
    surface.
  - Source check passed:
    `python3` assertion that `WaveformPanelView.swift` contains exactly one
    `NLEMulticlipTimelinePlanner.clipStripBlocks(` call.
  - Focused simulator test passed:
    `ios/Reports/Logs/nle-waveform-clip-block-share-focused-test.log`.
  - Test bundle compile passed:
    `ios/Reports/Logs/nle-waveform-clip-block-share-build-for-testing.log`.
  - Generic iOS build passed:
    `ios/Reports/Logs/nle-waveform-clip-block-share-generic-ios-build.log`.
  - Device-inside log collection passed without install/delete:
    `ios/Reports/Automation/20260706-090158-goal-continuation-device-inside-log-postcache-*`.
    These logs are still installed build `116` state evidence only and contain
    `0` `cache_hit/cache_source` rows, so they do not prove current-HEAD
    waveform disk-cache runtime behavior.
- previous v01.00.58 release-candidate validation:
  - `cd ios && Scripts/validate_version.sh` passed with
    `Version OK: 01.00.58`.
  - `git diff --check` passed.
  - Focused script/analyzer tests passed:
    `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py ios/Scripts/test_analyze_beta_device_test.py ios/Scripts/test_extract_keyboard_focus_incident.py`.
  - Shell syntax passed:
    `bash -n ios/Scripts/run_stt_prewarm_touch_overlap_xcui_device_test.sh`.
  - Generic iOS build passed:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
  - Connected-iPad focused waveform runtime tests passed:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'id=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E' -parallel-testing-enabled NO -only-testing:TaptionTests/ContentViewModelTests/waveformProgressNotificationRecordsPartialWithoutReplacingVisibleCache -only-testing:TaptionTests/ContentViewModelTests/waveformProgressApplicationCapsNoisyPartialUpdates -only-testing:TaptionTests/ContentViewModelTests/waveformLoadingStateCommitsAsyncCacheWithoutBlockingEditor -only-testing:TaptionTests/AudioWaveformExtractorTests/testWaveformProgressPublishPolicyCapsDenseLongRunningSnapshots -only-testing:TaptionTests/AudioWaveformExtractorTests/testWaveformProgressPublishPolicyLeavesNearCompleteSnapshotForFinalLoadedResult -only-testing:TaptionTests/WaveformAsyncLoaderTests/testDetachedLoaderBuildsCacheWithInjectedExtractor -quiet`.
  - Source-level keyboard cleanup guard passed:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)' -parallel-testing-enabled NO -only-testing:TaptionTests/EditorCanvasPopupKeyboardCleanupSourceTests -quiet`.
  - TestFlight archive/export/upload passed:
    archive `ios/Reports/Archives/Taption-01.00.58-115.xcarchive`, IPA
    `ios/Reports/TestFlightExport/01.00.58-115/Taption.ipa` (`27M`,
    `26.8MB`), delivery UUID `3906a8cc-4e29-4228-932a-22f183b4ef95`, App Store
    Connect `VALID` / `INTERNAL_ONLY`.
  - Binary-size observation: app bundle `43.2MB`, archive `98.9MB`, executable
    `42.2MB`, IPA sha256
    `caaf290ed3c8ce735ecfadfc9c789f0f76e324e134bd343b629f9e2f151af0fd`.
- previous v01.00.57 release-candidate validation:
  - `cd ios && Scripts/validate_version.sh` passed with
    `Version OK: 01.00.57`.
  - `git diff --check` passed.
  - Focused connected-iPad render-clock/static-fill tests passed:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'id=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E' -parallel-testing-enabled NO -only-testing:TaptionTests/TimelinePlaybackRenderClockPublishPolicyTests -only-testing:TaptionTests/SegmentTimelineChromeStyleResolverTests/staticFillPrimitiveFactoryMatchesStaticResolverFillContract -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests/staticFillSurfaceCacheReusesSameInputResolutionFastPath -quiet`.
  - Generic iOS build passed:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
  - TestFlight archive/export/upload passed:
    archive `ios/Reports/Archives/Taption-01.00.57-114.xcarchive`, IPA
    `ios/Reports/TestFlightExport/01.00.57-114/Taption.ipa` (`27M`), delivery
    UUID `fa650498-94e4-4258-8ec3-1d86dbe40bad`, App Store Connect
    `VALID` / `INTERNAL_ONLY`.
  - Connected-iPad strict NLE text-visible proof passed:
    `ios/Reports/BetaDeviceTest/c148-highzoom-renderclock-24hz-text-visible-20260705T211252Z/`
    completed with `failures=[]`, app `01.00.57 (114)`, CPU p95 `77.4`,
    frame drops `0`, display/source/observer max `120/30/30`, C112 target
    visual publish p95 `24.0Hz`, C112 visual publish p95 `20.86Hz`, and
    waveform `partial/loaded` at `408ms/929ms`.
  - C146/C147 same-build strict proof attempts
    `ios/Reports/BetaDeviceTest/c146-static-fill-fastpath-text-visible-20260705T210602Z/`
    and
    `ios/Reports/BetaDeviceTest/c147-static-fill-signature-fastpath-text-visible-20260705T210956Z/`
    installed and ran app `01.00.57 (114)` but failed the strict CPU gate at
    `81.2` / `81.3`; this is the before/after boundary for the high-zoom 24Hz
    render-clock policy.
  - Connected-iPad device-inside log collection
    `ios/Reports/Automation/20260706-055134-goal-continuation-current-device-log-*`
    wrote keyboard incident summary
    `ios/Reports/Automation/20260706-055134-goal-continuation-current-device-log-keyboard-focus.json`
    with `final_keyboard_visible=false`, `final_keyboard_height=0.0`, and
    `stuck_candidate=false`. This is current-log non-repro evidence, not
    affected-workflow keyboard closure.
  - Focused keyboard XCUITest attempt
    `ios/Reports/BetaDeviceTest/20260706T0554-keyboard-stuck-focused-current/`
    reached build-for-testing and copied app-container logs, but failed before
    workflow execution with `Timed out while enabling automation mode`.
- previous v01.00.56 release-preflight validation:
  - `cd ios && Scripts/validate_version.sh` passed with
    `Version OK: 01.00.56`.
  - `git diff --check` passed.
  - Build113 release validation keeps prior connected-iPad behavior proofs as
    baseline evidence and does not claim a new build113 behavior proof.
  - Generic iOS build passed:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
  - Focused Swift version test passed on iPad Air 13-inch (M4) simulator by
    explicit simulator ID after name-only destination matched duplicate devices.
  - Focused release-gate unit tests passed:
    `python3 -m unittest ios/Scripts/test_audit_future_device_readiness.py ios/Scripts/test_audit_whisper_model_storage_surface.py ios/Scripts/test_audit_rnnoise_source_model_acceptance.py ios/Scripts/test_audit_high_tier_ensemble_exposure_gate.py`.
  - TestFlight archive/export/upload passed for
    `ios/Reports/Archives/Taption-01.00.56-113.xcarchive` and
    `ios/Reports/TestFlightExport/01.00.56-113/Taption.ipa`; App Store Connect
    returned `VALID` / `INTERNAL_ONLY`, delivery UUID
    `81a21000-87df-4566-8dbc-d3ee2b989c4e`.
  - Binary-size observation refreshed:
    IPA `25.6MB`, app bundle `41.9MB`, archive `93.1MB`.
  - App Store public support/marketing rendered URL proof passed after moving
    `marketingURL` and `supportURL` to the public GitHub support README:
    `python3 ios/Scripts/audit_paid_public_release_surface.py --repo-root . --url-render-proof docs/validation_evidence/app_store_url_render_proof_20260703.json --require-pass`.
  - Read-only App Store Connect account probe passed as safely blocked:
    `python3 ios/Scripts/audit_app_store_connect_account_probe.py --repo-root . --require-blocked`.
    Build `113` is valid on App Store Connect, but App Store Text for version
    `01.00.56` has not been created, so account-side metadata/privacy/
    screenshots/review notes/pricing proof remains open.
  - Build113 App Store local/source closeout rerun passed paid public surface
    URL-render proof, local support-page artifact proof, first-release feature
    gating, external-AI source-surface policy, and their focused Python unit
    tests. The remaining App Store closeout gate is account-side only.
  - Current-head connected-iPad NLE behavior proof, Medium, App Store
    account-side metadata/pricing/screenshots/privacy proof, touch retained-render
    physical XCUITest, future iPhone support, RNNoise acceptance, and build113
    connected-iPad behavior proof remain separate open gates documented in
    `ACTION_ITEMS.md`. The L-handle physical XCUITest gate is now accepted
    separately and must not be used as retained-render touch proof.
- latest post-push keyboard/source validation:
  - Commit `dfc006497` is pushed to `origin/main` after code review and source
    fixes for edit-mode keyboard focus reacquisition, global-canvas scrub seek
    throttling, and photo-library project runtime restore routing.
  - `git diff --check` passed before commit.
  - Focused Swift tests passed:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/importingAISSProjectRestoresPhotoRuntimeFromTimelineClipSource -only-testing:TaptionTests/ContentViewModelTests/importingMulticlipPhotoLibraryAISSProjectDefersDirectRuntimeRestoreToNLE -only-testing:TaptionTests/ContentViewModelTests/importingPhotoLibraryAISSProjectRestoresVideoRuntimeWithoutReplacingProjectState -only-testing:TaptionTests/ContentViewModelTests/photoLibraryProjectRuntimeReattachmentDoesNotAppendDuplicateClip -only-testing:TaptionTests/TimelineScrubSeekCoalescerTests -only-testing:TaptionTests/EditorCanvasPopupKeyboardCleanupSourceTests -only-testing:TaptionTests/KeyboardNavigationOverlayPolicyTests -only-testing:TaptionTests/EditorTextInputNavigationControllerTests -quiet`.
  - Generic iOS build passed:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
  - Connected iPad install/launch passed for
    `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` with
    `ios/Reports/Logs/device-build.log`,
    `ios/Reports/Logs/device-install.log`, and
    `ios/Reports/Logs/device-launch.log`.
  - This is source/test/build/install proof. The owner-reported
    stuck-keyboard workflow still requires current-session affected-path iPad
    log and runtime behavior proof before `ACTION_ITEMS.md` can be closed.
- latest connected-iPad touch manual gate readiness smoke:
  - `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E INSTALL_AND_LAUNCH_FIRST=1 PREPARE_TOUCH_FIXTURE_FIRST=1 FIXTURE_READY_TIMEOUT_SECONDS=30 MANUAL_PROOF_WAIT_SECONDS=0 POST_MANUAL_GESTURE_SETTLE_SECONDS=1 DEVICE_LABEL=ipad-physical-two-finger-slice-manual-build115-smoke ios/Scripts/run_physical_two_finger_slice_manual_gate.sh`
    installed/launched the app, staged the touch keyboard fixture, collected
    logs, and exited nonzero as expected because the physical two-finger slice
    was not captured.
  - Evidence lives under
    `ios/Reports/Automation/20260706-073711-ipad-physical-two-finger-slice-manual-build115-smoke-*`.
    It ran app `01.00.58 (115)` and reached current-session fixture readiness
    (`A1BF752A-35B4-4467-8804-C466B2D5E6CE`, `player_ready=true`,
    positive `total_frames`, and staged subtitles). The analyzer reported
    `touch_trackpad_surface_two_finger_slice_enabled_count=3` but
    `touch_trackpad_physical_slice_missing_hint=surface_enabled_no_uitouch`,
    `touch_trackpad_sample_count=0`,
    `input_touch_trackpad_drag_summary_record_count=0`, and all physical
    two-finger slice source/mode/visual/request/drag-summary/model-commit
    counts `0`.
  - This keeps `touch-latency-procreate-class-input-pipeline` open until a real
    same-direction two-finger trackpad drag reaches the app and produces current
    UITouch proof.
- latest trackpad/NLE coordinate-cache optimization proof:
  - `TimelineTrackpadView` now shares the `TimelineFrameXCoordinateCache`
    owner/policy used by `TimelineViewportCanvas` and passes the matching cache
    into `TimelineViewportLayout.make`, reducing repeated frame-X coordinate
    math during trackpad drag, double-tap, and pinch layout paths.
  - Focused layout/cache tests passed:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)' -only-testing:TaptionTests/TimelineViewportLayoutTests -quiet`.
  - Focused drag-mapping tests passed:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)' -only-testing:TaptionTests/NLEDragSkimmingPolicyTests -quiet`.
  - Generic iOS build passed:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
  - This is responsiveness optimization proof, not physical two-finger UITouch
    closure proof.
- latest connected-iPad touch manual gate harness hardening:
  - The physical two-finger manual gate now waits for strict
    `touch_keyboard_fixture` readiness before the manual proof window, records
    manual-window timing/collection reason, uses stable second-pass log copies
    before analysis, and rejects zero-offset physical visual resets as slice
    visual proof.
  - Focused script/analyzer/audit/runbook tests passed:
    `python3 -m unittest ios/Scripts/test_run_physical_two_finger_slice_manual_gate.py ios/Scripts/test_collect_device_automation_log.py ios/Scripts/test_write_live_action_item_runbook.py ios/Scripts/test_audit_live_action_item_gates.py`.
  - Focused analyzer physical/replay boundary tests passed:
    `python3 -m unittest ios.Scripts.test_analyze_device_timeline_log.AnalyzeDeviceTimelineLogTests.test_xcui_trackpad_two_finger_slice_proof_gate_passes ios.Scripts.test_analyze_device_timeline_log.AnalyzeDeviceTimelineLogTests.test_xcui_trackpad_two_finger_slice_proof_gate_rejects_zero_offset_visual_reset ios.Scripts.test_analyze_device_timeline_log.AnalyzeDeviceTimelineLogTests.test_xcui_trackpad_two_finger_slice_proof_gate_rejects_weak_evidence ios.Scripts.test_analyze_device_timeline_log.AnalyzeDeviceTimelineLogTests.test_xcui_trackpad_two_finger_slice_replay_proof_gate_passes ios.Scripts.test_analyze_device_timeline_log.AnalyzeDeviceTimelineLogTests.test_touch_trackpad_surface_state_reports_enabled_without_uitouch ios.Scripts.test_analyze_device_timeline_log.AnalyzeDeviceTimelineLogTests.test_touch_trackpad_surface_state_reports_disabled_missing_physical_slice`.
  - Focused comprehensive-report physical/replay boundary tests passed:
    `python3 -m unittest ios.Scripts.test_write_comprehensive_xcui_device_report.ComprehensiveXCUIDeviceReportTests.test_feature_matrix_keeps_physical_slice_manual_when_replay_passes ios.Scripts.test_write_comprehensive_xcui_device_report.ComprehensiveXCUIDeviceReportTests.test_feature_matrix_rejects_two_finger_slice_without_model_commit`.
  - `python3 ios/Scripts/audit_live_action_item_gates.py --repo-root . --require-accounted --output docs/validation_evidence/live_action_item_gates_20260706.json`
    and
    `python3 ios/Scripts/write_live_action_item_runbook.py --repo-root . --input docs/validation_evidence/live_action_item_gates_20260706.json --output docs/validation_evidence/live_action_item_runbook_20260706.md --require-accounted`
    passed; the live queue now accounts for `10` items.
  - Connected-iPad strict readiness smoke
    `ios/Reports/Automation/20260706-031946-ipad-physical-two-finger-readiness-strict-smoke-*`
    observed current session `AF7A22C7-E810-405E-AC70-33D1E8A3B6CD` fixture
    readiness with `player_ready=true`, `total_frames=5400`, and
    `subtitle_count=2`, selected stable second copies for both input/latest
    logs, then correctly failed the physical proof with
    `touch_trackpad_physical_slice_missing_hint=surface_enabled_no_uitouch`,
    `input_touch_trackpad_drag_summary_record_count=0`, and
    `xcui_trackpad_two_finger_slice_visual_count=0`.
- latest connected-iPad waveform loading optimization proof:
  - Owner-reported symptom: waveform did not appear to load in one pass.
  - iPad app-container logs, not simulator logs, identified the root cause:
    prepatch session `203F3CCA-99E2-4267-A039-A0CC5A5CC5AD` in
    `ios/Reports/Automation/20260706-025612-ipad-waveform-fresh-latest.jsonl`
    emitted `waveform_partial_loaded` `1787` times for `내 프로젝트 (9).mp4`
    and reached final `waveform_loaded` at `394507ms`.
  - `AudioWaveformExtractor` and `AudioWaveformSpeechExtractor` now share a
    bounded progress-publish policy, replacing the prior `0.12s` full
    waveform/cache snapshot publish loop.
  - Latest hardening tightens that policy to max `8` partial publishes, minimum
    `2.0s` interval, and minimum `12%` progress delta; final `waveform_loaded`
    still publishes the full waveform/cache.
  - Latest UI-cache hardening keeps partial waveform progress as progress-only
    evidence: `WaveformAsyncLoader` progress notifications no longer build or
    post low-resolution caches, and `ContentViewModel` logs at most `4`
    progress samples per request with `render_applied=false`. The visible
    `waveformPeaks` / `waveformCache` are replaced only by final
    `waveform_loaded`, so incomplete zero-filled partial buffers no longer draw
    as the full waveform.
  - Analyzer hardening now treats `render_applied=false` partial rows as
    progress-only evidence, not visible waveform proof. `waveform_first_visible`
    and media-open waveform gates require a rendered partial or final
    `waveform_loaded` record.
  - Fresh device-inside log collection:
    `ios/Reports/Automation/20260706-064655-waveform-current-device-log-latest.jsonl`
    confirmed the affected long-project sessions were build `113` with partial
    counts `159`, `207`, and worst-case `1787` before final load. Current build
    `114` logs in the same artifact only covered short/no-audio fixtures, so
    this proof is root-cause log evidence plus source/test/build proof, not a
    fresh long-project build `114` visual proof.
  - Focused tests passed:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/AudioWaveformExtractorTests -quiet`.
  - Focused loader/view-model tests passed:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/waveformProgressNotificationRecordsPartialWithoutReplacingVisibleCache -only-testing:TaptionTests/ContentViewModelTests/waveformProgressApplicationCapsNoisyPartialUpdates -only-testing:TaptionTests/AudioWaveformExtractorTests/testWaveformProgressPublishPolicyCapsDenseLongRunningSnapshots -only-testing:TaptionTests/AudioWaveformExtractorTests/testWaveformProgressPublishPolicyLeavesNearCompleteSnapshotForFinalLoadedResult -only-testing:TaptionTests/WaveformAsyncLoaderTests/testDetachedLoaderBuildsCacheWithInjectedExtractor -quiet`.
  - Current connected-iPad focused waveform runtime tests passed:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'id=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E' -parallel-testing-enabled NO -only-testing:TaptionTests/ContentViewModelTests/waveformProgressNotificationRecordsPartialWithoutReplacingVisibleCache -only-testing:TaptionTests/ContentViewModelTests/waveformProgressApplicationCapsNoisyPartialUpdates -only-testing:TaptionTests/ContentViewModelTests/waveformLoadingStateCommitsAsyncCacheWithoutBlockingEditor -only-testing:TaptionTests/AudioWaveformExtractorTests/testWaveformProgressPublishPolicyCapsDenseLongRunningSnapshots -only-testing:TaptionTests/AudioWaveformExtractorTests/testWaveformProgressPublishPolicyLeavesNearCompleteSnapshotForFinalLoadedResult -only-testing:TaptionTests/WaveformAsyncLoaderTests/testDetachedLoaderBuildsCacheWithInjectedExtractor -quiet`.
  - Earlier simulator attempts for
    `ContentViewModelTests/waveformLoadingStateCommitsAsyncCacheWithoutBlockingEditor`
    failed before test-body execution because the Simulator rejected app launch
    with `Busy ("Application failed preflight checks")`; the same lifecycle test
    is now covered by the connected-iPad focused test command above.
  - Source-level keyboard cleanup guard passed on a fresh simulator:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)' -parallel-testing-enabled NO -only-testing:TaptionTests/EditorCanvasPopupKeyboardCleanupSourceTests -quiet`.
    Earlier reruns on `iPad Air 11-inch (M4)` failed before test-body execution
    with `Busy ("Application failed preflight checks")`, so that simulator
    launch failure is not counted as product-code proof.
  - `git diff --check` passed.
  - Focused script/analyzer tests passed:
    `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py ios/Scripts/test_analyze_beta_device_test.py ios/Scripts/test_extract_keyboard_focus_incident.py`.
  - Shell syntax passed:
    `bash -n ios/Scripts/run_stt_prewarm_touch_overlap_xcui_device_test.sh`.
  - Generic iOS build passed:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
  - Connected iPad install/launch passed for
    `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` with
    `ios/Reports/Logs/device-build.log`,
    `ios/Reports/Logs/device-install.log`, and
    `ios/Reports/Logs/device-launch.log`.
  - Postpatch iPad fixture evidence:
    `ios/Reports/BetaDeviceTest/waveform-progress-postpatch-20260706T0304Z/`
    completed `basic_features` with `failures=[]`; raw app-container log
    `ios/Reports/Automation/20260706-030534-ipad-waveform-postpatch-alive-latest.jsonl`
    shows session `8C0D07CC-234C-4AD1-A4BA-764CBBD14E81` loaded
    `taption-heydealer-first180s.mp4` with `4` partial publishes and final
    `waveform_loaded` at `4223ms`. The immediate prior postpatch session
    `69D534FA-05C7-4B8B-979D-9CAF74D8B854` loaded the same fixture with `3`
    partial publishes and final `waveform_loaded` at `2485ms`.
  - Latest max-8 iPad app-container proof:
    `ios/Reports/BetaDeviceTest/waveform-progress-max8-20260705T201118Z/`
    completed `basic_features` with `failures=[]`; session
    `FE066B1A-E48A-4313-86B2-A44166BFC867` loaded the same 180s fixture with
    `2` partial publishes and final `waveform_loaded` at `2639ms`.
- latest touch/NLE response optimization proof:
  - Multi-source NLE player rebuild scheduling now skips redundant AV
    composition/player rebuilds when the current player/export runtime and
    waveform cache key already match the requested clip/FPS signature, while
    preserving the requested focus frame and logging
    `nle_multisource_composition_rebuild_skipped` with
    `status=current_signature_ready`.
  - Trackpad slice visual updates now skip duplicate no-op offset/active-state
    writes before editor trace logging or SwiftUI state mutation.
  - `git diff --check` passed.
  - Focused NLE tests passed:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'id=B400F9BC-C2E5-4F17-ABA7-3E104CB7D153' -only-testing:TaptionTests/ContentViewModelTests/nleMultisourceCompositionSkipsRebuildWhenCurrentSignatureIsReady -only-testing:TaptionTests/ContentViewModelTests/nleMultisourceCompositionRebuildsPlayerAfterSecondClipMetadata -only-testing:TaptionTests/ContentViewModelTests/nlePlaybackToggleRebuildsMissingMultisourcePlayerAndStartsPlayback -quiet`.
  - Focused trackpad/source tests passed after clearing a simulator Busy launch
    retry:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'id=B400F9BC-C2E5-4F17-ABA7-3E104CB7D153' -only-testing:TaptionTests/NLEClipStripTimelineLayoutTests/trackpadSliceVisualOffsetSkipsDuplicateNoopUpdatesBeforeLogging -only-testing:TaptionTests/NLEClipStripTimelineLayoutTests/twoFingerSliceKeepsSelectedNLEClipSplitBeforeSubtitleSplit -quiet`.
  - Generic iOS build passed:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
  - This is latency/CPU reduction proof only. The physical same-direction
    two-finger UITouch proof remains open in `ACTION_ITEMS.md`.
- latest standalone VAD progress/priority optimization proof:
  - `AudioSpeechRegionExtractor` now shares `WaveformProgressPublishPolicy` for
    standalone speech-region progress instead of publishing on every decoded
    sample buffer.
  - `WaveformSpeechRegionAsyncLoader` and the shared speech-region memoizer now
    declare `.utility` extraction priority for background VAD work.
  - `git diff --check` passed.
  - `cd ios && Scripts/validate_version.sh` passed with
    `Version OK: 01.00.56`.
  - Focused Core tests passed:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'id=B400F9BC-C2E5-4F17-ABA7-3E104CB7D153' -only-testing:TaptionTests/AudioSpeechRegionExtractorTests -only-testing:TaptionTests/WaveformSpeechRegionAsyncLoaderTests -only-testing:TaptionTests/AudioWaveformExtractorTests/testWaveformProgressPublishPolicyCapsDenseLongRunningSnapshots -only-testing:TaptionTests/AudioWaveformExtractorTests/testWaveformProgressPublishPolicyLeavesNearCompleteSnapshotForFinalLoadedResult -quiet`.
  - Focused VAD/ViewModel regression tests passed after clearing a simulator
    Busy launch retry:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'id=B400F9BC-C2E5-4F17-ABA7-3E104CB7D153' -only-testing:TaptionTests/ContentViewModelTests/waveformSpeechRegionLoadingStateCommitsAsyncResultWithoutBlockingEditor -only-testing:TaptionTests/ContentViewModelTests/manualVADStartsWaveformSpeechRegionsWithoutWaitingForWaveform -only-testing:TaptionTests/ContentViewModelTests/waveformSpeechRegionProgressNotificationUpdatesLoadState -only-testing:TaptionTests/ContentViewModelTests/nleMultisourceWaveformReloadSkipsAutomaticVAD -only-testing:TaptionTests/ContentViewModelTests/autoCaptionStartsWaveformVADPreflightWhenRangesAreMissing -only-testing:TaptionTests/ContentViewModelTests/whisperVADPlanPrefersLoadedWaveformRangesOverSharedAudioCache -quiet`.
  - Generic iOS build passed:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
  - This is source/test/build proof only; connected-iPad VAD popup visual proof,
    media-open no-auto-VAD visual proof, and multiclip overlay sync proof remain
    separate open gates.
- latest manual VAD cut-boundary foundation proof:
  - Explicit manual VAD now starts the existing provisional
    `VideoCutBoundaryBackgroundDetector` alongside waveform speech-region
    loading, cancels the older background candidate task for that request, and
    merges detected frames into `TimelineCutBoundaryCandidateStore` without
    replacing existing exact candidates.
  - The candidate-store merge accepts the current timeline frame count, so an
    empty store no longer clamps manual-VAD detected frames to frame `0`.
    Automation source labels use `manual_vad_provisional_detection` because this
    is not yet the precise desktop-style detector.
  - `git diff --check` passed.
  - Focused boundary/detector/ViewModel tests passed on connected iPad:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'id=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E' -parallel-testing-enabled NO -only-testing:TaptionTests/SubtitleBoundarySnappingTests -only-testing:TaptionTests/VideoCutBoundaryBackgroundDetectorTests -only-testing:TaptionTests/ContentViewModelTests/waveformSpeechRegionLoadingStateCommitsAsyncResultWithoutBlockingEditor -only-testing:TaptionTests/ContentViewModelTests/manualVADStartsWaveformSpeechRegionsWithoutWaitingForWaveform -quiet`.
    Log: `ios/Reports/Logs/manual-vad-cut-boundary-focused-tests.log`.
    Two preceding simulator reruns failed before test-body execution with
    `Busy ("Application failed preflight checks")`, so they are not counted as
    product-code failures.
  - Generic iOS build passed:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
    Log: `ios/Reports/Logs/manual-vad-cut-boundary-generic-ios-build.log`.
  - This is source/test/build proof only. Ruler-created/user-edited exact
    boundary persistence, ruler handles, magnetic snapping, precise visual cut
    refinement, Whisper edge alignment, and connected-iPad visual proof remain
    open in `ACTION_ITEMS.md`.
- latest cut-boundary persistence foundation proof:
  - Current runtime `TimelineCutBoundaryCandidateStore` candidates now persist
    into local `.aissproj` analysis payloads as confirmed
    `cut_boundaries` and provisional `cut_boundary_provisional_boundaries`.
    The same boundary rows are encoded in autosave env, restored from recent
    autosave, and boundary-only manual VAD changes now dirty autosave without
    requiring subtitle edits.
  - `git diff --check` passed.
  - Generic iOS build passed:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
    Log: `ios/Reports/Logs/cut-boundary-persistence-generic-ios-build.log`.
  - Focused persistence tests passed on simulator:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)' -parallel-testing-enabled NO -only-testing:TaptionTests/LocalAISSProjectStoreTests -only-testing:TaptionTests/SubtitleBoundarySnappingTests -only-testing:TaptionTests/ContentViewModelTests/cutBoundaryChangesWriteAutosaveEnvironmentWithoutSubtitleEdits -only-testing:TaptionTests/ContentViewModelTests/autosaveEnvironmentDecodesLegacyPayloadWithoutNLEFields -only-testing:TaptionTests/ContentViewModelTests/nleTimelineChangesWriteAutosaveEnvironmentWithoutSubtitleEdits -only-testing:TaptionTests/ContentViewModelTests/openingRecentProjectAppliesAutosavedNLETimelineOverSavedManifest -quiet`.
    Log: `ios/Reports/Logs/cut-boundary-persistence-focused-tests.log`.
  - Connected-iPad focused test execution was attempted but failed before
    test-body execution because installing the test runner hit
    `No space left on device` in install staging. This is device storage
    pressure, not a product-code assertion failure. Log:
    `ios/Reports/Logs/cut-boundary-persistence-focused-tests-ipad-storage-blocked.log`.
    Connected-iPad visual proof remains open.
  - Ruler-created/user-dragged exact boundary persistence, ruler UI, magnetic
    snapping, precise visual cut refinement, and Whisper edge alignment remain
    open in `ACTION_ITEMS.md`.
- latest C132 retained visible-window subtitle layout cache proof:
  - `SubtitleFrameTrackView` now reuses retained-window `visibleBlocks` and
    `VisibleBlockLayout` packets when the render window, pinned IDs, boundary
    handles, content geometry, and visible block signature stay stable.
  - Render packet diagnostics now expose
    `c132_retained_visible_window_layout_cache_*` lookup/hit/miss/block-count/
    frame-span fields.
  - `git diff --check` passed.
  - `cd ios && Scripts/validate_version.sh` passed with
    `Version OK: 01.00.56`.
  - Focused render-window/static-cache tests passed after clearing a simulator
    Busy launch retry:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'id=B400F9BC-C2E5-4F17-ABA7-3E104CB7D153' -parallel-testing-enabled NO -only-testing:TaptionTests/NLEClipStripTimelineLayoutTests/subtitleFrameTrackUsesC132VisibleLayoutCacheBeforeRenderBlocks -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests/renderPacketDiagnosticsExposeAnalyzerFields -only-testing:TaptionTests/SubtitleSegmentRenderWindowTests -only-testing:TaptionTests/SegmentTimelineChromeStyleResolverTests -quiet`.
  - Generic iOS build passed:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
  - C132 analyzer gate tests passed:
    `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_nle_text_visible_playback_probe.py ios/Scripts/test_run_nle_validation_matrix.py`
    (`162` tests).
  - Fresh connected-iPad C132 runtime-log proof was captured at
    `ios/Reports/BetaDeviceTest/c132-retained-visible-layout-cache-text-visible-20260705T191217Z/`.
    The full text-visible runner exited `5` due to separate strict gates
    (`cpu_p95=92.9 > 80`, C117 sent count `2 > 0`, and playhead widget source
    contract), but the focused C132 analyzer summary
    `c132-focused-summary.json` passed with `failures=[]`, session
    `C6DEC4B5-F3AA-4750-9755-82E7E6A9B96C`, render packet samples `17`, all
    seven C132 fields present in `17` records, active-record ratio `1.0`,
    playback hit records `13`, playback lookup/hit/miss max `459/385/74`,
    block max `66`, frame-span max `431`, and frame drops `0`.
  - This proves C132 source/test/build wiring and focused connected-iPad
    runtime-log evidence. Physical same-direction UITouch proof, the full
    text-visible strict performance gate, and App Store/TestFlight release proof
    remain separate open gates.
- latest C117/playhead source and diagnostic-fanout cleanup proof:
  - `ContentViewModel` now suppresses playback boundary-position publishes during
    active playback boundary transactions while still publishing live playback
    frame state. Timeline playhead placement diagnostics now emit
    `base_visible_playhead`, static fill surface resolution reuses identical
    input surfaces, inactive boundary-handle reset diagnostics are skipped during
    playback, and clean playback playhead-widget reappears are sampled instead
    of logging every subtitle boundary.
  - Focused Swift tests passed:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'id=B400F9BC-C2E5-4F17-ABA7-3E104CB7D153' -parallel-testing-enabled NO -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests -only-testing:TaptionTests/SubtitleSegmentEditingPresentationPolicyTests -only-testing:TaptionTests/PlayheadVisualStateTests -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests/staticFillSurfaceCacheReusesSameInputResolutionFastPath -only-testing:TaptionTests/ContentViewModelTests/playbackBoundaryTransactionLocalizesVisualActiveSubtitleWithoutVideoStatePublish -only-testing:TaptionTests/ContentViewModelTests/playbackBoundaryReducerBypassesDuringTimelineDragSession -quiet`.
  - Focused policy regression tests passed:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'id=B400F9BC-C2E5-4F17-ABA7-3E104CB7D153' -parallel-testing-enabled NO -only-testing:TaptionTests/PlayheadVisualStateTests/playheadWidgetPlacementDiagnosticsCoalesceOnlyCleanPlaybackMovement -only-testing:TaptionTests/SubtitleSegmentEditingPresentationPolicyTests/boundaryHandleLifecycleResetDiagnosticsSkipInactivePlaybackResets -quiet`.
  - Closeout validation passed:
    `git diff --check`.
  - `cd ios && Scripts/validate_version.sh` passed with
    `Version OK: 01.00.56`.
  - Focused analyzer/runner tests passed:
    `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_nle_text_visible_playback_probe.py`
    (`159` tests).
  - Generic iOS build passed:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
  - Fresh connected-iPad proof
    `ios/Reports/BetaDeviceTest/c133-static-fill-fastpath-text-visible-20260705T192617Z/`
    fixed the C117/source strict gates with C117 sent max `0`, playhead source
    `base_visible_playhead:73`, waveform counts `1/1/1`, frame drops `0`, and
    only `cpu_p95=88.0 > 80` left.
  - Latest connected-iPad proof
    `ios/Reports/BetaDeviceTest/c136-playhead-clean-reappear-throttle-text-visible-20260705T194034Z/`
    reduced `playhead_time_widget_placement_sample_count` from `73` to `10`,
    reduced `c107_session_record_count` from `253` to `190`, kept waveform
    current-session counts `waveform_load_started/partial/loaded` at `1/1/1`,
    kept C117 sent max `0`, kept playhead source counts
    `base_visible_playhead:10`, had frame drops `0`, and now fails only the full
    strict CPU gate with `cpu_p95=86.5 > 80`.
  - This proves the C117/playhead source/diagnostic-fanout cleanup on source,
    focused tests, and connected-iPad runtime logs. Full NLE performance proof
    remains open because CPU p95 is still above budget; the latest owner signal
    is dense SwiftUI primitive/hit-test pressure rather than C117/source fanout.
- latest C137 dense subtitle hit-test overlay proof:
  - `SubtitleFrameTrackView` now collapses skipped hit-test-only segment
    overlays into one track-level filtered overlay while preserving active,
    editing, and boundary-critical segment hit targets.
  - `VideoTimelinePanels` exposes a hit-filtered tap recognizer overlay so the
    full-track overlay does not steal touches outside allowed target windows.
  - Analyzer fields now separate actual hit-test primitive count from preserved
    input coverage through `c114_input_hit_test_coverage_count` and C137 overlay
    diagnostics.
  - Focused Swift tests passed:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'id=B400F9BC-C2E5-4F17-ABA7-3E104CB7D153' -parallel-testing-enabled NO -only-testing:TaptionTests/AudioWaveformExtractorTests/testWaveformProgressPublishPolicyCapsDenseLongRunningSnapshots -only-testing:TaptionTests/AudioWaveformExtractorTests/testWaveformProgressPublishPolicyLeavesNearCompleteSnapshotForFinalLoadedResult -only-testing:TaptionTests/AudioSpeechRegionExtractorTests/testSpeechProgressPublishPolicyCapsDenseStandaloneVADUpdates -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests/c114DensePrimitiveReducerKeepsOnlyInteractionCriticalPlaybackBlocks -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests/c137DenseHitTestOverlayMapsContentLocationToTargetAndTapFrame -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests/c114RenderPacketDiagnosticsExposeReducedPrimitiveCounts -quiet`.
  - Focused analyzer/runner tests passed:
    `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_nle_text_visible_playback_probe.py`
    (`159` tests).
  - Fresh connected-iPad app-container proof lives at
    `ios/Reports/BetaDeviceTest/c137-track-hit-test-overlay-text-visible-20260705T195952Z/`.
    It recorded `c114_hit_test_only_primitive_count_max=1`,
    `c114_input_hit_test_primitive_count_max=32`,
    `c114_input_hit_test_coverage_count_max=66`,
    `c114_input_hit_test_preservation_violation_count_sum=0`,
    `c137_track_hit_test_overlay_target_count_max=64`,
    `c137_input_hit_test_primitive_reduction_count_max=63`, and frame drops `0`.
  - The full strict gate remains open only on CPU:
    `cpu_p95=81.4 > 80`.
- latest NLE project graph model proof:
  - `NLEProjectGraphSnapshot` now builds deterministic project/media/clip/caption
    track/caption segment/cut nodes plus graph edges from AISS mapped fields or
    editable-track load results without UI wiring.
  - Current graph-build performance slice emits caption/speech clip overlap
    edges from materialized clip-span nodes instead of rescanning clips, and
    uses sorted early-exit range scans for remaining cut/speech/span joins.
    Graph-build performance also caches clip ordering/grouping once and reuses
    it for seam/gap/span/overlap joins. Edge emission reserves expected capacity
    and appends model-only edge batches directly to reduce Array reallocation
    and temporary-array churn. The focused test asserts overlap edge pairs match
    the span pairs that own them.
  - Current clip-editing structure slice materializes deterministic
    `ClipTrimHandleNode` leading/trailing handles for each clip, with project,
    timeline-track, clip ownership, and cut/seam/gap anchor edges. This is a
    model-only step toward clip cut, join, and duration-adjustment operations;
    it does not claim UI/import/persistence/export/Recognition behavior proof.
  - Current operation-surface slice materializes deterministic
    `ClipOperationCandidateNode` rows for trim-leading, trim-trailing,
    join-adjacent-clips, and close-timeline-gap candidates, with graph edges
    back to clip, trim-handle, seam, gap, and cut-boundary inputs. This is still
    model-only; the Album/Files append flow, clip selection/focus movement, and
    runtime multiclip UI proof remain open in `ACTION_ITEMS.md`.
  - Current multiclip append/focus planner slice adds
    `NLEMulticlipTimelinePlanner`, which appends selected media drafts to the
    timeline end in selection order and resolves clip tap / previous / next
    movement targets within the same timeline track.
  - Current ContentViewModel wiring slice records pending media-open requests,
    appends metadata-confirmed media to `nleTimelineClips`, selects/focuses the
    appended clip, preserves a stable primary timeline FPS across mixed-FPS
    appends, and exposes focus/previous/next clip movement APIs. Visible clip
    strip UI and full multi-asset AVPlayer composition remain open in
    `ACTION_ITEMS.md`.
  - Current simulator export preflight slice builds a two-segment sequential
    NLE `AVMutableComposition`, verifies the burned-subtitle overlay
    `AVMutableVideoComposition` can be assembled for that composition, verifies
    cue timing across both clips, and exports the same NLE composition through
    the AVAssetExportSession compatibility path. This is local/simulator export
    preflight only; actual `BurnedSubtitleVideoExportRenderer.prepareAndRender`
    CoreAnimation burn-in export is still a separate renderer/device gate after
    a direct simulator attempt restarted the test host with VideoToolbox
    `VT-CS err=-12900`.
  - Focused proof passed:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption
    -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5),OS=26.5'
    -derivedDataPath build/FocusedTestDerivedData-nle-burned-export
    -parallel-testing-enabled NO
    -only-testing:TaptionTests/AVAssetExportSessionFeasibilityTests/testExportCompatibilityProofHandlesSequentialNLECompositionWithBurnedOverlayPreflight
    -quiet`.
  - Focused proof passed:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption
    -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
    -only-testing:TaptionTests/ContentViewModelTests/mediaMetadataOpenAppendsNLETimelineManifestAndFocusesNewClip
    -only-testing:TaptionTests/NLEProjectGraphSnapshotTests
    -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests -quiet`.
- latest connected-iPad Large Recognition/NLE overlap proof:
  - `ios/Reports/WhisperProgressiveProof/recognition-nle-overlap-throttle-batch-large-300s-20260704T030205Z/`
    passed the current runtime batch-window behavior gate on the connected iPad.
    The strict run itself completed; the accepted reanalysis is
    `whisper-progressive-proof-analysis-throttle-batch-gate.json`.
  - Analyzer reports `failures=[]`, `runtime_batch_window_count=1`,
    `resource_governor_throttle_policy_during_recognition=memory_pressure_throttle`,
    `resource_governor_worker_count_during_recognition=1`,
    `model_install_checksum_source=cached_install_info`,
    `vad_runtime_status=complete`, `edit_responsiveness_p95_ms=0.8438749937340617`,
    `seek_responsiveness_p95_ms=1.10166659578681`,
    `playback_toggle_responsiveness_p95_ms=517.6219582790509`,
    `playback_toggle_start_command_p95_ms=4.158749943599105`,
    `playback_frame_progress_wait_p95_ms=511.7282500723377`,
    `memory_pressure_stage_start/end=warning/warning`,
    `whisperkit_runtime_cache_release_status=released`,
    `whisperkit_runtime_cache_release_deleted_model_files=false`,
    `thermal_state_max=nominal`, `snapshot_count=13`,
    `progressive_update_count=12`, and `hypothesis_transcript_row_count=65`.
  - This is the current proof that the Recognition resource governor is applied
    before draft batch sizing. Older command-split and memory/cache runs remain
    narrower proof surfaces, not replacements for this rerun.
  - `2026-07-04 KST` local instrumentation follow-up: the
    Whisper ProgressiveProof overlap sample now emits `main_actor_heartbeat_*`
    fields and the analyzer exposes fail-closed budgets for snapshot main-actor
    publish time plus heartbeat p95/max. Validation passed
    `python3 -m unittest ios/Scripts/test_analyze_whisper_progressive_proof.py`,
    `git diff --check`, and generic iOS build. This does not replace a fresh
    connected-iPad Large Recognition/NLE overlap rerun; it makes that rerun able
    to fail directly on missing or over-budget UI responsiveness fields.
  - `2026-07-04 KST` simulator/local-only scope update: snapshot review events
    now emit `snapshot_main_actor_publish_elapsed_ms`, closing the local schema
    gap that would otherwise make `--max-snapshot-main-actor-publish-ms` fail as
    a missing field. The physical rerun required to prove the full iPad Large
    Recognition/NLE overlap heartbeat budget remains queued in
    `ACTION_ITEMS.md` and is not counted as completed here. Local/simulator
    validation passed analyzer unit tests, runner shell syntax, `git diff
    --check`, and generic iOS Simulator build; the simulator link emitted known
    `libvlc.a` platform-load-command warnings but completed successfully.
  - `2026-07-04 KST` local analyzer follow-up: the NLE perceived-delay analyzer
    now has Recognition-specific required-event aliases for NLE source routing,
    placeholder latency, snapshot main-actor publish time, and first-visible
    draft/runtime timing. Validation passed `python3 -m unittest
    ios/Scripts/test_analyze_nle_perceived_delay.py` with 21 tests. This is a
    local analyzer/schema proof only; it does not replace the connected-iPad
    Large Recognition/NLE overlap proof above.
- latest post-release touch/L-handle physical XCUITest proof:
  - `ios/Reports/BetaDeviceTest/touch-lhandle-after-passcode-off-20260703T150837Z/`
    ran on the connected iPad after passcode-off/Developer Tools recheck and
    completed the XCUITest body with `xcui_status=0`,
    `beta_analysis_status=0`, and `stt_touch_analysis_status=0`.
  - Host `automationmodetool status` still reports disabled, but the same log
    shows authentication bypass enabled; `device-lock-state.log` reports
    `passcodeRequired=false` and `unlockedSinceBoot=true`, and xcodebuild
    entered the physical-device test body instead of timing out preflight.
  - `touch-keyboard-xcui-analysis.json` has `failures=[]`,
    touch latency p95 `2.970958244986832ms`, touch move-to-visual p95
    `9.145541698671877ms`, `xcui_edit_l_handle_drag_count=6`,
    `xcui_edit_l_handle_drag_frontmost_count=6`,
    `xcui_edit_l_handle_drag_topmost_ok_count=6`,
    `xcui_edit_l_handle_drag_touch_target_size_ok_count=6`, and
    `xcui_edit_l_handle_ready_size_ok_count=1`.
  - Earlier rerun
    `ios/Reports/BetaDeviceTest/20260704T-faceid-off-touch-keyboard-lhandle-rerun/`
    confirms the connected iPad is not passcode-blocked
    (`passcodeRequired=false`, `unlockedSinceBoot=true`) and build-for-testing
    succeeds, but the UI test runner fails before body entry with
    `Timed out while enabling automation mode`. This is stale host Automation
    Mode on-demand blocker evidence only and does not invalidate the earlier
    or later body-entered physical L-handle proof.
  - Fresh follow-up
    `ios/Reports/BetaDeviceTest/faceid-off-touch-keyboard-lhandle-live-20260704T025209Z/`
    proves the current Face ID/passcode recheck path: `device-lock-state.log`
    reports `passcodeRequired=false` and `unlockedSinceBoot=true`, xcodebuild
    entered the physical-device XCUITest body on demand, and the runner passed
    with `xcui_status=0`, `beta_analysis_status=0`, and
    `stt_touch_analysis_status=0`.
  - The latest `touch-keyboard-xcui-analysis.json` has `failures=[]`,
    touch latency p95 `22.42162497714162ms`, touch move-to-visual p95
    `6.671875016763806ms`, timeline visible-follow dispatch p95
    `1.5794583596289158ms`, `xcui_edit_l_handle_drag_count=6`,
    `xcui_edit_l_handle_drag_frontmost_count=6`,
    `xcui_edit_l_handle_drag_topmost_ok_count=6`,
    `xcui_edit_l_handle_drag_touch_target_size_ok_count=6`,
    `xcui_subtitle_boundary_handle_drag_count=5`,
    `xcui_touch_keyboard_text_changed_count=11`, and retained-render cache
    hit/miss `34/0`.
  - The previous
    `ios/Reports/BetaDeviceTest/touch-latency-preflight-recheck-20260703T0250Z-build113/`
    preflight blocker remains useful historical evidence only. The open touch
    work is now the broader retained-render/multitouch/playback-overlap proof,
    not the edit-mode L-handle literal-coordinate proof.
- latest post-release future-device release-scope proof:
  - `python3 ios/Scripts/audit_device_surface_release_scope.py --repo-root . --require-pass`
    passed; Release remains iPad-only (`UIDeviceFamily=2`) with iPad landscape
    plus portrait integrated orientation and App Store copy that does not market
    iPhone support.
  - `python3 ios/Scripts/audit_future_device_readiness.py --repo-root . --require-blocked`
    passed with `status=blocked`, `safely_blocked=true`; the only missing
    accepted-state gate is still
    `low_end_phone_connected_device_performance_proof_present=false`.
  - `python3 -m unittest ios/Scripts/test_audit_future_device_readiness.py`
    now also proves an otherwise accepted future-device fixture fails if
    low-end phone connected-device performance proof is missing.
  - Build113 rerun passed
    `python3 -m unittest ios/Scripts/test_audit_future_device_readiness.py ios/Scripts/test_audit_device_surface_release_scope.py`,
    `python3 ios/Scripts/audit_future_device_readiness.py --repo-root . --require-blocked`,
    and `python3 ios/Scripts/audit_device_surface_release_scope.py --repo-root . --require-pass`;
    `low_end_phone_connected_device_performance_proof_present=false` remains the
    only missing accepted-state gate.
- latest post-release high-tier STT2 source mitigation proof:
  - Internal STT2 queued UI now has a dedicated candidate prewarm lane with its
    own WhisperKit runtime so STT1 recognition prepare does not share the queued
    STT2 Large cache/actor.
  - Validation passed focused
    `ContentViewModelTests/whisperMenuTogglesFixedSTT2CandidateWithoutStartingRuntime`,
    `python3 -m unittest ios/Scripts/test_audit_high_tier_ensemble_exposure_gate.py`,
    `python3 ios/Scripts/audit_high_tier_ensemble_exposure_gate.py --repo-root . --require-blocked`,
    `git diff --check`, and generic iOS build.
  - Public/default high-tier exposure remains blocked until owner enablement and
    an explicit accepted-state rerun exists.
  - Build113 rerun passed
    `python3 -m unittest ios/Scripts/test_audit_high_tier_ensemble_exposure_gate.py`
    and
    `python3 ios/Scripts/audit_high_tier_ensemble_exposure_gate.py --repo-root . --require-blocked`;
    audit status remains `blocked`, `safely_blocked=true`, findings `[]`, and
    blocked reason only `owner enablement decision is not present`.
  - `WhisperRecognitionSkeletonTests` now pass again for the ensemble planner
    and final assembly policy. The final assembly VAD alignment guard measures
    boundary overhang instead of accepting any VAD overlap, so misaligned STT2
    rows are rejected while aligned STT2 rows inside VAD still win.
  - Final assembly selection now avoids building an intermediate STT2 candidate
    array by scanning sorted STT2 rows once per STT1 row, skipping rows before
    the STT1 range and breaking after future rows. It also sorts/filters VAD
    ranges once and early-exits VAD overlap/alignment checks. Focused proof
    confirms unsorted/invalid VAD ranges and time-disjoint STT2 rows do not
    affect selection.
- latest post-release STT model storage surface proof:
  - `python3 ios/Scripts/audit_whisper_model_storage_surface.py --repo-root . --require-pass`
    passed and wrote
    `docs/validation_evidence/whisper_model_storage_surface_20260703.json`.
    It verifies model storage remains `Documents/WhisperModels/Menu`,
    `UIFileSharingEnabled=true`, `LSSupportsOpeningDocumentsInPlace=true`,
    install metadata/hydrate support remains present, Application Support is
    legacy migration only, and HuggingFace download-cache migration remains
    present.
  - `python3 ios/Scripts/analyze_stt_release_quality_matrix.py --matrix docs/speech_stt/STT_RELEASE_QUALITY_MATRIX.json --repo-root .`
    intentionally exited `5` with cases `7/7` and evidence gates `6/7`; the new
    `model_storage_user_visible_documents_surface` gate passed, while the only
    remaining red gate is still Medium connected manifest download proof plus
    post-relaunch Small/Medium/Large proof.
  - Build113 lifecycle refresh passed
    `python3 -m unittest ios/Scripts/test_audit_medium_model_enablement_gate.py ios/Scripts/test_analyze_stt_release_quality_matrix.py ios/Scripts/test_audit_whisper_model_storage_surface.py`,
    `python3 ios/Scripts/audit_medium_model_enablement_gate.py --repo-root . --require-blocked`,
    and `python3 ios/Scripts/audit_whisper_model_storage_surface.py --repo-root . --require-pass`.
    Medium remains correctly blocked with
    `connected_ipad_manifest_accepted_download_proof_present=false` and
    `post_relaunch_small_medium_large_connected_ipad_proof_present=false`.
- latest post-release Whisper accuracy-first live publish proof gate:
  - `whisper_progressive_review_snapshot` and proof completion logs now include
    `live_accuracy_policy=stable_rows_only`,
    `recognizing_rows_hidden_for_accuracy`,
    `published_recognizing_row_count=0`, `stable_row_count`, and
    `recognizing_row_count`.
  - `python3 -m unittest ios/Scripts/test_analyze_whisper_progressive_proof.py`
    passes with the new `--require-accuracy-first-live-publish` accept/reject
    coverage, and the generic iOS build passed. This is analyzer and
    proof-surface readiness only; existing device proof logs are stale for
    these new fields, so connected-iPad acceptance still needs a fresh proof run
    carrying them.
- latest post-release Whisper VAD raw stall diagnostic audit:
  - `audit_whisper_vad_benchmark.py` now surfaces
    `raw_stall_diagnostic_proof_log` under `vad_raw_windows` as diagnostic-only
    evidence. The current repo manifest audit remains `status=blocked`,
    `accepted=false`, `safely_blocked=true`, and still includes
    `vad_raw_windows:proof_log_missing`; the diagnostic summary shows the raw
    run planned `134` windows for `300s` (`26.8 windows/minute`), reached only
    window `25` with `109` remaining, generated-through `67.9725s`, progress
    `0.226575`, `fragmentation_status=pathological_window_count`, `25` review
    snapshots, and no completed proof event.
  - `WhisperRecognitionProgressivePlanner` now has a raw-only pathological
    fragmentation guard. Focused Swift proof covers 60 one-second raw fragments
    across `300s` being pre-counted and packed into 10 bounded `.raw` windows
    while `.overlapMerge` remains the production default; fresh connected-device
    VAD benchmark acceptance is still pending.
  - `python3 -m unittest ios/Scripts/test_audit_whisper_vad_benchmark.py`
    passes with coverage proving the diagnostic log does not satisfy completed
    proof or acceptance gates.
- latest post-release RNNoise source/model acceptance proof:
  - `python3 -m unittest ios/Scripts/test_audit_rnnoise_source_model_acceptance.py`
    passed with 9 tests.
  - `python3 ios/Scripts/audit_rnnoise_release_surface.py --repo-root . --require-pass`
    passed, confirming RNNoise has no app-target runtime/package/public-copy
    release surface.
  - `python3 ios/Scripts/audit_rnnoise_source_model_acceptance.py --repo-root . --require-blocked`
    passed with `status=blocked`, `safely_blocked=true`, and
    `model_license_missing_reviewed_when_blocked=true`. The reviewed model
    tarball has no separate model license file, so model license acceptance,
    App Review/privacy approval, connected/low-end device proof, and
    playback/edit responsiveness proof remain open before any app-target
    integration.
  - Build113 rerun passed
    `python3 -m unittest ios/Scripts/test_audit_rnnoise_source_model_acceptance.py ios/Scripts/test_audit_rnnoise_release_surface.py`,
    `python3 ios/Scripts/audit_rnnoise_release_surface.py --repo-root . --require-pass`,
    and
    `python3 ios/Scripts/audit_rnnoise_source_model_acceptance.py --repo-root . --require-blocked`;
    RNNoise remains safely blocked for the same model license/App Review/privacy
    approval and connected/low-end playback/edit proof gates.
- latest post-release high-tier STT exposure proof:
  - `python3 -m unittest ios/Scripts/test_audit_high_tier_ensemble_exposure_gate.py`
    passed with 3 tests.
  - `python3 ios/Scripts/audit_high_tier_ensemble_exposure_gate.py --repo-root . --require-blocked`
    passed with `status=blocked`, `safely_blocked=true`, no findings, and
    `stt2_prepare_elapsed_sec=68.3724947500159`.
  - The audit now requires the source-level queued UI plus dedicated STT2
    prewarm lane to declare `public_default_exposure=false` and
    `connected_device_mitigation_proof_present=false`, so public/default
    exposure remains blocked until owner enablement and fresh connected-device
    Large prepare mitigation proof exist.
- latest C130 changed-feature dense snap-on fields: failures `[]`, app
  version/build `01.00.46/102`,
  display/source/observer `120/30/30`, frame drops `0`, playback cache rebuilds
  `0`, render packet samples `17`, boundary crossings `70`, dense active-syncs
  per boundary `1.0`, projection reuse `302`, C127 total/full/compact payloads
  `71/25/46`, C128 hit/miss/hit-ratio `24/0/1.0`, C128 steady reuse `266`,
  C128 fast-path ratio `0.917`, C128 boundary count `95`, C128 lookup max about
  `0.0108ms`, C129 active records `10/10`, C129 deferred snap/cache/boundary
  counts `0/0/0`, boundary-stress tick/publish/CPU `60/18/55.7`, SwiftUI publish
  events `0`, playhead handle/grip desync `0.0/0.0`, time widget
  applied/measured `108.0/100.5`, preview widget applied/measured
  `240.0/227.5`, and widget width violations `0/0`.
- latest NLE matrix snap-on/off fields: failures `[]` / `[]`,
  display/source/observer `120/30/30` / `120/30/30`, frame drops `0/0`,
  playback cache rebuilds `0/0`, render packet samples `16/17`, boundary
  crossings `70/70`, dense active-syncs per boundary `1.0/1.0`, projection reuse
  `302/300`, C127 total/full/compact payloads `71/25/46` / `71/25/46`, C128
  hit/miss/hit-ratio `24/0/1.0` / `25/0/1.0`, C128 steady reuse `266/264`,
  C128 fast-path ratio `0.917/0.913`, C128 boundary count `95/95`, C128 lookup
  max about `0.0124ms/0.0113ms`, C129 active records `10/10` / `10/10`, C129
  deferred snap/cache/boundary counts `0/0/0` / `0/0/0`, boundary-stress tick max
  `60/60`, publish max `18/18`, CPU p95 `56.0/56.2`, SwiftUI publish events `0/0`,
  playhead handle/grip desync `0.0/0.0`, and widget width violations `0/0`.
- current NLE conclusion:
  - C101 AV-only proof passed with CPU p95 `5.3` / `5.9`, display `120.0`,
    observer/source `30.0`, frame drops `0`, failures `[]`.
  - C102 coalescing proof partially improved snap-off CPU p95 to `94.0`, but
    snap-on remained high at `96.6`.
  - C103 connected-iPad changed-feature proof passed `basic_features` and
    `nle_playback`:
    `ios/Reports/BetaDeviceTest/c103-changed-feature-20260628T2234Z/`.
  - C103 dense snap-on/off proof passed with display `120.0`, source/observer
    `30.0`, frame drops `0`, playback cache rebuilds `0`, render packet samples
    `17`, SwiftUI publish events `0`, C103 fields present, and visual snapshots
    captured.
  - C103 did not reduce the current dense CPU owner enough: CPU p95 stayed near
    `97.0`, and `subtitle_render_node_skipped_count=0`. Next NLE owner is
    retained render packets, off-main text measurement, overlay layer ownership,
    or diagnostics I/O, not AV playback.
  - C104 connected-iPad changed-feature proof passed `basic_features` and
    `nle_playback`:
    `ios/Reports/BetaDeviceTest/c104-changed-feature-20260628T2303Z/`.
  - C104 device analyzer recorded C104 fields in all `16` render packet samples,
    retained-window cache hits `15`, retained-window misses `0`,
    playback stability key changes `0`, playback cache rebuilds `0`, frame drops
    `0`, and CPU p95 `95.6`. The next NLE owner is off-main text measurement,
    overlay layer invalidation, or diagnostics I/O rather than retained
    render-window churn.
  - C105 connected-iPad changed-feature proof passed `basic_features` and
    `nle_playback`:
    `ios/Reports/BetaDeviceTest/c105-changed-feature-20260628T2326Z/`.
  - C105 dense snap-on/off proof passed:
    `ios/Reports/BetaDeviceTest/c105-dense-snap-on-20260628T2328Z/` and
    `ios/Reports/BetaDeviceTest/c105-dense-snap-off-20260628T2330Z/`.
    Both runs recorded display `120.0`, source/observer `30.0`, frame drops `0`,
    playback cache rebuilds `0`, render packet samples `17`, C103/C104/C105
    fields present, and visual snapshots captured. CPU p95 remained high
    (`96.3` snap-on, `94.9` snap-off), while C105 text measurement counts were
    `0` in the dense viewport, so the next NLE owner is overlay layer
    invalidation or diagnostics I/O unless a wider text-visible fixture proves a
    text-measurement cost.
  - C106 connected-iPad changed-feature proof passed `basic_features` and
    dense snap-on `nle_playback`:
    `ios/Reports/BetaDeviceTest/c106-changed-feature-fix-20260628T1449Z/`.
  - C106 strict snap-on reanalysis and dense snap-off proof passed:
    `ios/Reports/BetaDeviceTest/c106-changed-feature-fix-20260628T1449Z-nle_playback/nle-device-timeline-analysis-strict.txt`
    and `ios/Reports/BetaDeviceTest/c106-dense-snap-off-20260628T1450Z/`.
    Both runs recorded display `120.0`, source/observer `30.0`, frame drops `0`,
    playback cache rebuilds `0`, render packet samples `17`, C103/C104/C105/C106
    fields present, `c106_playback_overlay_packet_stability_key_change_count=0`,
    and visual snapshots captured. CPU p95 remained high (`97.2` snap-on,
    `100.1` snap-off), so the next NLE owner is diagnostics I/O rate measurement
    before any throttle/batching experiment.
  - C107 analyzer-only reanalysis passed over the same C106 snap-on/snap-off
    logs:
    `ios/Reports/BetaDeviceTest/c106-changed-feature-fix-20260628T1449Z-nle_playback/nle-device-timeline-analysis-c107.txt`
    and
    `ios/Reports/BetaDeviceTest/c106-dense-snap-off-20260628T1450Z/nle-device-timeline-analysis-c107.txt`.
    Both had failures `[]`, display `120.0`, observer/source `30.0`, frame drops
    `0`, playback cache rebuilds `0`, render packet samples `17`, and C107
    summary fields present. Strict C107 session scoping found
    `c107_unscoped_record_count=0` and
    `c107_session_mismatch_record_count=0`. Measured records/sec were `13.810`
    snap-on and
    `13.508` snap-off. Render packet samples were low-rate at about `0.75/sec`;
    the hotter streams were playhead time-widget placement at about `6.2-6.4/sec`
    and active subtitle sync at about `3.1/sec`. The next CPU reducer should
    target those high-frequency publish streams, not remove render packet proof.
  - C107b connected-iPad changed-feature proof passed `basic_features` and dense
    snap-on `nle_playback`:
    `ios/Reports/BetaDeviceTest/c107b-changed-feature-final-20260628T155647Z/`.
  - C107b dense snap-off proof passed:
    `ios/Reports/BetaDeviceTest/c107b-dense-snap-off-final-20260628T160034Z/`.
    Both current-code NLE runs recorded `app_version=01.00.20`, `app_build=76`,
    failures `[]`, display `120.0`, source/observer `30.0`, frame drops `0`,
    playback cache rebuilds `0`, render packet samples `17`, SwiftUI publish
    events `0`, C103/C104/C105/C106/C107/C107b fields present, and visual
    snapshots captured. C107b reduced playhead widget placement diagnostics to
    `0.487/sec` snap-on and `0.442/sec` snap-off; selected-subtitle publishes
    during playback were reduced to `1` per run. CPU p95 improved to `91.3`
    snap-on and `90.3` snap-off, but the NLE CPU owner is not fully closed.
  - C108 boundary transaction proof landed in `01.00.21 (77)`. Connected-iPad
    changed-feature proof passed `basic_features` and dense snap-on
    `nle_playback`:
    `ios/Reports/BetaDeviceTest/c108-boundary-transaction-pass-20260629T0136Z/`.
  - C108 dense snap-off proof passed:
    `ios/Reports/BetaDeviceTest/c108-boundary-transaction-snap-off-20260629T0139Z/`.
    Both current-code NLE runs recorded failures `[]`, display `120.0`,
    source/observer `30.0`, frame drops `0`, playback cache rebuilds `0`,
    render packet samples `17`, SwiftUI publish events `0`, C108 boundary
    transaction identities `70/70`, and visual snapshots captured. Boundary
    evidence showed active sync, render packet, tick budget, publish budget, and
    frame-drop counter coverage at `1.0`; playhead widget coverage was about
    `0.63` because C107b keeps that stream intentionally low-rate. CPU p95
    remained high (`94.7` snap-on, `94.5` snap-off), so the next reducer should
    target boundary-near playback position publishes and tick-skip bursts rather
    than AV frame drops or magnetic snap alone.
  - C109 boundary reducer landed in `01.00.22 (78)`. Connected-iPad
    changed-feature proof passed `basic_features` and dense snap-on
    `nle_playback`:
    `ios/Reports/BetaDeviceTest/c109-boundary-reducer-final-20260629T0210Z/`.
  - C109 dense snap-off proof passed:
    `ios/Reports/BetaDeviceTest/c109-boundary-reducer-final-snap-off-20260629T0212Z/`.
    Both current-code NLE runs recorded failures `[]`, display `120.0`,
    source/observer `30.0`, frame drops `0`, playback cache rebuilds `0`,
    render packet samples `16`, SwiftUI publish events `0`, C108 boundary
    transaction identities `70/70`, and C109 boundary position coalescing
    `70/70`. Boundary-near playback position publish max dropped from C108 `49`
    to `20` on both snap modes; boundary-near tick-skip max dropped from
    `38/41` to `33/32`. CPU p95 improved to `89.0` snap-on and `92.3`
    snap-off, but the NLE CPU owner is still open.
  - C110 localized boundary visual transaction landed in `01.00.23 (79)`.
    Connected-iPad changed-feature proof passed `basic_features`,
    `editor_workflow`, and dense snap-on `nle_playback`:
    `ios/Reports/BetaDeviceTest/c110-localized-visual-transaction-20260628T173734Z/`.
  - C110 dense snap-off proof passed:
    `ios/Reports/BetaDeviceTest/c110-localized-visual-transaction-snap-off-20260628T174322Z/`.
    Both current-code NLE runs recorded failures `[]`, display `120.0`,
    source/observer `30.0`, frame drops `0`, playback cache rebuilds `0`,
    render packet samples `16`, SwiftUI publish events `0`, C108 boundary
    transaction identities `70/70`, C109 boundary coalescing `70/70`, C110
    localized boundary ratio `1.0`, affected cell max `2`, and whole-surface
    videoState invalidation max `0`. Boundary-near playback position publish max
    stayed bounded at `19` on both snap modes; tick-skip max was `30/27`.
    CPU p95 was mixed: `91.0` snap-on and `85.7` snap-off, so the next NLE CPU
    owner remains open for snap-on-specific pressure.
  - C111 playback overlay publish reducer landed in `01.00.24 (80)`.
    Connected-iPad changed-feature proof passed `basic_features`,
    `editor_workflow`, and dense snap-on `nle_playback`:
    `ios/Reports/BetaDeviceTest/c111-root-publish-overlay-pass-20260628T181547Z/`.
  - C111 dense snap-off proof passed:
    `ios/Reports/BetaDeviceTest/c111-root-publish-overlay-snap-off-20260628T181710Z/`.
    Both current-code NLE runs recorded failures `[]`, display `120.0`,
    source/observer `30.0`, frame drops `0`, playback cache rebuilds `0`,
    render packet samples `16/17`, SwiftUI publish events `0`, C108 boundary
    transactions `70`, C110 localized boundary ratio `1.0`, whole-surface
    videoState invalidation max `0`, C111 root active-subtitle publish max `0`,
    suppressed root publish max `1`, localized playback bus max `1`, and snap
    tick budget max below `0.007ms`. CPU p95 improved to `81.8` snap-on and
    `79.1` snap-off; remaining risk is boundary tick-skip max `37` on both snap
    modes.
  - C112 boundary tick-skip owner selection landed in `01.00.25 (81)`.
    Connected-iPad changed-feature proof passed `basic_features`,
    `editor_workflow`, and dense snap-on `nle_playback`:
    `ios/Reports/BetaDeviceTest/c112-boundary-owner-selection-pass-20260628T215848Z/`.
  - C112 dense snap-off proof passed:
    `ios/Reports/BetaDeviceTest/c112-boundary-owner-selection-snap-off-20260628T220842Z/`.
    Both current-code NLE runs recorded failures `[]`, display `120.0`,
    source/observer `30.0`, frame drops `0`, playback cache rebuilds `0`,
    render packet samples `17/16`, SwiftUI publish events `0`, C112 owner
    selection ratio `1.0`, unexpected display tick-skip count `0`, overlay fanout
    max `1`, visible density max `96`, and visual snapshots captured. CPU p95 was
    `80.6` snap-on and `78.5` snap-off; next owner is visible-density/static
    primitive pressure rather than boundary tick scheduling.
  - C113 visible-density primitive-pressure owner selection landed in
    `01.00.26 (82)`. Connected-iPad changed-feature proof passed
    `basic_features` and dense snap-on `nle_playback`:
    `ios/Reports/BetaDeviceTest/c113-primitive-pressure-pass-20260628T230416Z/`.
  - C113 dense snap-off proof passed:
    `ios/Reports/BetaDeviceTest/c113-primitive-pressure-snap-off-20260628T230716Z/`.
    Both current-code NLE runs recorded failures `[]`, display `120.0`,
    source/observer `30.0`, frame drops `0`, playback cache rebuilds `0`,
    render packet samples `17/16`, SwiftUI publish events `0`, C113 boundary
    primitive-pressure ratio `1.0`, visible density max `96`, static primitive
    max `288`, dynamic primitive max `5`, pressure score max `3.05`, violation
    sum `0`, and visual snapshots captured. CPU p95 was `77.3` snap-on and
    `80.5` snap-off; next owner is dense subtitle track primitives.
  - Playhead/time widget intrinsic-contract restoration passed focused
    tests and connected-iPad proof. Changed-feature proof passed `basic_features`
    and dense `nle_playback`:
    `ios/Reports/BetaDeviceTest/playhead-widget-contract-20260629-r2/`.
    Additional `editor_workflow` proof passed:
    `ios/Reports/BetaDeviceTest/playhead-widget-contract-20260629-r2-editor_workflow/`.
    Device analyzer recorded display `120.0`, source/observer `30.0`, frame
    drops `0`, playback cache rebuilds `0`, render packet samples `16`, time
    widget applied width min `92.0`, subtitle preview applied width min `220.0`,
    min-width violations `0/0`, and handle-line desync max `0.0px`.
  - Playhead handle detachment raw-placement diagnostics passed focused tests,
    generic build, install/launch, and connected-iPad changed-feature proof:
    `ios/Reports/BetaDeviceTest/playhead-placement-raw-proof-20260629T0830Z/`.
    The dense `nle_playback` analyzer recorded failures `[]`, app version/build
    `01.00.26 (82)`, display/source/observer `120.0/30.0/30.0`, frame drops `0`,
    playback cache rebuilds `0`, render packet samples `17`, SwiftUI publish
    events `0`, widget samples `68`, time widget applied width min `92.0`,
    subtitle preview applied width min `220.0`, handle/grip line desync max
    `0.0`, handle rail violations `0`, idle grip detach count `0`, and visual
    snapshots captured.
  - Playhead/time widget intrinsic-width hardening landed in
    `01.00.30 (86)`. Connected-iPad changed-feature proof passed
    `basic_features` and dense snap-on `nle_playback`:
    `ios/Reports/BetaDeviceTest/playhead-widget-width-108-final-20260629T015103Z/`.
    The dense `nle_playback` analyzer recorded failures `[]`,
    display/source/observer `120.0/30.0/30.0`, frame drops `0`, playback cache
    rebuilds `0`, render packet samples `17`, time widget applied width min
    `108.0`, measured width max `100.5`, applied-below-measured count `0`,
    subtitle preview applied width min `220.0`, measured width max `227.5`,
    subtitle applied-below-measured count `0`, handle/grip line desync max
    `0.0`, handle rail violations `0`, idle grip detach count `0`, SwiftUI
    publish events `0`, CPU p95 `55.3`, and visual snapshots captured.
  - C114 dense subtitle track primitive reducer landed in `01.00.27 (83)`.
    Connected-iPad changed-feature proof passed `basic_features` and dense
    snap-on `nle_playback`:
    `ios/Reports/BetaDeviceTest/c114-dense-primitive-pass-20260629T0010Z/`.
  - C114 dense snap-off proof passed:
    `ios/Reports/BetaDeviceTest/c114-dense-primitive-snap-off-20260629T0015Z/`.
    Both current-code NLE runs recorded failures `[]`, display `120.0`,
    source/observer `30.0`, frame drops `0`, playback cache rebuilds `0`,
    render packet samples `16/16`, SwiftUI publish events `0`, C114 boundary
    primitive-reducer ratio `1.0`, interactive/chrome primitive reduction max
    `95/95`, reduced static primitive max `98`, static primitive pressure
    reduction max `190`, reduced static pressure score max `1.02`, violation sum
    `0`, and visual snapshots captured. CPU p95 was `48.5` snap-on and `48.5`
    snap-off. C112 tick-skip burst max `90/91` was accepted only because
    expected 120Hz-to-source-FPS skip proof was present and unexpected skip count
    was `0`.
  - C105b text-visible playback probe and C114 input-hit-test preservation
    landed in `01.00.28 (84)`. Connected-iPad changed-feature proof passed
    `basic_features` and dense snap-on `nle_playback`:
    `ios/Reports/BetaDeviceTest/c105b-hit-test-pass-20260629T0938Z/`.
    The dense NLE analyzer recorded failures `[]`, display/source/observer
    `120.0/30.0/30.0`, frame drops `0`, playback cache rebuilds `0`, render
    packet samples `16`, CPU p95 `55.2`, C114 hit-test-only primitive max `95`,
    input hit-test primitive max `96`, and preservation violation sum `0`.
  - C105b text-visible snap-on proof passed:
    `ios/Reports/BetaDeviceTest/c105b-text-visible-snap-on-pass-20260629T0945Z/`.
    It recorded failures `[]`, display/source/observer `120.0/30.0/30.0`, frame
    drops `0`, render packet samples `17`, C105 static text block max `48`, line
    max `48`, character max `1911`, CPU p95 `99.2`, playback cache rebuild events
    `2`, and cache rebuild events `8`. This is the next evidence-backed owner
    for visible text measurement/cache work.
  - C115 visible-text display-line cache and high-zoom retained prewarm landed
    in `01.00.29 (85)`. Connected-iPad changed-feature proof passed
    `basic_features` and dense snap-on `nle_playback`:
    `ios/Reports/BetaDeviceTest/c115-visible-text-cache-prewarm-pass-20260629T011957Z/`.
  - C115 text-visible snap-on proof passed:
    `ios/Reports/BetaDeviceTest/c115-text-visible-prewarm-snap-on-pass-20260629T012112Z/`.
    It recorded failures `[]`, display/source/observer `120.0/30.0/30.0`, frame
    drops `0`, playback cache rebuilds `0`, render packet samples `16`, visible
    subtitle render node max `96`, C115 playback cache hit max `48`, miss max
    `0`, playhead/widget min-width and detachment violations `0`, CPU p95
    `98.1`, and visual snapshots captured.
  - C115 dense snap-off proof passed:
    `ios/Reports/BetaDeviceTest/c115-dense-nle-snap-off-pass-20260629T012226Z/`.
    It recorded failures `[]`, display/source/observer `120.0/30.0/30.0`, frame
    drops `0`, playback cache rebuilds `0`, render packet samples `16`, C114
    input-hit preservation violation sum `0`, CPU p95 `54.7`, and visual
    snapshots captured. The remaining CPU owner for text-visible playback is a
    retained/raster static subtitle text layer, not AV playback or diagnostics
    churn.
  - C116 retained static subtitle text raster layer and subtitle preview `240pt`
    guard passed connected-iPad changed-feature proof:
    `ios/Reports/BetaDeviceTest/c116-retained-static-text-layer-preview240-changed-feature-final-20260629T023011Z/`.
  - C116 text-visible snap-on proof passed:
    `ios/Reports/BetaDeviceTest/c116-retained-static-text-raster-preview240-snap-on-20260629T022459Z/`.
    It recorded failures `[]`, display/source/observer `120.0/30.0/30.0`, frame
    drops `0`, playback cache rebuilds `0`, render packet samples `16`, C116
    playback raster cache hit max `48`, miss max `0`, rebuild max `0`, fallback
    max `0`, stability-key changes `0`, retained static text primitive max
    `48`, SwiftUI static text body max `0`, subtitle preview applied width min
    `240.0`, measured width max `227.5`, applied-below-measured count `0`, time
    widget applied-below-measured count `0`, CPU p95 `93.5`, and visual
    snapshots captured.
  - C117 boundary publish reducer and attribution proof landed in
    `01.00.32 (88)`. Connected-iPad changed-feature proof passed
    `basic_features` and `nle_playback`:
    `ios/Reports/BetaDeviceTest/c117-boundary-publish-attribution-pass-20260629T1236Z/`.
  - C117 text-visible snap-on proof passed:
    `ios/Reports/BetaDeviceTest/c117-text-visible-detachment-clean-pass-20260629T1239Z/`.
    It recorded failures `[]`, display/source/observer `120.0/30.0/30.0`, frame
    drops `0`, playback cache rebuilds `0`, render packet samples `16`, C117
    boundary publish suppressed max `33`, sent max `0`, C117 render-clock
    records `32`, compositor records `16`, unknown owner candidates `{}`,
    playhead handle/grip desync max `0`, playhead/widget min-width violations
    `0`, current-session `playhead_overlay_detachment_detected` count `0`, CPU
    p95 `92.6`, and visual snapshots captured. Boundary publish fanout is now
    reduced/proved; the next text-visible CPU owner is retained static text
    compositor or high-zoom render-clock/compositor cost, not AV playback.
  - C118 high-zoom render-clock budget proof landed in `01.00.33 (89)`.
    Connected-iPad changed-feature proof passed `basic_features`,
    `editor_workflow`, and `nle_playback`:
    `ios/Reports/BetaDeviceTest/c118-render-clock-budget-changed-feature-20260629T1301Z/`.
  - C118 text-visible snap-on proof passed:
    `ios/Reports/BetaDeviceTest/c118-high-zoom-render-clock-text-visible-20260629T1304Z/`.
    It recorded failures `[]`, display/source/observer `120.0/30.0/30.0`, frame
    drops `0`, playback cache rebuilds `0`, render packet samples `17`, C118
    high-zoom budget active records `32`, target publish rate max `30.0Hz`,
    observed publish rate max `28.978Hz`, unknown owner candidates `{}`,
    playhead handle/grip desync max `0`, playhead/widget min-width violations
    `0`, current-session `playhead_overlay_detachment_detected` count `0`, CPU
    p95 `70.3`, and visual snapshots captured. High-zoom render-clock fanout is
    now budgeted to source-frame cadence; any next CPU owner should be selected
    from retained static text compositor or video/compositor proof.
  - C119 static text composited-surface cache proof landed in `01.00.34 (90)`.
    Connected-iPad changed-feature proof passed `basic_features` and
    `nle_playback`:
    `ios/Reports/BetaDeviceTest/c119-static-text-surface-cache-guard-changed-feature-20260629T1344Z/`.
  - C119 text-visible snap-on proof passed:
    `ios/Reports/BetaDeviceTest/c119-static-text-surface-cache-guard-text-visible-20260629T1345Z/`.
    It recorded failures `[]`, display/source/observer `120.0/30.0/30.0`, frame
    drops `0`, playback cache rebuilds `0`, render packet samples `16`, C119
    source tiles max `48`, composited draw max `3`, tile draw reduction max
    `45`, reduction ratio max `0.94`, playback surface cache
    miss/rebuild/fallback max `0`, surface stability changes `0`, playhead
    handle/grip desync max `0`, playhead/widget min-width violations `0`,
    current-session `playhead_overlay_detachment_detected` count `0`, CPU p95
    `71.1`, and visual snapshots captured. Video/compositor is not the current
    evidence-backed owner.
  - C120 viewport-overdraw attribution proof landed in `01.00.35 (91)`.
    Connected-iPad changed-feature proof passed `basic_features` and
    `nle_playback`:
    `ios/Reports/BetaDeviceTest/c120-viewport-overdraw-changed-feature-pass-20260629T1421Z/`.
    Standard dense playback recorded failures `[]`, display/source/observer
    `120.0/30.0/30.0`, frame drops `0`, playback cache rebuilds `0`, render
    packet samples `16`, C120 field counts `16`, content/viewport ratio max
    `1.0`, full-width layer draw-area ratio max `4.0`, owner candidate `none`,
    and CPU p95 `61.2`.
  - C120 text-visible snap-on proof passed:
    `ios/Reports/BetaDeviceTest/c120-viewport-overdraw-text-visible-20260629T1423Z/`.
    It recorded failures `[]`, display/source/observer `120.0/30.0/30.0`, frame
    drops `0`, playback cache rebuilds `0`, render packet samples `16`, C120
    content/viewport ratio max `100.0`, content width max `136600.0`, viewport
    width max `1366.0`, full-width timeline layer count max `4`, full-width
    layer draw-area ratio max `400.0`, owner candidates
    `full_width_timeline_layers:15, none:1`, playhead handle/grip desync max
    `0`, playhead/widget min-width violations `0`, CPU p95 `73.7`, and visual
    snapshots captured. C120 selected full-width timeline layer
    clipping/reduction as the next evidence-backed NLE owner.
  - C121 viewport layer clipping/reduction proof landed in `01.00.36 (92)`.
    Connected-iPad changed-feature proof passed `basic_features` and
    `nle_playback`:
    `ios/Reports/BetaDeviceTest/c121-viewport-layer-clipping-final-20260629T1502Z/`.
    Standard dense playback recorded failures `[]`, display/source/observer
    `120.0/30.0/30.0`, frame drops `0`, playback cache rebuilds `0`, render
    packet samples `16`, C121 field counts present, after full-width layer count
    max `0`, viewport layer draw-area ratio max `4.0`, hit-test overlay
    not-preserved count `0`, owner candidate `none`, and CPU p95 `54.3`.
  - C121 text-visible snap-on proof passed:
    `ios/Reports/BetaDeviceTest/c121-viewport-layer-clipping-final-text-visible-20260629T1504Z/`.
    It recorded failures `[]`, display/source/observer `120.0/30.0/30.0`, frame
    drops `0`, playback cache rebuilds `0`, render packet samples `16`, C120
    content/viewport ratio max `100.0`, C120 full-width layer draw-area ratio max
    `400.0`, C121 active records `15`, clipped layer count max `4`, after
    full-width layer count max `0`, layer width reduction ratio max `0.99`,
    viewport layer draw-area ratio max `4.0`, full-width draw-area reduction
    ratio max `0.99`, visible content coverage min `1.0`, hit-test overlay
    not-preserved count `0`, C114 input-hit-test violation sum `0`, playhead
    handle/grip desync max `0`, widget applied-below-measured counts `0`, CPU
    p95 `72.0`, and visual snapshots captured. The next NLE owner is remaining
    viewport-local static canvas paint/cache attribution, not full-width layer
    span.
  - C122 viewport-page static canvas fill cache landed in `01.00.37 (93)`.
    Connected-iPad changed-feature proof passed `basic_features` and
    `nle_playback`:
    `ios/Reports/BetaDeviceTest/c122-static-canvas-surface-cache-final-20260629T1600Z/`.
    Standard dense playback recorded failures `[]`, display/source/observer
    `120.0/30.0/30.0`, frame drops `0`, playback cache rebuilds `0`, render
    packet samples `17`, C122 source fill primitive max `96`, painted fill
    primitive max `1`, reduction ratio max `0.99`, cache miss/rebuild/fallback
    max `0/0/0`, owner candidates `viewport_page_static_canvas_cache:16,
    none:1`, playhead handle/grip desync max `0`, widget min-width violations
    `0`, CPU p95 `56.7`, and visual snapshots captured.
  - Dedicated C122 high-zoom text-visible proof passed:
    `ios/Reports/BetaDeviceTest/c122-static-canvas-surface-cache-text-visible-20260629T1558Z/`.
    It recorded failures `[]`, display/source/observer `120.0/30.0/30.0`,
    frame drops `0`, playback cache rebuilds `0`, render packet samples `17`,
    C121 active-record ratio `0.94`, C121 after full-width layer count max `0`,
    C122 active-record ratio `0.94`, source fill primitive max `96`, painted
    fill primitive max `23`, reduction count max `73`, reduction ratio max
    `0.76`, cache hit max `23`, cache miss/rebuild/fallback max `0/0/0`,
    cache stability key changes `0`, playhead/widget violations `0`, CPU p95
    `76.4`, and visual snapshots captured. STT/full validation was not run
    because this slice touched NLE render/validation paths only.
  - C123 viewport static canvas surface pruning landed in `01.00.38 (94)`.
    Connected-iPad changed-feature proof passed `basic_features` and
    `nle_playback`:
    `ios/Reports/BetaDeviceTest/c123-static-canvas-surface-pruning-final-20260629T1632Z/`.
    Standard dense playback recorded failures `[]`, display/source/observer
    `120.0/30.0/30.0`, frame drops `0`, playback cache rebuilds `0`, render
    packet samples `16`, C122 source/painted fill primitive max `96/1`, C123
    resolved/drawn surface max `1/1`, playhead handle/grip desync max `0`,
    widget min-width violations `0`, CPU p95 `56.4`, and visual snapshots
    captured.
  - Dedicated C123 high-zoom text-visible proof passed:
    `ios/Reports/BetaDeviceTest/c123-static-canvas-surface-pruning-text-visible-20260629T1636Z/`.
    It recorded failures `[]`, display/source/observer `120.0/30.0/30.0`,
    frame drops `0`, playback cache rebuilds `0`, render packet samples `16`,
    C121/C122 active-record ratios `0.94/0.94`, C122 source/painted fill
    primitive max `96/2`, C123 active-record ratio `0.94`, resolved/drawn/pruned
    surface max `23/2/22`, pruned ratio max `0.96`, C122 cache
    miss/rebuild/fallback max `0/0/0`, playhead/widget violations `0`, CPU p95
    `71.3`, and visual snapshots captured. STT/full validation was not run
    because this slice touched NLE render/validation paths only.
  - C124 viewport static text surface pruning landed in `01.00.39 (95)`.
    Connected-iPad changed-feature proof passed `basic_features` and
    `nle_playback`:
    `ios/Reports/BetaDeviceTest/c124-static-text-surface-pruning-final-r2-20260629T080959Z/`.
    Standard dense playback recorded failures `[]`, display/source/observer
    `120.0/30.0/30.0`, frame drops `0`, playback cache rebuilds `0`, render
    packet samples `16`, C124 fields present, playhead/widget violations `0`,
    CPU p95 `56.9`, and visual snapshots captured.
  - Dedicated C124 high-zoom text-visible proof passed:
    `ios/Reports/BetaDeviceTest/c124-static-text-surface-pruning-text-visible-r2-20260629T081118Z/`.
    It recorded failures `[]`, display/source/observer `120.0/30.0/30.0`,
    frame drops `0`, playback cache rebuilds `0`, render packet samples `17`,
    C119 source/composited/drawn static text surface max `48/3/2`, C124
    active-record ratio `0.94`, resolved/drawn/pruned surface max `3/2/2`,
    pruned ratio max `0.67`, C119/C124 cache miss/rebuild/fallback max `0/0/0`,
    playhead/widget violations `0`, CPU p95 `73.4`, and visual snapshots
    captured. STT/full validation was not run because this slice touched NLE
    render/validation paths only.
  - C125/C126 viewport static text source pruning and high-zoom retained
    render-window tightening landed in `01.00.40 (96)`.
    Connected-iPad changed-feature proof passed `basic_features` and
    `nle_playback`:
    `ios/Reports/BetaDeviceTest/c126-highzoom-retained-window-changed-feature-20260629T090929Z/`.
  - Dedicated C126 high-zoom text-visible proof passed:
    `ios/Reports/BetaDeviceTest/c126-highzoom-retained-window-text-visible-final-20260629T090704Z/`.
    It recorded failures `[]`, display/source/observer `120.0/30.0/30.0`,
    frame drops `0`, CPU p95 `63.2`, visible render nodes max `66`, skipped
    render nodes max `64`, render packet samples `16`, C125 prepared source max
    `22`, C125 skipped ratio max `0.47`, C119 source/composited/drawn max
    `22/3/2`, C122 source fill primitive max `66`, cache miss/rebuild/fallback
    max `0/0/0`, bounded playback cache rebuild events `2`, playhead/widget
    violations `0`, and visual snapshots captured. STT/full validation was not
    run because this slice touched NLE render/validation paths only.
  - `01.00.41 (97)` boundary-stress proof gate passed connected-iPad
    changed-feature proof:
    `ios/Reports/BetaDeviceTest/boundary-stress-changed-feature-20260629T0944Z/`,
    plus NLE-only snap-on/off proof:
    `ios/Reports/NLEValidationMatrix/boundary-stress-nle-only-20260629T0946Z/`.
    Snap-on/off recorded failures `[]`, display/source/observer `120/30/30`,
    frame drops `0/0`, playback cache rebuilds `0/0`, render packet samples
    `17/16`, boundary crossings `70/70`, boundary-stress tick max `62/62`,
    publish max `18/18`, CPU p95 `56.6/55.8`, SwiftUI publish events `0/0`,
    playhead handle/grip desync `0.0/0.0`, and widget width violations `0/0`.
  - `01.00.42 (98)` projection-reuse validation gate passed connected-iPad
    changed-feature proof:
    `ios/Reports/BetaDeviceTest/projection-reuse-gate-changed-feature-20260629T1910Z/`,
    plus NLE-only snap-on/off proof:
    `ios/Reports/NLEValidationMatrix/projection-reuse-gate-nle-only-20260629T1912Z/`.
    Changed snap-on recorded failures `[]`, display/source/observer
    `120/30/30`, frame drops `0`, playback cache rebuilds `0`, render packet
    samples `17`, boundary crossings `70`, projection reuse `301`,
    boundary-stress tick/publish/CPU `60/17/56.5`, SwiftUI publish events `0`,
    playhead handle/grip desync `0.0/0.0`, time widget applied/measured
    `108.0/100.5`, preview widget applied/measured `240.0/227.5`, and widget
    width violations `0/0`. Matrix snap-on/off recorded projection reuse
    `300/301`, tick max `61/61`, publish max `18/17`, CPU p95 `56.5/55.8`,
    frame drops `0/0`, playback cache rebuilds `0/0`, and widget width
    violations `0/0`.
- `2026-07-06 KST` latest NLE text-visible strict gate proof:
  `ios/Reports/BetaDeviceTest/c145-forward-text-window-midpoint-text-visible-20260705T204440Z/`
  passed connected iPad `nle_playback` with failures `[]`. It recorded app
  version/build `01.00.56 (113)`, session
  `12E15B4E-12FE-4CE5-A3E1-CBEB76202367`, display/source/observer
  `120.0/30.0/30.0`, frame drops `0`, CPU p95 `78.0`, visible/static subtitle
  render max `65/68`, skipped render nodes max `64`, C116/C119 static text
  cache miss/rebuild/fallback max `0/0/0`, C124 pruning active ratio above
  gate, C125 prepared source max `22`, C132 lookup/hit/miss max `474/467/7`,
  C137 track hit-test overlay active records `16`, and visual snapshots
  captured. This supersedes the earlier C137/C144 CPU-only failures for the
  strict text-visible NLE speed gate; physical two-finger UITouch proof remains
  a separate live touch blocker.
- current Recognition/STT conclusion:
  - The current local proof surface keeps live publishing accuracy-first:
    stable rows may publish progressively, while `.recognizing` rows stay hidden
    from the subtitle timeline and are counted in proof JSONL. The analyzer now
    has an explicit `--require-accuracy-first-live-publish` gate for this.
  - Medium model lifecycle remains externally blocked until manifest-accepted
    connected-iPad install/recognition/delete/relaunch proof exists.
  - VAD-assisted default selection remains blocked until same-media
    reference-grounded WER/CER, timestamp drift, missed-speech, and coverage
    proof accepts a non-regressing path. Raw VAD stalled-run evidence is now
    visible in the audit output, but remains diagnostic-only and cannot promote
    the raw path.
- latest docs/action queue validation:
  - `git diff --check`
  - `cd ios && Scripts/validate_version.sh`
  - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_nle_text_visible_playback_probe.py`
  - generic iOS build:
    `ios/Reports/Logs/generic-build-projection-reuse-010042.log`
  - dry-run runner wiring:
    `ios/Reports/Logs/projection-reuse-gate-dry-run/manifest.json`
  - connected-iPad changed-feature proof:
    `projection-reuse-gate-changed-feature-20260629T1910Z`.
  - connected-iPad NLE-only snap-on/off proof:
    `projection-reuse-gate-nle-only-20260629T1912Z`.
  - connected-iPad install/launch proof:
    `ios/Reports/Logs/device-build.log`, `ios/Reports/Logs/device-install.log`,
    and `ios/Reports/Logs/device-launch.log`.
- release-vs-behavior note: archive/export/upload and TestFlight VALID are
  delivery proof, not current connected-iPad behavior proof.
- `2026-07-06 KST` NLE clip-strip cross-render memoization validation:
  `WaveformPanelView` now routes clip-strip blocks through
  `NLEClipStripBlockCacheOwner` and reuses unchanged clip signatures across
  render reevaluations. Passed `git diff --check`, focused simulator method
  tests for
  `NLEMulticlipTimelinePlannerTests/clipStripBlocksResolveTimelineFractionsAndSelection`,
  `clipStripBlockCacheReusesBlocksForUnchangedSignature`,
  `clipStripBlockCacheRebuildsForVisibleTimelineSignatureChanges`, and
  `NLEClipStripTimelineLayoutTests/unifiedClipOverlayUsesWhiteLabelsGrayBoxesAndSelectedWaveformTint`,
  plus `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption
  -destination 'generic/platform=iOS' build -quiet`. A broader
  `NLEMulticlipTimelinePlannerTests` class run still fails the pre-existing
  `snappingSelectedClipToPreviousGapMovesOnlySelectedClipAndPreservesSourceRange`
  test; this slice has no current-HEAD connected-iPad runtime proof because the
  iPad is not connected.
- Same final validation also covers the KPD long-file split currently in the
  worktree: Whisper menu recognition moved to
  `ContentViewModel+WhisperMenuRecognition.swift`, and large
  `ContentViewModelTests` groups moved into focused extension/helper files.
  Generic iOS build initially exposed three cross-file `private` helper access
  blockers in the split Whisper extension; those helpers are now module-internal
  and the generic build passes.
- `2026-07-06 KST` C149 global-canvas geometry memoization validation:
  `SubtitleGlobalCanvasView` now caches subtitle/clip geometry through
  `SubtitleGlobalCanvasSnapshotGeometryCacheOwner` and composes only playhead,
  viewport, and active clip selection per playback/layout reevaluation. Passed
  `git diff --check`, focused simulator
  `TaptionTests/SubtitleGlobalCanvasSnapshotTests`, `python3 -m unittest
  ios/Scripts/test_analyze_nle_perceived_delay.py` (`24` tests), and generic
  iOS build. This is simulator/source/build proof only; the physical
  same-direction two-finger UITouch gate remains open.
- Same build batch also includes small UX hardening already present in the
  worktree: gap row single-tap transfer stays selection-only while another text
  session is active, frame-jump text input caps numeric length, split preview
  preserves an intentionally empty left preview, voice-script recording moves
  archive the source artifact when the target already has one, and timeline
  render deferral state reads/writes are lock-protected. It also preserves
  existing recent-project recency during managed-folder scans. It includes
  source-safety hardening for AISS clip minimum end-frame mapping, diagnostic
  file-handle close, AV1 frame-index clamping, and paired boundary move
  capacity. Focused `RecentProjectStoreTests` passed. Focused owner runtime
  execution was attempted but the simulator
  failed before test-body execution with
  `FBSOpenApplicationServiceErrorDomain` / `Busy`; generic iOS build and
  simulator `build-for-testing` passed.
- `2026-07-06 KST` C150 waveform render-signature dedup validation:
  `DetailedWaveformView` now computes waveform column width and
  `WaveformColumnRenderSignature` once and passes the same signature to
  `WaveformColumnRenderCache`, preserving the `.id(renderSignature)` value while
  removing the duplicate signature/fingerprint build from the hot waveform
  render path. Passed `git diff --check`, focused simulator
  `TaptionTests/WaveformColumnRenderCacheTests`,
  `TaptionTests/WaveformVisibleRegionLayoutTests`,
  `TaptionTests/WaveformSpeechOverlayLayoutTests`,
  `TaptionTests/WaveformSpeechOverlayMergeCacheTests`, and generic iOS build.
  This remains source/simulator/build proof only; no current-HEAD connected-iPad
  runtime proof is claimed.
- `2026-07-06 KST` C151 NLE synced clip lookup / playback-tick leaf isolation
  validation: `NLEMulticlipTimelinePlanner.SyncedClipIndex` preserves the
  existing synced-clip boundary/gap/filter contract while allowing
  `ContentViewModel` to reuse the ordered clip lookup during playback. The same
  local closeout train moves per-frame playback tick state to leaf consumers
  for the video position badge, waveform clip highlight, and global-canvas
  marker.
  Passed `git diff --check`, targeted simulator tests on `iPad (A16)` for
  `NLEMulticlipTimelinePlannerTests/syncedClipIndexPreservesBoundaryGapAndVideoFilterContract`,
  `NLEMulticlipTimelinePlannerTests/syncedClipIndexDetectsTimelineChangesBeforeReuse`,
  and `PlaybackTickLeafIsolationPolicyTests`, plus generic iOS build. The
  `iPad Air 11-inch (M4)` simulator compiled but failed launch with
  `FBSOpenApplicationServiceErrorDomain` / `Busy`; the prior failing snap test
  passed when rerun in isolation. This is source/simulator/build proof only; no
  current-HEAD connected-iPad runtime proof is claimed.
- `2026-07-06 KST` C152 waveform retained render window validation:
  `WaveformPanelView` now renders `DetailedWaveformView` into a page-aligned
  content-space window with one viewport page of margin on both sides, so scroll
  ticks can move the retained waveform through the parent offset instead of
  changing the visible time range on every tick. Passed `git diff --check`,
  targeted simulator `TaptionTests/WaveformRetainedRenderWindowPolicyTests` on
  `iPad (A16)`, and generic iOS build. This is source/simulator/build proof
  only; no current-HEAD connected-iPad runtime proof is claimed.
- `2026-07-06 KST` C153 NLE clip availability memoization validation:
  `WaveformPanelView` now caches selected-clip adjustment/move availability with
  a source-aware signature so scroll/zoom/layout/selection body reevaluations no
  longer re-run the planner filter/sort path when clip topology, selected clip,
  FPS, and source ranges are unchanged. Passed `git diff --check`, targeted
  simulator `TaptionTests/NLEClipAvailabilityCacheTests`, source guard
  `TaptionTests/NLEClipStripTimelineLayoutTests` on `iPad (A16)`, and generic
  iOS build. This is source/simulator/build proof only; no current-HEAD
  connected-iPad runtime proof is claimed.
- `2026-07-06 KST` C154 subtitle frame-track block collection memoization
  validation: `SubtitleFrameTrackView` now caches the pre-canvas
  `timelineBlocks(...)` result and attached boundary-diamond key set with a
  signature covering display subtitles, fps, total frames, override frame
  ranges, split preview, forced selection-move preview ranges, and magnet
  snapping strength. Passed `git diff --check`, targeted simulator
  `TaptionTests/SubtitleFrameTrackBlockCollectionCacheTests`, source guard
  `TaptionTests/NLEClipStripTimelineLayoutTests` on `iPad (A16)`, and generic
  iOS build. This is source/simulator/build proof only; no current-HEAD
  connected-iPad runtime proof is claimed.

## Active Proof Rules

- Record new live verification here only as a short current snapshot.
- Move detailed old logs, long command output, and completed proof narratives to:
  - `ios/Reports/`
  - `docs/planning_queue/complete_action_item.md`
  - `docs/archive_legacy/`
  - git history
- Do not paste full Xcode logs into this file.
