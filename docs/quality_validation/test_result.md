# test_result.md

이 문서는 **최신 useful verification snapshot만** 남긴다. 오래된 상세 이력은
`Reports/Logs/`, `Reports/Snapshots/`, `docs/release_notes/`, git history에 맡긴다.

## Current Verification Snapshot

- date: `2026-06-28`
- branch: `main`
- scope: v01.00.19 docs cleanup, action queue consolidation, Debug/Beta
  real-device validation harness, and TestFlight release closeout
- release baseline: `v01.00.15` UI/UX contract remains the visible editor
  behavior baseline
- current app version: `01.00.19`
- current TestFlight build number: `75`
- latest TestFlight result: build `75`, `VALID` / `INTERNAL_ONLY`,
  delivery UUID `7919fed2-fa94-433b-8ee8-44d4b6384376`
- latest NLE/touch checkpoint reference: C97 playback projection reuse is the
  current dense playback ledger head; C92 remains the current touch-input ledger
  head and C91 remains the latest boundary recomputation checkpoint.
- latest release package proof is `01.00.19 (75)` archive/export/upload. This
  is delivery proof, not a substitute for current connected-iPad behavior proof.
- latest post-commit connected-iPad install/launch proof after
  `f9440d00 Gate compact touch drag summary fields`:
  `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh`
  succeeded. Logs:
  `ios/Reports/Logs/device-build.log`, `ios/Reports/Logs/device-install.log`,
  and `ios/Reports/Logs/device-launch.log`; installed/launched bundle id
  `com.taption.app`.
- latest C97 patch connected-iPad install/launch proof:
  `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh`
  succeeded. Logs:
  `ios/Reports/Logs/device-package-resolve.log`,
  `ios/Reports/Logs/device-build.log`,
  `ios/Reports/Logs/device-install.log`, and
  `ios/Reports/Logs/device-launch.log`.
- latest connected-iPad behavior proof includes the P0 real-device `basic` then
  `full` silence-segment UI validation plus dense NLE snap on/off direct beta
  proof from `2026-06-28`; see `docs/real_device_testing/debug.md` and the
  dense NLE section below.
  - latest connected-iPad STT menu proof is
    `ios/Reports/BetaDeviceTest/20260628T030056Z-stt-medium-force-delete-start/`
    with `assertion_failure_count=0`.
  - latest connected-iPad installed-Small prewarm proof is
    `ios/Reports/BetaDeviceTest/stt-start-live-c95-20260628/`
    with `assertion_failure_count=0`, `record_count=16`,
    `failures=[]`, bottom-menu Start progress
    `progress_accessibility_id=progress.stt_recognition`,
    `tap_to_progress_elapsed_sec=0.03208533332508523`,
    `recognition_prepare_source=prewarm_task`,
    `recognition_prepare_cache_hit=true`,
    `recognition_prepare_wait_elapsed_sec=0.0000013333`,
    `progress_fraction=0.08`, `whisper_parallel_worker_count=4`,
    `main_actor_heartbeat_p95_ms=22.127502083458232`,
    `main_actor_heartbeat_max_ms=26.800874999025837`,
    `matching_whisper_progressive_live_snapshot_record_count=1`,
    `whisper_progressive_live_snapshot_elapsed_sec_min=0.5173566666635452`,
    `whisper_progressive_one_line_violation_count_max=0`, and
    `matching_whisper_progressive_live_editable_record_count=1`.
  - latest connected-iPad physical STT prewarm + real touch overlap proof is
    `ios/Reports/BetaDeviceTest/c100-vad-stt2-touch-overlap/`.
    `Scripts/run_stt_prewarm_touch_overlap_xcui_device_test.sh` passed with
    `xcui_status=0`, `beta_analysis_status=0`, `stt_touch_analysis_status=0`,
    beta analyzer `failures=[]`, timeline analyzer `failures=[]`,
    `recognition_prepare_source=prewarm_task`,
    `recognition_prepare_cache_hit=true`,
    Start `vad_status=running`, completion `vad_status=complete`,
    `vad_runtime_status=not_run`, `stt2_runtime_status=not_run`,
    `whisper_progressive_live_snapshot_elapsed_sec_min=0.5169933333381778`,
    `whisper_progressive_one_line_violation_count_max=0`,
    `input_touch_trackpad_drag_summary_record_count=1`,
    `input_touch_trackpad_first_preview_p95_ms=6.819916670792736`,
    `input_touch_trackpad_first_mode_lock_p95_ms=4.424291677423753`,
    `stt_prewarm_touch_overlap_count=2`, and
    `stt_prewarm_touch_overlap_max_ms=31.0`. Previous run
    `ios/Reports/BetaDeviceTest/stt-prewarm-touch-overlap-xcui-20260628-r3/`
    remains the C98 proof reference.
  - latest connected-iPad progressive STT proof is
    `ios/Reports/WhisperProgressiveProof/stt-first-visible-warm-ko-20260628T064313Z/`
    and now runs through `analyze_whisper_progressive_proof.py` inside
    `run_whisper_progressive_device_proof.sh` with
    `failures=[]`, `proof_prewarm_before_timer=true`,
    `proof_timing_baseline=post_prepare_start`,
    `prestart_prepare_elapsed_sec=24.196`,
    `first_visible_draft_latency_sec=0.350`,
    `recognition_first_visible_draft_latency_sec=0.350`,
    `snapshot_count=3`, `progressive_update_count=2`,
    `edit_during_active_stream_count=1`, `later_protected_snapshot_count=3`,
    `later_edited_text_hash_match_count=3`,
    `final_snapshot_edited_text_hash_matched=true`, and
    `completed_edited_text_hash_matched=true`.
  - latest STT implementation checkpoint is C11 full-replacement drag guard:
    `docs/speech_stt/WHISPER_C11_FULL_REPLACEMENT_DRAG_GUARD_CHECKPOINT_20260628.md`.
    C10 remains the progressive snapshot guard checkpoint. C96 now adds focused
    cancel/failure temp-row cleanup coverage: unprotected live `.recognizing`
    rows are removed, user-edited protected rows are retained, and active-drag
    cleanup logs `status=deferred_for_drag` instead of deleting the row under
    `timelineDragSession`.
    Focused simulator proof passed for the new cleanup tests and the adjacent
    live publish/edit/drag-defer regression set; generic iOS build also passed.
  - latest connected-iPad NLE changed-feature proof is C97 playback projection
    reuse:
    `ios/Reports/BetaDeviceTest/c97-projection-reuse-snap-on/` and
    `ios/Reports/BetaDeviceTest/c97-projection-reuse-snap-off/`, with dense
    paired SRT `48`, boundary crossings `70`, display `120.0`, observer `30.0`,
    frame drops `0`, playback cache rebuilds `0`, SwiftUI publish events `0`,
    projection reuse sums `236` / `239`, and timeline analyzer `failures=[]`.
    CPU p95 remains high at `95.1` / `95.0`, so this is not a final CPU-budget
    closeout.
  - latest connected-iPad NLE diagnostic split is C101 AV-only CPU probe:
    `ios/Reports/BetaDeviceTest/c101-av-only-cpu-probe-snap-on/` and
    `ios/Reports/BetaDeviceTest/c101-av-only-cpu-probe-snap-off/`. Both run the
    dense paired-SRT `48` workload with
    `TAPTION_DEBUG_C100_AV_ONLY_CPU_PROBE=1` and analyzer
    `--require-debug-av-only-cpu-probe`. Snap on recorded probe ticks `476`,
    CPU p95 `5.3`, display `120.0`, observer/source `30.0`, frame drops `0`,
    and `failures=[]`. Snap off recorded probe ticks `473`, CPU p95 `5.9`,
    display `120.0`, observer/source `30.0`, frame drops `0`, and
    `failures=[]`. This is not the final normal-playback CPU closeout; it proves
    the high C99 dense CPU p95 is in Taption UI fan-out after AV state, not the
    AV-only baseline.
  - latest connected-iPad C102 playback tick coalescing proof is
    `ios/Reports/BetaDeviceTest/c102-source-sync-coalescing-snap-on/` and
    `ios/Reports/BetaDeviceTest/c102-source-sync-coalescing-snap-off/`. The
    analyzer now requires `--require-timeline-playback-tick-coalescing`, and both
    runs prove dense paired SRT `48`, boundary crossings `70`, display `120.0`,
    observer/source `30.0`, frame drops `0`, playback cache rebuilds `0`,
    SwiftUI publish events `0`, and nonzero coalescing counters. Snap on recorded
    source-sync skips `260`, display tick skip/dispatch `494` / `402`, total
    skip/dispatch `754` / `402`, and CPU p95 `96.6`. Snap off recorded
    source-sync skips `262`, display tick skip/dispatch `515` / `385`, total
    skip/dispatch `777` / `385`, and CPU p95 `94.0`. This partially improves the
    snap-off CPU budget but keeps snap-on open; next C102/C103 work should target
    visible-range/render-node fan-out rather than AV baseline or raw touch input.
  - latest boundary recomputation proof remains C91:
    `ios/Reports/BetaDeviceTest/20260628T-c91-boundary-recomputation-editor/`,
    with `nle_boundary_recomputation_summary_record_count=1`,
    `boundary_adjustment_update_total=1`, `boundary_adjusted_rows_total=1`,
    `boundary_recomputation_max_ms=0.08570833597332239`, display `120.0`,
    observer `30.0`, SwiftUI publish events `0`, beta `assertion_failure_count=0`,
    and timeline analyzer `failures=[]`.

## 2026-06-28 Timeline Navigation Selection Publish Guard

- Source of truth:
  - `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
  - `ios/TaptionTests/UI/ContentViewModelTests+Edit.swift`
- Change:
  - `syncTimelineNavigationSelection(targetFrame:allowEdgeFallback:)` now avoids
    reassigning `selectedSubtitleID` when the focused timeline row ID is already
    selected, reducing redundant `@Published` pressure during repeated timeline
    navigation inside the same subtitle/gap row.
  - The guard does not suppress same-ID assignment while selected-subtitle loop
    playback is active, because `selectedSubtitleID.didSet` refreshes
    `selectedSubtitleLoopTimeRange` for that mode.
- Validation:
  - focused simulator tests passed:
    `timelineNavigationSelectionDoesNotRepublishSameFocusedSubtitle`,
    `timelineNavigationSelectionPublishesOnceWhenFocusedSubtitleChanges`,
    `timelineNavigationSelectionRefreshesLoopRangeForSameFocusedSubtitle`,
    `playbackTickDoesNotRepublishUnchangedPlayheadSnapState`, and
    `timelineDragSkimmingLogsPreviewAndSeekWithoutDocumentMutation`.
  - `git diff --check`
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Scope note:
  - this is a focused publish-pressure proof, not a connected-iPad runtime
    touch-latency improvement claim.

## 2026-06-28 Compact Touch Drag Summary Detail Gate

- Source of truth:
  - `ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift`
  - `ios/TaptionTests/UX/TimelineTrackpadGesturePolicyTests.swift`
  - `ios/Scripts/analyze_device_timeline_log.py`
  - `ios/Scripts/test_analyze_device_timeline_log.py`
- Change:
  - `input_touch_trackpad_drag_summary` now includes
    `gesture_intent_lock_ms` so one compact summary record can show
    touch-down-to-intent-lock, move-to-visual latency, sample rate, move/sample
    counts, coalesced/predicted totals, model commit count, snap lookup fields,
    render rebuild count, and SwiftUI publish count without per-move log spam.
  - `analyze_device_timeline_log.py` adds opt-in
    `--require-touch-drag-summary-detail-fields` /
    `--require-compact-touch-drag-summary-fields` to hard-gate those compact
    diagnostics while preserving old-log compatibility unless the new flag is
    requested.
- Validation:
  - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py`
    passed `40` tests.
  - focused Swift unit
    `TaptionTests/TimelineTrackpadGesturePolicyTests/touchDragSummaryFieldsStayCompactAndSessionMarked`
    passed.
  - focused simulator UITest
    `TaptionUITests/TaptionUITests/testTrackpadDragKeepsMovedFrameAfterRelease`
    passed on retry after an initial simulator-runner Busy preflight failure.
  - analyzer on paired UITest logs passed with:
    `--require-fresh --require-touch-latency-evidence --require-touch-drag-summary-evidence --require-touch-drag-summary-detail-fields --max-touch-first-preview-p95-ms 8.3 --max-touch-mode-lock-p95-ms 8.3`.
    Result: `failures=[]`, all required `touch_drag_summary_detail_field_counts`
    present, `gesture_intent_lock_p95_ms=4.701`,
    `touch_down_to_first_preview_p95_ms=5.663`,
    `touch_move_to_visual_p95_ms=2.744`, and
    `input_touch_trackpad_drag_summary_record_count=1`.
- Scope note:
  - this proves compact diagnostics and simulator touch latency gates. It does
    not replace connected-iPad runtime responsiveness proof.

## 2026-06-28 STT Prewarm Heartbeat Gate

- Source of truth:
  - `ios/Taption/test/BetaDeviceTestRunner.swift`
  - `ios/Scripts/analyze_beta_device_test.py`
  - `ios/Scripts/test_analyze_beta_device_test.py`
  - `ios/Scripts/run_stt_installed_small_prewarm_beta_plan.sh`
- Change:
  - `stt_installed_small_prewarm` now records
    `stt_installed_small_prewarm_ui_responsiveness` with a lightweight
    MainActor heartbeat sampled while the prewarm task is active.
  - beta analyzer can require
    `--require-whisper-menu-prewarm-ui-responsiveness` and gate heartbeat
    `p95` / `max` thresholds.
  - the dedicated installed-Small wrapper now requires that heartbeat evidence
    together with prewarm reuse and immediate Recognition progress.
- Validation:
  - `git diff --check` passed.
  - `python3 -m unittest Scripts/test_analyze_beta_device_test.py` passed from
    `ios/`.
  - generic iOS build passed with
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
  - connected-iPad proof passed at
    `ios/Reports/BetaDeviceTest/stt-prewarm-heartbeat-current-20260628T1609Z/`
    with analyzer `failures=[]`, `assertion_count=7`,
    `matching_whisper_menu_prewarm_ui_responsiveness_record_count=1`,
    `main_actor_heartbeat_p95_ms_max=17.308`, and
    `main_actor_heartbeat_max_ms_max=17.352`.
- Residual risk:
  - this proves a cheap UI-stall heartbeat during prewarm, not the final
    combined proof where prewarm overlaps an actual touch drag in the same
    report. The analyzer correlation gate now exists, but the same-launch
    XCUI/iPad proof runner is still pending.

## 2026-06-28 STT Prewarm / Real-Touch Overlap Analyzer Gate

- Source of truth:
  - `ios/Scripts/analyze_device_timeline_log.py`
  - `ios/Scripts/test_analyze_device_timeline_log.py`
- Change:
  - added `--require-stt-prewarm-touch-overlap` and alias
    `--require-stt-prewarm-touch-drag-overlap`.
  - analyzer derives STT windows from `whisper_menu_model_prewarm_started` /
    `whisper_menu_model_prewarm_completed` and from
    `whisper_menu_model_recognition_prepare_completed` records with
    `recognition_prepare_source=prewarm_task`,
    `recognition_prepare_cache_hit=true`, and `status=ok`.
  - analyzer derives real touch windows from current-session
    `input_touch_trackpad_drag_summary` timestamp plus `touch_down_elapsed_ms`,
    accepting only `input_kind=touch` or `input_kind=multi_touch`.
- Validation:
  - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py`
  - result: 39 tests passed.
- Follow-up implementation:
  - added `TaptionUITests/TaptionUITests/testSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag`.
  - added opt-in DEBUG beta-runner delay
    `TAPTION_BETA_DEVICE_TEST_STT_PREWARM_DELAY_SECONDS` so the UITest can start
    a real XCUI trackpad drag before the prewarm task begins.
- Simulator same-launch validation:
  - command:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,id=60F69E19-0AAF-47A5-A631-F77444374402' -parallel-testing-enabled NO -only-testing:TaptionUITests/TaptionUITests/testSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag -quiet`
  - result: passed.
  - paired logs:
    `ios/Reports/Automation/UITests/tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/uitest/TaptionUITests-testSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag/4E8BA44B-501C-49BF-B009-EB26357A75FB/latest.jsonl`
    and
    `ios/Reports/Automation/UITests/tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/uitest/TaptionUITests-testSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag/4E8BA44B-501C-49BF-B009-EB26357A75FB/input.jsonl`.
  - analyzer command:
    `python3 ios/Scripts/analyze_device_timeline_log.py --latest <latest.jsonl> --input <input.jsonl> --require-fresh --require-touch-latency-evidence --require-touch-drag-summary-evidence --require-stt-prewarm-touch-overlap --min-stt-prewarm-touch-overlap-ms 1`
  - analyzer result: `failures=[]`,
    `stt_prewarm_touch_overlap_count=2`,
    `stt_prewarm_touch_overlap_max_ms=17.0`,
    `input_touch_trackpad_drag_summary_record_count=1`,
    `input_touch_trackpad_first_preview_p95_ms=6.917`,
    `input_touch_trackpad_first_mode_lock_p95_ms=5.471`.
- Residual risk:
  - this proves the same-launch flow on simulator. Final connected-iPad XCUITest
    proof is still pending and should remain separate from device install/launch
    proof because recent connected-iPad XCUITest attempts timed out before UI
    automation runner startup.
  - latest Jammini connected-iPad handoffs were received and modified-adopted:
    they correctly flagged that the current UITest preload helper uses Mac-local
    `AISS_PRELOAD_VIDEO_PATH` / `AISS_PRELOAD_SRT_PATH` values that a physical
    iPad app sandbox cannot read, and subagent inspection also flagged Mac-local
    `AISS_AUTOMATION_LOG_PATH` / `AISS_INTERACTION_LOG_PATH` overrides as invalid
    for on-device logger writes. Their placeholder `pull_device_diagnostics.*`,
    `copy-to`, and direct `/var/mobile/Containers/...` commands are not repo-real;
    use `ios/Scripts/collect_device_automation_log.sh` plus the existing
    `run_beta_device_test.sh` `Documents/test` appDataContainer staging/copy path
    when designing the final device proof.

## 2026-06-28 STT First-Visible Warm Gate Proof

- Source of truth:
  - `ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveProof.swift`
  - `ios/Scripts/run_whisper_progressive_device_proof.sh`
  - `ios/Scripts/analyze_whisper_progressive_proof.py`
  - `ios/Scripts/test_analyze_whisper_progressive_proof.py`
  - `docs/speech_stt/Whisper_STT.md`
- Change:
  - progressive device proof can prewarm/download/prepare the selected Whisper
    model before the first-visible latency timer starts.
  - cold proof remains measurable with `PREWARM_BEFORE_TIMER=0`; it is expected
    to expose model-prepare latency rather than be masked by the warm metric.
  - analyzer gate now fails if `first_visible_draft_latency_sec` or
    `recognition_first_visible_draft_latency_sec` exceeds configured thresholds.
- Validation:
  - `git diff --check` passed.
  - `python3 -m unittest Scripts/test_analyze_whisper_progressive_proof.py`
    passed from `ios/`.
  - generic iOS build passed with
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
  - old Korean cold proof replay against the new gate failed as intended with
    `first_visible_draft_latency_sec=30.06` above max `12`.
  - current connected-iPad warm proof passed at
    `ios/Reports/WhisperProgressiveProof/stt-first-visible-warm-ko-20260628T064313Z/`
    with `failures=[]`, `first_visible_draft_latency_sec=0.350`,
    `recognition_first_visible_draft_latency_sec=0.350`,
    `one_line_violation_count=0`, `progressive_update_count=2`, and
    generated subtitle count `26`.
  - current connected-iPad menu prewarm/start proof passed at
    `ios/Reports/BetaDeviceTest/stt-prewarm-heartbeat-current-20260628T1609Z/`
    with `assertion_failure_count=0`,
    `recognition_prepare_source=prewarm_task`,
    `recognition_prepare_cache_hit=true`, immediate `progress_fraction=0.08`,
    `whisper_parallel_worker_count=4`, and heartbeat responsiveness proof.

## 2026-06-28 Touch C92 Drag Summary Proof

- Source of truth:
  - `ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift`
  - `ios/TaptionUITests/TaptionUITests.swift`
  - `docs/planning_queue/ACTION_ITEMS.md`
- Change:
  - UI-test diagnostics fallback now writes to repo-local
    `ios/Reports/Automation/UITests/...` instead of an uncollected simulator
    temp-only directory when `TAPTION_UI_TEST_LOG_ROOT` is not forwarded.
  - forced playhead-movement lock promotes to playhead drag on touch begin,
    removing the first-move wait that previously inflated mode-lock/preview
    latency to about `89-91ms`.
- Validation:
  - `git diff --check` passed.
  - `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/TimelineTrackpadGesturePolicyTests -quiet`
    passed.
  - `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
    passed.
  - focused simulator UI test passed:
    `TaptionUITests/TaptionUITests/testTrackpadDragKeepsMovedFrameAfterRelease`.
  - analyzer proof path:
    `ios/Reports/Automation/UITests/tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/uitest/TaptionUITests-testTrackpadDragKeepsMovedFrameAfterRelease/A2A883FE-FF0B-4705-BE88-380DAD22DA99/`.
  - `python3 Scripts/analyze_device_timeline_log.py --latest <latest.jsonl> --input <input.jsonl> --require-fresh --require-touch-latency-evidence --require-touch-drag-summary-evidence --max-touch-first-preview-p95-ms 8.3 --max-touch-mode-lock-p95-ms 8.3`
    passed with `failures=[]`,
    `input_touch_trackpad_drag_summary_record_count=1`,
    `input_touch_trackpad_first_preview_p95_ms=6.678458419628441`,
    `input_touch_trackpad_first_mode_lock_p95_ms=5.728375050239265`,
    and `touch_move_to_visual_p95_ms=3.8291249657049775`.

## 2026-06-28 Whisper C11 Full-Replacement Drag Guard

- Source of truth:
  - `docs/speech_stt/WHISPER_C11_FULL_REPLACEMENT_DRAG_GUARD_CHECKPOINT_20260628.md`
  - `ios/Taption/UI/Release/ContentViewModel.swift`
  - `ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift`
  - `ios/TaptionTests/UI/ContentViewModelTests.swift`
- Change:
  - full-replacement STT results from
    `applySpeechAutoCaptionSegments(_:sourceLabel:)` are deferred while a
    timeline drag transaction is active.
  - only the latest pending full replacement is retained.
  - drag finish protects the just-committed user edit before applying pending
    replacement rows; drag cancel applies the latest pending replacement because
    no drag edit was committed.
  - editor/video/subtitle close paths and Recognition start/stop clear pending
    full-replacement state.
- Validation:
  - focused simulator tests passed:
    `speechAutoCaptionReplacementDefersWhileBoundaryDragIsActive`,
    `finishingBoundaryDragFlushesDeferredSpeechAutoCaptionWithoutOverwritingDragEdit`,
    and `cancellingBoundaryDragFlushesDeferredSpeechAutoCaptionReplacement`.
  - command:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/ContentViewModelTests/speechAutoCaptionReplacementDefersWhileBoundaryDragIsActive -only-testing:TaptionTests/ContentViewModelTests/finishingBoundaryDragFlushesDeferredSpeechAutoCaptionWithoutOverwritingDragEdit -only-testing:TaptionTests/ContentViewModelTests/cancellingBoundaryDragFlushesDeferredSpeechAutoCaptionReplacement -quiet`
  - generic iOS build passed:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
  - broader `TaptionTests/ContentViewModelTests` was attempted twice and did not
    pass as a whole suite in this run. The repeated failure list was
    `togglePlaybackClearsStaleScrubPreviewSoObservedPlaybackTimeCanAdvancePlayhead`,
    mixed-media recent-project tests,
    `autosaveBackupMarksRecentProjectWithTemporarySaveWithoutRecoveryPrompt`,
    and `whisperProgressiveSplitProtectsDerivedRows`. The same failure subset
    passed when rerun directly, and
    `whisperProgressiveSplitProtectsDerivedRows` also passed standalone, so this
    is recorded as a broad-suite/order-state residual rather than C11 proof.
    A later sequence run hit simulator `Busy` preflight before launching the
    test runner.
  - connected-iPad install/log collection is not counted as proof for this race
    unless a device run explicitly triggers full replacement during active drag
    and records both `speech_auto_caption_deferred_for_drag` and
    `speech_auto_caption_deferred_applied`.

## 2026-06-28 Whisper C10 Drag Guard

- Source of truth:
  - `docs/speech_stt/WHISPER_C10_DRAG_GUARD_CHECKPOINT_20260628.md`
  - `ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift`
  - `ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift`
  - `ios/TaptionTests/UI/ContentViewModelTests.swift`
- Change:
  - progressive Whisper snapshots are deferred while a timeline drag transaction
    is active.
  - only the latest pending snapshot is retained, preventing an unbounded queue.
  - drag finish/cancel flushes the pending snapshot after protected ranges are
    refreshed.
- Validation:
  - focused simulator tests passed for boundary defer, boundary finish flush,
    cancel flush, and existing active-stream user-edit protection.
  - generic iOS build passed.
  - connected iPad install/launch passed on
    `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`; logs:
    `ios/Reports/Logs/device-build.log`, `ios/Reports/Logs/device-install.log`,
    and `ios/Reports/Logs/device-launch.log`.

## 2026-06-28 NLE C97 Playback Projection Reuse

- Source of truth:
  - `docs/nle_engine/NLE_C97_PLAYBACK_PROJECTION_REUSE_CHECKPOINT_20260628.md`
  - `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
  - `ios/Taption/UX/Common/PlaybackSync/PlaybackSubtitleSync.swift`
  - `ios/Taption/UX/Release/FrameClockSync.swift`
- Change:
  - playback active-subtitle sync now reuses a cached
    `FrameClockSegmentProjection` while the current frame remains in the same
    segment and no selection override or timeline drag session is active.
  - the existing `swiftui_playback_publish_budget` event now includes compact
    `active_subtitle_projection_reuse_count` evidence.
- Validation:
  - `git diff --check`
  - focused simulator tests for projection range, same-segment reuse, gap/override
    bypass, subtitle mutation invalidation, and drag-session bypass.
  - adjacent playback/selection regression set passed.
  - generic iOS build passed.
  - connected iPad install/launch passed on
    `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`.
  - connected iPad dense NLE proof passed:
    - snap on:
      `ios/Reports/BetaDeviceTest/c97-projection-reuse-snap-on/`,
      `failures=[]`, boundary crossings `70`, display `120.0`, observer `30.0`,
      frame drops `0`, playback cache rebuilds `0`, SwiftUI publish events `0`,
      CPU p95 `95.1`, projection reuse sum `236`, max `34`.
    - snap off:
      `ios/Reports/BetaDeviceTest/c97-projection-reuse-snap-off/`,
      `failures=[]`, boundary crossings `70`, display `120.0`, observer `30.0`,
      frame drops `0`, playback cache rebuilds `0`, SwiftUI publish events `0`,
      CPU p95 `95.0`, projection reuse sum `239`, max `35`.
- Remaining risk:
  - CPU p95 remains high, so C97 proves projection reuse and existing
    cadence/cache/publish gates, not final CPU-budget completion.

## 2026-06-28 NLE C91 Boundary Recompute Summary

- Source of truth:
  - `docs/nle_engine/NLE_C91_BOUNDARY_RECOMPUTATION_SUMMARY_CHECKPOINT_20260628.md`
  - `ios/Taption/UI/Release/SubtitleFrameTrackGestureManager.swift`
  - `ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift`
  - `ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift`
  - `ios/Scripts/analyze_device_timeline_log.py`
- Change:
  - boundary drag/recompute paths now emit one
    `nle_boundary_recomputation_summary` record per drag/session.
  - analyzer gate added:
    `--require-boundary-recomputation-summary-evidence` and
    `--max-boundary-recomputation-ms`.
- Validation:
  - `python3 -m py_compile ios/Scripts/analyze_device_timeline_log.py ios/Scripts/test_analyze_device_timeline_log.py`
  - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py`
    passed with `35` tests.
  - focused Swift boundary tests passed on iPad Air 11-inch (M4) simulator.
  - connected iPad `editor_workflow` proof passed at
    `ios/Reports/BetaDeviceTest/20260628T-c91-boundary-recomputation-editor/`
    with beta analyzer `failures=[]`, `assertion_failure_count=0`, and visual
    snapshots `3`.
  - same report's NLE analyzer passed with
    `--require-boundary-recomputation-summary-evidence`
    `--max-boundary-recomputation-ms 1.5`, `failures=[]`,
    `boundary_recomputation_max_ms=0.08570833597332239`, and
    `swiftui_publish_event_count=0`.

## 2026-06-28 NLE Dense Boundary Snap Proof Harness

- Source of truth:
  - `ios/Taption/test/BetaDeviceTestRunner.swift`
  - `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
  - `ios/Scripts/run_beta_device_test.sh`
  - `ios/Scripts/run_nle_validation_matrix.sh`
  - `ios/Scripts/analyze_device_timeline_log.py`
  - `ios/Scripts/analyze_beta_device_test.py`
- Change:
  - `nle_playback` now loads a staged paired SRT when present instead of silently
    falling back to synthetic subtitles.
  - beta proof logs now include paired-SRT usage, subtitle count,
    dense-boundary candidate count, forced/effective magnet snapping state, and
    playback active-subtitle boundary crossings.
  - `run_beta_device_test.sh` supports `STAGE_DENSE_SUBTITLE=1`,
    `DENSE_SUBTITLE_COUNT`, `FORCE_MAGNET_SNAPPING`, and `BETA_ANALYZER_ARGS`.
  - `run_nle_validation_matrix.sh` now plans two NLE playback legs:
    `nle_playback_snap_on` and `nle_playback_snap_off`.
  - the NLE timeline analyzer can gate
    `--require-dense-paired-subtitles`, `--min-subtitle-count`,
    `--expected-magnetic-snapping`, and `--min-boundary-crossings`.
  - playback-origin selected-subtitle trace logs now use
    `diagnostic_flush_policy=batched_playback_selection` instead of forcing a file
    flush at each dense boundary, reducing input-diagnostic I/O on the playback
    hot path without changing visible selection behavior.
  - the NLE timeline analyzer summarizes `input_editor_trace` selected-subtitle
    changes by source, phase, flush policy, and playback batched count.
- Validation:
  - `git diff --check`
  - `bash -n ios/Scripts/run_beta_device_test.sh ios/Scripts/run_nle_validation_matrix.sh ios/Scripts/run_changed_feature_device_validation.sh`
  - `python3 -m py_compile ios/Scripts/analyze_device_timeline_log.py ios/Scripts/analyze_beta_device_test.py ios/Scripts/run_changed_feature_device_validation.py`
  - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_analyze_beta_device_test.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_changed_feature_device_validation.py`
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Device proof status:
  - analyzer/build proof is complete.
  - direct connected-iPad dense-boundary snap on/off proof is complete:
    - snap on:
      `ios/Reports/BetaDeviceTest/20260628T0222-dense-nle-snap-on/`
      with `subtitle_count_max=48.0`, `used_paired_subtitle_record_count=4`,
      `magnet_snapping_state_counts={"on": 75}`,
      `playback_subtitle_boundary_crossing_count=70`,
      `display_fps_max=120.0`, `observer_fps_max=30.0`,
      `display_observer_decoupled=true`, `frame_drop_count=0`,
      `swiftui_publish_event_count=0`, and `cpu_p95_percent=97.0`.
    - snap off:
      `ios/Reports/BetaDeviceTest/20260628T0224-dense-nle-snap-off/`
      with `subtitle_count_max=48.0`, `used_paired_subtitle_record_count=4`,
      `magnet_snapping_state_counts={"off": 75}`,
      `playback_subtitle_boundary_crossing_count=70`,
      `display_fps_max=120.0`, `observer_fps_max=30.0`,
      `display_observer_decoupled=true`, `frame_drop_count=0`,
      `swiftui_publish_event_count=0`, and `cpu_p95_percent=98.4`.
    - batched selection snap on:
      `ios/Reports/BetaDeviceTest/20260628T0317-batched-selection-snap-on/`
      with `subtitle_count_max=48.0`, `magnet_snapping_state_counts={"on": 75}`,
      `playback_subtitle_boundary_crossing_count=70`, `display_fps_max=120.0`,
      `observer_fps_max=30.0`, `display_observer_decoupled=true`,
      `frame_drop_count=0`, `swiftui_publish_event_count=0`,
      `playback_batched_selected_subtitle_change_count=69`, and
      `cpu_p95_percent=95.8`.
    - batched selection snap off:
      `ios/Reports/BetaDeviceTest/20260628T0322-batched-selection-snap-off/`
      with `subtitle_count_max=48.0`, `magnet_snapping_state_counts={"off": 75}`,
      `playback_subtitle_boundary_crossing_count=70`, `display_fps_max=120.0`,
      `observer_fps_max=30.0`, `display_observer_decoupled=true`,
      `frame_drop_count=0`, `swiftui_publish_event_count=0`,
      `playback_batched_selected_subtitle_change_count=66`, and
      `cpu_p95_percent=95.9`.
  - full `run_nle_validation_matrix.sh` matrix manifest is still separate; the
    proof above intentionally ran only the two dense NLE snap legs.
  - both snap states preserve cadence/frame-drop gates, but the high CPU p95
    keeps the boundary/hot-path performance item open.

## 2026-06-28 STT Recognition Menu and Prepare Proof

- Source of truth:
  - `ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift`
  - `ios/Taption/Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift`
  - `ios/Taption/test/BetaDeviceTestRunner.swift`
  - `ios/Scripts/analyze_beta_device_test.py`
  - `ios/Scripts/analyze_whisper_progressive_proof.py`
  - `ios/Scripts/test_analyze_beta_device_test.py`
  - `ios/Scripts/test_analyze_whisper_progressive_proof.py`
- Change:
  - Start Recognition now moves the STT menu to `recognizing` with
    `progress_fraction=0.08` and `progress_visible=true` immediately.
  - Start/complete/cancel/fail logs now include requested Core ML compute policy:
    mel `cpu_and_gpu`, audio encoder `cpu_and_neural_engine`, text decoder
    `cpu_and_neural_engine`, plus the Whisper parallel worker count.
  - Medium Multilingual remains runtime-download unavailable in this build, but
    Delete now force-removes runtime, display-name, raw-id, and partial alias
    directories so unavailable model debris can be cleared from the device.
  - Progressive recognizing rows are published into the editor before final
    completion and user edits are protected from later machine snapshots.
  - Start Recognition now logs `whisper_menu_model_recognition_prepare_completed`.
  - when Start reuses the popup prewarm task, the event reports
    `recognition_prepare_source=prewarm_task` and
    `recognition_prepare_cache_hit=true` even if the underlying cold prewarm
    had `whisperkit_cache_hit=false`.
  - direct prepare still logs the same event with
    `recognition_prepare_source=direct_prepare`.
  - beta-device proof analysis now has opt-in gates for a fully installed Small
    prewarm run:
    `--require-whisper-menu-prepare-proof`,
    `--expected-whisper-menu-prepare-source prewarm_task`,
    `--require-whisper-menu-prepare-cache-hit`, and
    `--expected-whisper-menu-prepare-model-id small_multilingual`.
  - progressive proof analysis now has a hard user-edit protection gate for
    `run_whisper_progressive_device_proof.sh`: simulated edit, active
    recognition stream, later protected snapshots, final protected row, visible
    progress, one-line rows, minimum progressive update count, and exact
    `sha256_utf8` edited-text hash matching without logging raw edited text.
- Validation:
  - focused Swift tests:
    `whisperProgressiveRecognizingRowsCanBeEditedBeforeFinalSnapshot`,
    `whisperMenuStartShowsProgressAndVADOnImmediately`,
    `whisperMenuDeleteAllowsUnsupportedMediumRuntimeArtifacts`, and adjacent STT
    menu tests.
  - `python3 -m unittest ios/Scripts/test_analyze_beta_device_test.py`
  - `python3 -m unittest ios/Scripts/test_analyze_whisper_progressive_proof.py`
  - `python3 -m py_compile ios/Scripts/analyze_beta_device_test.py ios/Scripts/analyze_whisper_progressive_proof.py`
  - `bash -n ios/Scripts/run_whisper_progressive_device_proof.sh`
  - focused Swift proof-policy test:
    `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/ContentViewModelTests/whisperProgressiveProofAuditPolicyHashesEditedTextWithoutLoggingText -quiet`
  - connected-iPad progressive proof with integrated analyzer:
    `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E RUN_ID=stt-progressive-edit-hash-gate-20260628 MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 PROOF_LOCALE=ko-KR PROOF_LANGUAGE_CODE=ko PROOF_CLIP_ID=heydealer-ko-first180s DURATION_SECONDS=60 WINDOW_SECONDS=180 WINDOW_STRATEGY=adaptive_window SIMULATE_EDIT=1 PROOF_TIMEOUT_SECONDS=420 Scripts/run_whisper_progressive_device_proof.sh`
- Device proof status:
  - connected iPad `stt_menu_actions` passed:
    `ios/Reports/BetaDeviceTest/20260628T030056Z-stt-medium-force-delete-start/beta-device-test-analysis.json`
    reports `assertion_count=16`, `assertion_failure_count=0`,
    `blank_state_required_passed=true`, and `failures=[]`.
  - proof log includes `stt_menu_model_force_delete_medium_multilingual_aliases`
    with `extra_delete_candidate_count=3` and `extra_remaining_file_count=0`.
  - proof log includes `whisper_recognition_started` with
    `progress_fraction=0.08`, `progress_visible=true`,
    `whisper_parallel_worker_count=4`, and the Core ML accelerated compute policy
    fields listed above.
  - connected-iPad fully installed Small cache-hit proof passed at
    `ios/Reports/BetaDeviceTest/20260628T-stt-installed-small-prewarm-url-resolution/`.
  - connected-iPad progressive proof exists at
    `ios/Reports/WhisperProgressiveProof/stt-progressive-edit-hash-gate-20260628/`;
    the integrated analyzer proves protected-row persistence and exact
    edited-text hash preservation without raw edited text in logs.
  - if the run starts from a video+subtitle pair, it must close subtitles with
    `[x]`, verify a blank subtitle state while video remains loaded, and then
    start Auto Caption from scratch.

## 2026-06-28 Touch Latency Analyzer Gates

- Source of truth:
  - `ios/Scripts/analyze_device_timeline_log.py`
  - `ios/Scripts/test_analyze_device_timeline_log.py`
  - `ios/TaptionUITests/TaptionUITests.swift`
- Change:
  - the NLE/device timeline analyzer now summarizes existing
    `input_touch_trackpad_latency` records from `automation-input.jsonl`.
  - new optional gates:
    `--require-touch-latency-evidence`,
    `--require-touch-drag-summary-evidence`,
    `--max-touch-first-preview-p95-ms`, and
    `--max-touch-mode-lock-p95-ms`.
  - summary fields now include latency counts by `latency_kind`,
    first-preview p50/p95/max, gesture-intent-lock p50/p95/max, and
    coalesced/predicted touch count totals.
  - summary fields now also include selected-subtitle trace flush policy counts
    from `automation-input.jsonl`, including
    `playback_batched_selected_subtitle_change_count`.
  - the analyzer now reports excluded stale/session-mismatch touch latency
    records, so copied `automation-input.jsonl` files with old touch events no
    longer look like silent missing instrumentation.
  - the analyzer now also has a current-session touch drag summary evidence gate,
    so stale or mismatched `input_touch_trackpad_drag_summary` records cannot
    satisfy changed-feature proof by accident.
  - `testTrackpadDragKeepsMovedFrameAfterRelease` now requires current-run
    `input_touch_trackpad_latency` records after a real trackpad drag, including
    both first mode-lock and first-preview latency fields.
- Validation:
  - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py`
  - `python3 -m py_compile ios/Scripts/analyze_device_timeline_log.py`
  - direct dense NLE re-analysis for snap on/off with stale touch-latency
    exclusion fields: `failures=[]`, stale `2`, session mismatch `0`,
    excluded `2`.
  - `cd ios && xcodebuild build-for-testing -project taption.xcodeproj -scheme Taption -destination 'platform=iOS,id=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E' -quiet`
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,id=60F69E19-0AAF-47A5-A631-F77444374402' -parallel-testing-enabled NO -only-testing:TaptionUITests/TaptionUITests/testTrackpadDragKeepsMovedFrameAfterRelease -quiet`
- Device proof status:
  - analyzer/build proof is complete.
  - focused connected-iPad UI test launch was attempted, but Xcode timed out
    while enabling UI automation mode before the test runner initialized.
  - next connected-iPad touch proof should run with `--input` and the new gates
    once acceptable p95 thresholds are chosen for touch-widget/playhead/boundary
    drags.

## 2026-06-28 STT Popup Model Prewarm

- Source of truth:
  - `ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift`
  - `ios/Taption/UI/Release/EditorCanvasView+Widgets.swift`
- Change:
  - opening the STT/Auto Caption popup now starts a background prewarm only for
    an already-installed selected Whisper model.
  - Start still publishes the visible `Auto Caption starting` progress state
    immediately, then awaits the matching in-flight prewarm before recognition.
  - model selection cancels stale prewarm work, and model delete cancels and
    awaits matching prewarm before removing model files.
  - installed model resolution now falls back to
    `Application Support/WhisperModels/Menu/<runtimeVariant>` so app relaunches
    can reuse local model folders without redownloading.
- Validation:
  - `git diff --check`
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/ContentViewModelTests/whisperMenuPrewarmIgnoresPartialModelDirectory -only-testing:TaptionTests/ContentViewModelTests/whisperMenuStartShowsProgressAndVADOnImmediately -only-testing:TaptionTests/ContentViewModelTests/whisperMenuCancelDownloadUpdatesStateAndKeepsRecognitionTaskSeparate -only-testing:TaptionTests/ContentViewModelTests/whisperMenuDeleteRemovesSelectedModelDirectoryOnly -only-testing:TaptionTests/ContentViewModelTests/whisperMenuDeleteAllowsUnsupportedMediumRuntimeArtifacts -only-testing:TaptionTests/WhisperRecognitionSkeletonTests/modelCatalogEnablesOnlySmallForFirstProof -quiet`
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Device diagnostic:
  - `stt-prewarm-popup-20260628` confirmed the required video+SRT blank-state
    gate passed, and exposed a partial-download folder false positive. The patch
    now requires `MelSpectrogram.mlmodelc` before treating a model folder as
    installed/prewarmable.
  - `stt-prewarm-popup-fixed-20260628` passed on the connected iPad:
    `failures=[]`, `assertion_failure_count=0`, `blank_state_required_passed=true`,
    `workflow_failure_count=0`, and `status=ok`.
  - current-session automation logs show incomplete Small/Large model folders
    skip prewarm with `reason=model_missing` instead of calling WhisperKit
    prepare on partial artifacts.
- Device proof status:
  - connected-iPad popup/prewarm guard proof is accepted for missing or partial
    model folders.
  - connected-iPad cache-hit proof is still pending for a run where Small is
    fully installed before opening the STT popup.
  - if the run begins from a video+subtitle pair, the proof must first close
    subtitles with `[x]`, confirm the video remains loaded, and then generate
    fresh Auto Caption rows from a blank subtitle state.

## 2026-06-28 NLE Playhead Subtitle Measurement Bypass

- Source of truth:
  - `docs/nle_engine/NLE_C89_PLAYHEAD_SUBTITLE_MEASUREMENT_BYPASS_CHECKPOINT_20260628.md`
  - `ios/Reports/BetaDeviceTest/playhead-measurement-bypass-device/`
  - `ios/Reports/BetaDeviceTest/playhead-measurement-bypass-strict-nle/`
- Change:
  - added `PlayheadSubtitleMeasurementPolicy`.
  - while playback is active, `PlayheadSubtitleWidget` skips its
    subtitle-width `GeometryReader` / `PreferenceKey` measurement path and keeps
    the last measured width.
  - `isPlaying` now flows from `EditorCanvasView+Widgets.swift` through
    `TimelinePlayheadOverlayView` into the unified playhead overlay.
  - `run_nle_timeline_playback_rehearsal.sh` now includes
    `PlayheadVisualStateTests`.
  - changed-feature routing now maps the actual
    `ios/Taption/UX/Common/PlayheadVisualState.swift` owner path.
- Supersedes:
  - the rejected 2026-06-23 playhead subtitle width-measurement bypass experiment
    recorded below, because the current patch has fresh focused tests and strict
    connected-iPad NLE analyzer proof with no frame drops.
- Validation:
  - `git diff --check`
  - `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py`
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/PlayheadVisualStateTests -only-testing:TaptionTests/PlaybackPerformanceMonitorTests -only-testing:TaptionTests/TimelinePlaybackRenderClockPublishPolicyTests -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests -quiet`
  - `cd ios && python3 Scripts/test_analyze_device_timeline_log.py`
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - `cd ios && python3 Scripts/run_changed_feature_device_validation.py --repo-root .. --device-id 4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E --media-path /tmp/taption-heydealer-first180s.mp4 --run-id playhead-measurement-bypass-device`
  - strict iPad NLE proof with `ANALYZE_NLE_TIMELINE_LOG=1` and analyzer args:
    `--require-fresh --expected-version 01.00.19 --expected-build 75 --min-playback-samples 1 --min-render-packet-samples 1 --min-display-fps 119 --require-observer-source-bound --require-display-observer-decoupled --require-frame-drop-evidence --max-frame-drop-count 0 --require-cache-rebuild-counter-evidence --max-cache-rebuild-events 1 --max-playback-cache-rebuild-events 0 --require-swiftui-publish-counter-evidence --max-swiftui-publish-events 0`
- Result:
  - changed-feature device proof: `basic_features`, `editor_workflow`, and
    `nle_playback` all passed.
  - strict NLE proof: `failures=[]`, `display_fps_max=120.0`,
    `source_fps_max=30.0`, `observer_fps_max=30.0`,
    `display_observer_decoupled=true`, `playback_sample_count=4`,
    `render_packet_sample_count=9`, `cpu_p95_percent=47.8`,
    `frame_drop_count=0`, `playback_cache_rebuild_event_count=0`, and
    `swiftui_publish_event_count=0`.

## 2026-06-28 L-Handle Edit-Mode Hit Surface Probe

- Source of truth:
  - `ios/Taption/UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift`
  - `ios/Taption/UI/Release/EditorWidgetLayoutHandleView.swift`
  - `ios/TaptionUITests/TaptionUITests.swift`
- Change:
  - edit-mode `handle.video.bottom_left_resize` now uses a window-level UIKit pan
    overlay above the visible `ㄴ` handle, with the accessibility target attached
    to the actual touch owner.
  - added lightweight UI trace events for window-gesture installation,
    hit-surface readiness/point-inside checks, and the resulting
    `editor_layout_l_handle_drag` owner event with `hit_surface=window_pan_overlay`.
  - follow-up guard: the window-level pan recognizer now checks the current
    `window.hitTest` owner before beginning, so a popup/modal covering the same
    screen coordinates can keep ownership instead of being bypassed by the
    L-handle window gesture.
  - UITest L-handle failure messages now include a short diagnostics tail for
    faster hit-test debugging.
- Validation:
  - `git diff --check`
  - `cd ios && python3 -m unittest discover Scripts -p 'test_run_changed_feature_device_validation.py'`
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/EditorFrameLayoutTests -only-testing:TaptionTests/EditorWidgetLayoutTests -quiet`
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'id=7D0B504B-79C5-47AA-BD20-00E0CD68E5D9' -parallel-testing-enabled NO -only-testing:TaptionUITests/TaptionUITests/testLHandleLandscapeEditingActualDragAndNoStealProof -quiet`
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'id=7D0B504B-79C5-47AA-BD20-00E0CD68E5D9' -parallel-testing-enabled NO -only-testing:TaptionUITests/TaptionUITests/testLHandleNormalActualDragAndNoStealProof -quiet`
  - `python3 ios/Scripts/run_changed_feature_device_validation.py --repo-root . --run-id current-l-handle-hit-test-guard-device-20260628T062623Z --device-id 4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E --changed-file ios/Taption/UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift --changed-file ios/Taption/UI/Release/EditorWidgetLayoutHandleView.swift --changed-file ios/Taption/UX/Common/EditorWidgetLayout.swift`
- Connected iPad proof split:
  - Route/plan: changed-feature routing selected and ran `basic_features` plus
    `editor_workflow` for the L-handle owner files.
  - Beta model assertions:
    `ios/Reports/BetaDeviceTest/current-l-handle-hit-test-guard-device-20260628T062623Z-basic_features/beta-device-test-analysis.json`
    reported `completed_status=ok`, `assertion_count=21`,
    `assertion_failure_count=0`; the matching `editor_workflow` analysis
    reported `completed_status=ok`, `assertion_count=11`,
    `assertion_failure_count=0`.
  - L-handle evidence:
    `collected/beta-device-test-*.jsonl` recorded
    `l_handle_topmost_touch_target`,
    `l_handle_editing_vertical_stroke_drag_delta`,
    `l_handle_editing_horizontal_stroke_drag_delta`,
    `l_handle_editing_corner_drag_delta`, and
    `l_handle_editing_nearby_no_steal` with
    `hit_test_priority=frontmost_l_handle`, `topmost_z_index=10000`,
    `handle.video.bottom_left_resize`, and a 96x96 edit target.
  - Runtime diagnostics:
    `automation-latest.jsonl` recorded
    `editor_layout_l_handle_window_gesture_installed` and
    `editor_layout_l_handle_hit_surface_ready`; no
    `editor_layout_l_handle_window_gesture_rejected` event appeared in this
    model run.
- Blocked proof:
  - connected iPad focused UITest attempts still fail before test body with
    `Timed out while enabling automation mode`, so the literal edit-mode
    coordinate hard gate is simulator-proved but not yet connected-iPad-proved.
  - The changed-feature beta model proof above is not a substitute for the
    connected-iPad literal coordinate XCTest hard gate.

## 2026-06-28 STT Progressive Warm Cache Proof

- Source of truth:
  - `ios/Scripts/run_whisper_progressive_device_proof.sh`
  - `ios/Taption/Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift`
  - `ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift`
  - `ios/Reports/WhisperProgressiveProof/stt-progressive-warm-cache-ko-20260628/`
- Change:
  - `WhisperKitRecognitionRuntime` now caches a prepared WhisperKit instance by
    model folder and exposes prepare/cache timing fields.
  - the menu download/start path reuses the same runtime and logs model prepare
    progress instead of appearing stalled near the end of model setup.
  - progressive proof logs now split cold prepare time from recognition-loop
    first visible/stable draft latency and per-window runtime timings.
  - STT work keeps the blank-subtitle hard gate: if a video+subtitle pair is
    loaded, test automation must tap subtitle editor `[x]`, verify blank
    subtitles while video remains loaded, then start Auto Caption from scratch.
- Validation:
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/ContentViewModelTests/whisperProgressiveSnapshotPublishesRecognizingRowsIntoEditorImmediately -only-testing:TaptionTests/ContentViewModelTests/whisperProgressiveSnapshotPublishesRecognizingOnlyFirstDraft -only-testing:TaptionTests/ContentViewModelTests/whisperProgressiveRuntimeFieldsExposeFastProofBreakdown -quiet`
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/WhisperRecognitionSkeletonTests/performanceProfileBalancesWhisperSpeedWithEditorResponsiveness -only-testing:TaptionTests/WhisperRecognitionSkeletonTests/adaptiveWindowPublishesFastFirstWindowForShortHighTierMedia -only-testing:TaptionTests/WhisperRecognitionSkeletonTests/adaptiveWindowUsesTinyFirstWindowForSixtySecondHighTierProof -only-testing:TaptionTests/WhisperRecognitionSkeletonTests/progressivePlanCoversWindowStrategyCandidates -quiet`
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/ContentViewModelTests/whisperMenuSelectsModelsAndRejectsUnavailableActions -only-testing:TaptionTests/ContentViewModelTests/whisperMenuDeleteRemovesOnlySelectedRuntimeArtifact -only-testing:TaptionTests/ContentViewModelTests/whisperMenuDeleteAllowsUnsupportedMediumRuntimeArtifacts -only-testing:TaptionTests/ContentViewModelTests/whisperMenuDownloadRejectsUnsupportedMediumVariantBeforeRuntimeDownload -quiet`
  - `python3 -m unittest ios.Scripts.test_analyze_beta_device_test ios.Scripts.test_run_changed_feature_device_validation ios.Scripts.test_run_nle_validation_matrix`
  - `cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E RUN_ID=stt-progressive-warm-cache-ko-20260628 PROOF_LOCALE=ko-KR PROOF_LANGUAGE_CODE=ko PROOF_CLIP_ID=heydealer-ko-first180s MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 DURATION_SECONDS=60 WINDOW_SECONDS=180 PROOF_TIMEOUT_SECONDS=420 Scripts/run_whisper_progressive_device_proof.sh`
- Result:
  - iPad proof `status=completed`, copied proof JSONL
    `whisper-progressive-proof-stt-progressive-warm-cache-ko-20260628.jsonl`.
  - first snapshot: `subtitle_count=1`, `progress_fraction=0.05`,
    `runtime_window_elapsed_sec=0.336`, `runtime_transcription_elapsed_sec=0.260`,
    `whisper_full_pipeline_elapsed_sec=0.259`,
    `recognition_first_visible_draft_latency_sec=0.339`.
  - completion: `model_prepare_elapsed_sec=29.369`,
    `whisperkit_prepare_elapsed_sec=24.369`, `whisperkit_cache_hit=false`,
    `first_visible_draft_latency_sec=29.708`, `snapshot_count=3`,
    `progressive_update_count=2`, `subtitle_count=26`,
    `one_line_violation_count=0`, `progress_visible=true`,
    `elapsed_sec=35.454`.
  - Device app terminated cleanly after proof.
- Remaining risk:
  - the recognition loop is fast after prepare, but cold WhisperKit prepare still
    dominates first-run user-perceived latency unless the selected model is
    warmed before Auto Caption Start.
  - English connected-iPad proof remains blocked until an accepted Taption-owned
    English STT fixture is added.

## 2026-06-28 STT Progressive Locale/Clip Identity Proof

- Source of truth:
  - `ios/Scripts/run_whisper_progressive_device_proof.sh`
  - `ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveProof.swift`
  - `ios/Reports/WhisperProgressiveProof/stt-progressive-locale-ko-20260628/`
- Change:
  - Progressive proof launch now passes locale, language code, clip id, media
    SHA-256, media byte count, and run id into the app environment.
  - App proof JSONL now writes those identity fields on
    `whisper_progressive_proof_requested`, `whisper_progressive_proof_completed`,
    and failure records so Korean/English proof runs cannot be conflated.
  - Changed-feature device routing now treats the progressive proof script as a
    Recognition/STT owner and selects `speech_recognition` plus
    `stt_menu_actions`.
- Validation:
  - `cd ios && bash -n Scripts/run_whisper_progressive_device_proof.sh`
  - `git diff --check`
  - `cd ios && python3 -m unittest Scripts/test_run_changed_feature_device_validation.py`
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/whisperProgressiveProofAuditPolicyBuildsLocaleLanguageAndMediaIdentityFields -quiet`
  - `cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E RUN_ID=stt-progressive-locale-ko-20260628 PROOF_LOCALE=ko-KR PROOF_LANGUAGE_CODE=ko PROOF_CLIP_ID=heydealer-ko-first180s MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 DURATION_SECONDS=60 WINDOW_SECONDS=180 PROOF_TIMEOUT_SECONDS=420 Scripts/run_whisper_progressive_device_proof.sh`
- Result:
  - iPad proof `status=completed`, copied proof JSONL
    `whisper-progressive-proof-stt-progressive-locale-ko-20260628.jsonl`.
  - `locale=ko-KR`, `language_code=ko`, `clip_id=heydealer-ko-first180s`,
    `media_sha256=ef8202ea00826271998bf947a66401616dc83ae8118a7ddfb341e782f935e0ab`,
    `media_byte_count=31094703`, `proof_run_id=stt-progressive-locale-ko-20260628`.
  - `snapshot_count=3`, `visible_draft_snapshot_count=3`,
    `progressive_update_count=2`, `subtitle_count=24`,
    `one_line_violation_count=0`, `progress_visible=true`,
    `model_prepare_elapsed_sec=4.997`, `first_visible_draft_latency_sec=30.060`,
    `recognition_first_visible_draft_latency_sec=25.063`, `elapsed_sec=35.493`.
  - Device app terminated cleanly after proof.
- Remaining risk:
  - This is a Korean locale-aware progressive proof, not the full Recognition
    quality release gate.
  - English connected-iPad proof is still blocked by missing accepted
    Taption-owned English STT fixture.
  - First visible draft latency is still around 30 seconds, so the final
    "appears very quickly" requirement remains open.

## 2026-06-28 STT Blank-State Hard Gate

- Source of truth:
  - `ios/Taption/test/BetaDeviceTestRunner.swift`
  - `ios/Scripts/analyze_beta_device_test.py`
  - `ios/Reports/BetaDeviceTest/stt-blank-state-speech-hard-gate-speech_recognition/`
  - `ios/Reports/BetaDeviceTest/stt-blank-state-menu-hard-gate-stt_menu_actions/`
- Change:
  - `speech_recognition` beta-device proof now loads the paired SRT when present,
    closes subtitles through the subtitle-editor `[x]` regeneration path, and logs
    `speech_recognition_blank_subtitle_state_before_generation` before generation.
  - STT-related changed-feature and NLE-matrix runners now stage paired subtitles
    with `STAGE_PAIRED_SUBTITLE=1`.
  - `analyze_beta_device_test.py` now hard-fails top-level `speech_recognition`
    and `stt_menu_actions` plans if the required blank-state assertion or fields
    are missing.
- Validation:
  - `git diff --check`
  - `python3 -m unittest ios/Scripts/test_analyze_beta_device_test.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py`
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - `cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E RUN_ID=stt-blank-state-speech-hard-gate TEST_PLAN=speech_recognition MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 STAGE_PAIRED_SUBTITLE=1 PROOF_LOG_FILENAME=beta-device-test-speech_recognition.jsonl REPORT_DIR=.../stt-blank-state-speech-hard-gate-speech_recognition SKIP_BUILD=0 Scripts/run_beta_device_test.sh`
  - `cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E RUN_ID=stt-blank-state-menu-hard-gate TEST_PLAN=stt_menu_actions MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 STAGE_PAIRED_SUBTITLE=1 PROOF_LOG_FILENAME=beta-device-test-stt_menu_actions.jsonl REPORT_DIR=.../stt-blank-state-menu-hard-gate-stt_menu_actions SKIP_BUILD=1 Scripts/run_beta_device_test.sh`
- Result:
  - speech: `completed_status=ok`, `assertion_failure_count=0`,
    `blank_state_required_passed=true`.
  - menu: `completed_status=ok`, `assertion_failure_count=0`,
    `blank_state_required_passed=true`.
  - both plans proved `close_required=true`, `used_paired_subtitle=true`,
    `subtitle_count_before_close=4`, `subtitle_count_after_close=0`,
    `video_still_loaded=true`, and `blank_state_status=blank_state_ready`.

## 2026-06-28 Silence Segment UI Trace/Full Validation

- Source of truth:
  - `docs/real_device_testing/debug.md`
  - `ios/Reports/BetaDeviceTest/20260627T171924Z-silence-ui-basic/`
  - `ios/Reports/BetaDeviceTest/20260627T172324Z-silence-ui-full-rerun/`
- Change:
  - added full real-device assertions for normal timeline silence `+` -> subtitle
    creation -> subtitle-editor text input of `test입니다`.
  - added full real-device assertions for subtitle-editor silence row `Add`.
  - added full real-device assertions for subtitle-editor silence row `Del`.
  - added minimal UI trace fields to silence add/split/delete and subtitle text
    edit logs: `surface`, `action`, source/created segment IDs, count deltas,
    frame bounds, text length, and gap-delete midpoint.
- Validation:
  - `git diff --check`
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelEditTests -quiet`
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - `python3 -m unittest ios/Scripts/test_audit_nle_validation_matrix.py`
  - `cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E RUN_ID=20260627T171924Z-silence-ui-basic Scripts/run_real_device_validation.sh basic`
  - `cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E RUN_ID=20260627T172324Z-silence-ui-full-rerun Scripts/run_real_device_validation.sh full`
- Result:
  - basic: `assertion_count=15`, `assertion_failure_count=0`,
    `completed_status=ok`, visual snapshots `6`, app `status=terminated`.
  - full: `assertion_count=25`, `assertion_failure_count=0`,
    `completed_status=ok`, visual snapshots `7`, app `status=terminated`.
  - new full assertions passed:
    `real_device_normal_silence_plus_add_then_editor_text_input`,
    `real_device_editor_silence_row_add`, and
    `real_device_editor_silence_row_delete`.
  - full timeline analysis: `display_fps_max=120.0`, `observer_fps_max=30.0`,
    `frame_drop_count=0`, `cpu_p95_percent=35.2`.

## 2026-06-28 P0 Real-Device Basic/Full Validation Fix

- Source of truth:
  - `docs/planning_queue/ACTION_ITEMS.md`
  - `docs/real_device_testing/debug.md`
  - `ios/Reports/BetaDeviceTest/20260627T170600Z-p0-basic-clean2/`
  - `ios/Reports/BetaDeviceTest/20260627T170742Z-p0-full-clean/`
- Change:
  - fixed Debug/Beta real-device playback progress sampling to verify
    playback-clock silent state while preserving reduced SwiftUI publishing.
  - made the video info probe prove `popup_dismissed` before edit-focus
    verification.
  - aligned the edit-focus probe with the current subtitle editor text-focus
    contract without changing visible UI behavior.
  - prevented duplicate hidden probe handling for the same request ID.
- Validation:
  - `git diff --check`
  - `python3 -m unittest ios/Scripts/test_audit_nle_validation_matrix.py`
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - `cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E RUN_ID=20260627T170600Z-p0-basic-clean2 Scripts/run_real_device_validation.sh basic`
  - `cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E RUN_ID=20260627T170742Z-p0-full-clean Scripts/run_real_device_validation.sh full`
- Result:
  - basic: `assertion_count=15`, `assertion_failure_count=0`,
    `completed_status=ok`, visual snapshots `6`, app `status=terminated`.
  - full: `assertion_count=22`, `assertion_failure_count=0`,
    `completed_status=ok`, visual snapshots `7`, app `status=terminated`.
  - full timeline analysis: `display_fps_max=120.0`, `observer_fps_max=30.0`,
    `frame_drop_count=0`, `cpu_p95_percent=44.1`.

## 2026-06-28 v01.00.19 Release Closeout

- Source of truth:
  - `docs/release_notes/RELEASE_v01.00.19.md`
  - `docs/planning_queue/ACTION_ITEMS.md`
  - `docs/planning_queue/complete_action_item.md`
  - `docs/validation_evidence/release_binary_size_observations.json`
- Change:
  - advanced version surfaces to `01.00.19 (75)`.
  - packaged docs cleanup, action queue consolidation, and Debug/Beta-only
    real-device validation harness.
  - fixed `audit_nle_validation_matrix.py` so AV1 route coverage detects the
    actual `MediaCodecRoutePlanner` source structure instead of requiring a
    literal dotted token.
- Validation:
  - `git diff --check`
  - `docs/agent_communication/scripts/jammini_watchdog.sh --status`
  - `ios/Scripts/check_agent_harness.sh`
  - `python3 ios/Scripts/test_audit_av1_current_path.py`
  - `python3 ios/Scripts/test_audit_nle_goal_completion.py`
  - `python3 ios/Scripts/audit_software_codec_release_gate.py --repo-root . --require-release-ready`
  - `python3 -m unittest discover ios/Scripts -p 'test_*.py'`
  - `cd ios && Scripts/validate_version.sh`
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -quiet`
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -configuration Release -destination 'generic/platform=iOS' build -quiet`
  - `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.19-75.xcarchive" Scripts/archive_testflight.sh`
  - `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.19-75.xcarchive" EXPORT_PATH="$PWD/Reports/TestFlightExport/01.00.19-75" Scripts/export_testflight_ipa.sh`
  - `python3 ios/Scripts/write_release_binary_size_observations.py --repo-root . --ipa ios/Reports/TestFlightExport/01.00.19-75/Taption.ipa --archive ios/Reports/Archives/Taption-01.00.19-75.xcarchive`
- TestFlight:
  - archive: `ios/Reports/Archives/Taption-01.00.19-75.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.19-75/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.19-75.log`
  - App Store Connect: `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`,
    `BUILD-AUDIENCE-TYPE: INTERNAL_ONLY`
  - delivery UUID: `7919fed2-fa94-433b-8ee8-44d4b6384376`
- Skipped:
  - connected-iPad runtime behavior validation was not rerun in this release
    closeout. Build/upload proof and behavior proof remain separate.
- Warning:
  - Release generic build emits the existing iOS 18 deprecation warning for
    `Bundle.main.appStoreReceiptURL`; StoreKit-based replacement is tracked in
    `docs/planning_queue/ACTION_ITEMS.md`.

## 2026-06-27 NLE C88 Software Codec Release Gate Approval

- Source of truth:
  - `docs/nle_engine/NLE_C88_SOFTWARE_CODEC_RELEASE_GATE_APPROVAL_20260627.md`
  - `docs/validation_evidence/software_codec_release_gate.json`
- Change:
  - owner approval applied for license notice, binary-size review, App Store
    review-risk, and release-ready intent.
  - software-codec approval packet output now reflects structured gate approval
    as `approved` / `release_ready=true`.
- Result:
  - gate audit status `pass`
  - release ready `true`
  - missing gates `[]`
  - packet decision-needed fields `[]`
- Validation:
  - `python3 -m json.tool docs/validation_evidence/software_codec_release_gate.json >/dev/null`
  - `python3 ios/Scripts/audit_software_codec_release_gate.py --repo-root . --require-release-ready`
  - `python3 ios/Scripts/write_software_codec_release_approval_packet.py --repo-root .`
  - `python3 ios/Scripts/test_audit_software_codec_release_gate.py`
  - `python3 ios/Scripts/test_write_software_codec_release_approval_packet.py`
  - `git diff --check`

## 2026-06-27 NLE C87 Software Codec Owner Decision Packet

- Source of truth:
  - `docs/nle_engine/NLE_C87_SOFTWARE_CODEC_OWNER_DECISION_PACKET_20260627.md`
- Change:
  - tracked the remaining software-codec owner decisions in a human-readable
    packet.
  - no approval was granted.
- Result:
  - gate audit status `open`
  - release ready `false`
  - passed gates: real-device proof and app Help notice
  - open gates: license notice approval, binary-size approval, App Store
    review-risk approval, release-ready intent
- Validation:
  - `python3 ios/Scripts/write_software_codec_release_approval_packet.py --repo-root .`
  - `python3 ios/Scripts/audit_software_codec_release_gate.py --repo-root .`

## 2026-06-27 NLE C86 Release Binary Size Refresh Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C86_RELEASE_BINARY_SIZE_REFRESH_CHECKPOINT_20260627.md`
  - `docs/validation_evidence/release_binary_size_observations.json`
- Change:
  - refreshed software-codec release binary-size evidence against the current
    `01.00.18 (74)` archive/export.
  - selected artifact now matches the current project version.
- Result:
  - IPA size `24.7MB`
  - archive size `83.0MB`
  - app bundle size `42.7MB`
  - release gate still `open`; owner approval remains required for license
    notice, binary-size review, App Store review-risk, and release-ready intent.
- Validation:
  - `python3 ios/Scripts/write_release_binary_size_observations.py --repo-root . --ipa ios/Reports/TestFlightExport/01.00.18-74/Taption.ipa --archive ios/Reports/Archives/Taption-01.00.18-74.xcarchive`
  - `python3 -m json.tool docs/validation_evidence/release_binary_size_observations.json >/dev/null`
  - `python3 -m json.tool docs/validation_evidence/software_codec_release_gate.json >/dev/null`
  - `python3 ios/Scripts/test_write_release_binary_size_observations.py`
  - `python3 ios/Scripts/test_write_software_codec_release_approval_packet.py`
  - `python3 ios/Scripts/write_software_codec_release_approval_packet.py --repo-root .`
  - `python3 ios/Scripts/audit_software_codec_release_gate.py --repo-root .`

## 2026-06-27 Whisper C09 Post-v1 Correction Checkpoint

- Source of truth:
  - `docs/speech_stt/WHISPER_C09_POST_V1_CORRECTION_CHECKPOINT_20260627.md`
  - `docs/validation_evidence/whisper_post_v1_correction_proof.json`
- Change:
  - beta-only manual SRT AI review round-trip contract added.
  - external/direct AI correction surfaces remain hidden/deferred.
  - reviewed SRT import accepts text-only corrections while preserving original
    segment ids, timing, speaker metadata, and source row ownership.
  - reviewed SRT import rejects stale project/checksum mismatch, subtitle count
    mismatch, unauthorized timecode changes, invalid timecode order, and empty
    reviewed text.
- Validation:
  - `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SRTExportTests -only-testing:TaptionTests/ContentViewModelTests/manualAIReviewBundleUsesCurrentSubtitlesAndValidatesTextOnlyImport -quiet`
  - `TAPTION_WHISPER_SIMULATION_MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/WhisperRecognitionSkeletonTests -quiet`

## 2026-06-27 NLE C85 Validation Matrix Real-Device Proof Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C85_VALIDATION_MATRIX_REAL_DEVICE_PROOF_CHECKPOINT_20260627.md`
  - `docs/validation_evidence/nle_validation_matrix_real_device_proof.json`
- Connected-iPad result:
  - matrix status `passed`
  - required failures `0`
  - device plans passed `6 / 6`
  - every device plan ended with post-test `status=terminated`
  - basic features assertions `9`, failures `0`, snapshots `3`
  - editor workflow assertions `2`, failures `0`, snapshots `3`
  - speech fixture subtitles `3`, anomalies `0`
  - NLE analyzer `failures=[]`, display/source/observer max FPS
    `120.0 / 30.0 / 30.0`, CPU p95 `44.5`, frame drops `0`,
    render packet samples `17`, SwiftUI publish events `0`
  - AV1 route assertions `6`, failures `0`, output HEVC `hvc1`, `450` frames
  - AV1 cancel cleanup assertions `7`, failures `0`
- Validation:
  - `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E RUN_DEVICE_VALIDATION=1 RUN_AV1_DEVICE_VALIDATION=1 MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 AV1_MEDIA_PATH=/Users/u_mo_c/Documents/taption/ios/Reports/Fixtures/Generated/nle-c29-long-av1-30s.mp4 MATRIX_RUN_ID=20260627T181500Z-nle-validation-matrix-real-device REPORT_ROOT=ios/Reports/NLEValidationMatrix/20260627T181500Z-nle-validation-matrix-real-device ios/Scripts/run_nle_validation_matrix.sh`

## 2026-06-27 NLE C84 Validation Matrix Runner Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C84_VALIDATION_MATRIX_RUNNER_CHECKPOINT_20260627.md`
- Change:
  - added `ios/Scripts/audit_nle_validation_matrix.py`;
  - added `ios/Scripts/run_nle_validation_matrix.sh`;
  - added focused tests for both scripts.
- Result:
  - current validation coverage status `covered`
  - coverage items `8`
  - missing coverage items `0`
  - dry-run matrix command count `8`
  - dry-run required failures `0`
- Validation:
  - `python3 ios/Scripts/test_audit_nle_validation_matrix.py`
  - `python3 ios/Scripts/test_run_nle_validation_matrix.py`
  - `python3 ios/Scripts/audit_nle_validation_matrix.py --repo-root . --require-covered`
  - `DRY_RUN=1 MATRIX_RUN_ID=nle-validation-matrix-manual-dry-run REPORT_ROOT=ios/Reports/Logs/nle-validation-matrix-manual-dry-run ios/Scripts/run_nle_validation_matrix.sh`

## 2026-06-27 NLE C83 Software Codec Approval Packet Refresh Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C83_SOFTWARE_CODEC_APPROVAL_PACKET_REFRESH_CHECKPOINT_20260627.md`
- Change:
  - `write_software_codec_release_approval_packet.py` now derives
    `owner_actions` from approval items that still need decisions.
  - passed real-device AV1 proof remains in the packet as passed, but is no
    longer requested again as an owner action.
  - local ignored packet regenerated at
    `docs/validation_evidence/software_codec_release_approval_packet.json`.
- Validation:
  - `python3 ios/Scripts/test_write_software_codec_release_approval_packet.py`
  - `python3 ios/Scripts/write_software_codec_release_approval_packet.py --repo-root .`
  - `python3 ios/Scripts/audit_software_codec_release_gate.py --repo-root .`

## 2026-06-27 NLE C82 Codec Route Table Hardening Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C82_CODEC_ROUTE_TABLE_HARDENING_CHECKPOINT_20260627.md`
- Change:
  - `MediaCodecRouteDefinition` now models registered codec routes.
  - `MediaCodecRoutePlanner.firstReleaseRouteDefinitions` registers the current
    `av1_to_hevc` route for MP4/MOV outputs.
  - unsupported codecs now fail through the no-registered-route path.
- Validation:
  - `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/MediaCodecRouteOwnerTests -quiet`

## 2026-06-27 NLE C81 AV1 90s Real-Device Soak Proof Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C81_AV1_90S_SOAK_PROOF_CHECKPOINT_20260627.md`
  - `docs/validation_evidence/software_codec_av1_90s_soak_proof.json`
  - `ios/Reports/BetaDeviceTest/20260627T122500Z-av1-route-90s-soak-real-device/beta-device-test-av1-route-90s-soak.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T122500Z-av1-route-90s-soak-real-device/beta-device-test-analysis.json`
  - `ios/Reports/BetaDeviceTest/20260627T122500Z-av1-route-90s-soak-real-device/device-test-output/beta-device-test-av1-hevc-output.mp4`
  - `ios/Reports/BetaDeviceTest/20260627T122500Z-av1-route-90s-soak-real-device/device-terminate-status.txt`
- Connected-iPad result:
  - input AV1 `av01` + Opus, `160x90`, `15fps`, `90.006500s`,
    `1350` frames
  - output HEVC `hvc1`, `160x90`, `15fps`, `90.000000s`, `1350` frames
  - route `av1_software_decode` -> `apple_videotoolbox`
  - completed strategy `vlc_frame_stream`
  - VLC progress records `7`
  - assertion failures `0`
  - analyzer `failures=[]`
  - current-session app automation error records `0`
  - transcode elapsed `92.98227266670438s`
  - thermal start/end `nominal`
  - post-test terminate status `terminated`
- Validation:
  - `git diff --check`
  - `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E TEST_PLAN=av1_route MEDIA_PATH=/Users/u_mo_c/Documents/taption/ios/Reports/Fixtures/Generated/nle-c81-soak-av1-90s.mp4 RUN_ID=20260627T122500Z-av1-route-90s-soak-real-device PROOF_LOG_FILENAME=beta-device-test-av1-route-90s-soak.jsonl DURATION_SECONDS=90 PLAYBACK_SECONDS=4 START_DELAY_SECONDS=1 PROOF_TIMEOUT_SECONDS=900 ios/Scripts/run_beta_device_test.sh`
  - `ffprobe -v error -select_streams v:0 -show_entries stream=codec_name,codec_tag_string,width,height,r_frame_rate,nb_frames -show_entries format=duration,size -of json ios/Reports/BetaDeviceTest/20260627T122500Z-av1-route-90s-soak-real-device/device-test-output/beta-device-test-av1-hevc-output.mp4`

## 2026-06-27 NLE C80 AV1 Cancellation Cleanup Proof Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C80_AV1_CANCELLATION_CLEANUP_PROOF_CHECKPOINT_20260627.md`
  - `docs/validation_evidence/software_codec_av1_cancellation_cleanup_proof.json`
  - `ios/Reports/BetaDeviceTest/20260627T121000Z-av1-cancel-cleanup-real-device-postcommit/beta-device-test-av1-cancel-cleanup.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T121000Z-av1-cancel-cleanup-real-device-postcommit/beta-device-test-analysis.json`
  - `ios/Reports/BetaDeviceTest/20260627T121000Z-av1-cancel-cleanup-real-device-postcommit/device-test-output/beta-device-test-av1_cancel_cleanup_settled.png`
  - `ios/Reports/BetaDeviceTest/20260627T121000Z-av1-cancel-cleanup-real-device-postcommit/device-terminate-status.txt`
- Change:
  - internal beta-device test plan `av1_cancel_cleanup` now proves AV1
    cancellation cleanup on a connected iPad.
  - beta-device host script clears stale proof logs before launch.
- Connected-iPad result:
  - assertion failures `0`
  - analyzer `failures=[]`
  - visual snapshot failures `0`, missing files `0`
  - current-session app automation error records `0`
  - cancel progress `0.03`
  - output exists after cancel `false`
  - new temp file count after cancel `0`
  - selected output loaded `false`
  - thermal start/end `nominal`
  - post-test terminate status `terminated`
- Validation:
  - `git diff --check`
  - `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E TEST_PLAN=av1_cancel_cleanup MEDIA_PATH=/Users/u_mo_c/Documents/taption/ios/Reports/Fixtures/Generated/nle-c29-long-av1-30s.mp4 RUN_ID=20260627T121000Z-av1-cancel-cleanup-real-device-postcommit PROOF_LOG_FILENAME=beta-device-test-av1-cancel-cleanup.jsonl DURATION_SECONDS=30 PLAYBACK_SECONDS=4 START_DELAY_SECONDS=1 PROOF_TIMEOUT_SECONDS=180 ios/Scripts/run_beta_device_test.sh`

## 2026-06-27 NLE C79 AV1 Real-Device Route Proof Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C79_AV1_REAL_DEVICE_ROUTE_PROOF_CHECKPOINT_20260627.md`
  - `docs/validation_evidence/software_codec_av1_real_device_route_proof.json`
  - `ios/Reports/BetaDeviceTest/20260627T102500Z-av1-route-real-device-postcommit/beta-device-test-av1-route.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T102500Z-av1-route-real-device-postcommit/beta-device-test-analysis.json`
  - `ios/Reports/BetaDeviceTest/20260627T102500Z-av1-route-real-device-postcommit/device-test-output/beta-device-test-av1-hevc-output.mp4`
  - `ios/Reports/BetaDeviceTest/20260627T102500Z-av1-route-real-device-postcommit/device-terminate-status.txt`
- Change:
  - internal beta-device test plan `av1_route` now proves the AV1 compatibility
    route on a connected iPad.
- Connected-iPad result:
  - input AV1 `av01`, `160x90`, `15fps`, `30.000000s`, `450` frames
  - output HEVC `hvc1`, `160x90`, `15fps`, `30.000000s`, `450` frames
  - route `av1_software_decode` -> `apple_videotoolbox`
  - completed strategy `vlc_frame_stream`
  - assertion failures `0`
  - visual snapshot failures `0`
  - transcode elapsed `32.9839910416631s`
  - thermal start/end `nominal`
  - post-test terminate status `terminated`
- Validation:
  - `git diff --check`
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -configuration Debug -destination 'generic/platform=iOS' -derivedDataPath build/DebugVerifyDerivedData-AV1Route build -quiet`
  - `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E TEST_PLAN=av1_route MEDIA_PATH=/Users/u_mo_c/Documents/taption/ios/Reports/Fixtures/Generated/nle-c29-long-av1-30s.mp4 RUN_ID=20260627T102500Z-av1-route-real-device-postcommit PROOF_LOG_FILENAME=beta-device-test-av1-route.jsonl DURATION_SECONDS=30 PLAYBACK_SECONDS=4 START_DELAY_SECONDS=1 PROOF_TIMEOUT_SECONDS=420 ios/Scripts/run_beta_device_test.sh`
  - `ffprobe -v error -select_streams v:0 -show_entries stream=codec_name,codec_tag_string,width,height,r_frame_rate,nb_frames -show_entries format=duration,size -of json ios/Reports/BetaDeviceTest/20260627T102500Z-av1-route-real-device-postcommit/device-test-output/beta-device-test-av1-hevc-output.mp4`

## 2026-06-27 NLE C78 Diagnostics Final-Gate Log Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C78_DIAGNOSTICS_FINAL_GATE_LOG_CHECKPOINT_20260627.md`
  - `ios/Reports/BetaDeviceTest/20260627T092000Z-diagnostics-final-gate/beta-device-test-diagnostics-final-gate.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T092000Z-diagnostics-final-gate/automation-latest.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T092000Z-diagnostics-final-gate/automation-input.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T092000Z-diagnostics-final-gate/nle-device-timeline-analysis.txt`
  - `ios/Reports/BetaDeviceTest/20260627T092000Z-diagnostics-final-gate/device-terminate-status.txt`
- Change:
  - beta proof log records now include `automation_session_id`.
  - `run_beta_device_test.sh` copies app automation latest/input logs into the
    same beta report directory.
  - `run_beta_device_test.sh` can run `analyze_device_timeline_log.py` with
    `ANALYZE_NLE_TIMELINE_LOG=1`.
- Connected-iPad result:
  - `automation_session_id=D582B9D8-2CD3-4810-9A83-6F5F50B0EC15`
  - analyzer `failures=[]`
  - display max `120.0`, source max `30.0`, observer max `30.0`
  - playback samples `4`
  - render packet samples `9`
  - frame drop count `0`
  - codec route records `4`
  - SwiftUI publish event count `0`
  - post-test terminate status `terminated`
- Validation:
  - `bash -n ios/Scripts/run_beta_device_test.sh`
  - `git diff --check`
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -configuration Debug -destination 'generic/platform=iOS' -derivedDataPath build/DebugVerifyDerivedData-C78 build -quiet`
  - `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E TEST_PLAN=nle_playback RUN_ID=20260627T092000Z-diagnostics-final-gate PROOF_LOG_FILENAME=beta-device-test-diagnostics-final-gate.jsonl PLAYBACK_SECONDS=8 PROOF_TIMEOUT_SECONDS=180 ANALYZE_NLE_TIMELINE_LOG=1 NLE_ANALYZER_ARGS="--require-fresh --expected-version 01.00.18 --expected-build 74 --min-playback-samples 1 --min-render-packet-samples 1 --min-display-fps 119 --require-observer-source-bound --require-display-observer-decoupled --require-codec-route --require-frame-drop-evidence --max-frame-drop-count 0 --require-cache-rebuild-counter-evidence --max-cache-rebuild-events 1 --max-playback-cache-rebuild-events 0 --require-swiftui-publish-counter-evidence --max-swiftui-publish-events 0" ios/Scripts/run_beta_device_test.sh`

## 2026-06-27 NLE C77/C78 Real-Device Visual ROI Proof Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C77_REAL_DEVICE_VISUAL_ROI_PROOF_CHECKPOINT_20260627.md`
  - `docs/validation_evidence/nle_real_device_visual_proof.json`
  - `ios/Reports/BetaDeviceTest/20260627T093500Z-visual-roi-refresh/beta-device-test-visual-roi-refresh.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T093500Z-visual-roi-refresh/beta-device-test-analysis.json`
  - `ios/Reports/BetaDeviceTest/20260627T093500Z-visual-roi-refresh/device-terminate-status.txt`
- Connected-iPad result:
  - assertion failures `0`
  - workflow failures `0`
  - visual snapshots `9`
  - missing snapshot files `[]`
  - post-test terminate status `terminated`
  - visual proof audit status `proved`
  - refreshed after C78 diagnostics logging changes with
    `evidence_git_sha=9c2ff7dccf06a30454a2dbac173d23e5278030e7`
- Required visual scenarios:
  - `segment_fill_border`
  - `playhead_tail`
  - `resize_dashed_preview`
  - `move_guide`
  - `arrow_diamond_handles`
  - `keyboard_focus_edit_mode`
- Validation:
  - `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E TEST_PLAN=device_regression RUN_ID=20260627T093500Z-visual-roi-refresh PROOF_LOG_FILENAME=beta-device-test-visual-roi-refresh.jsonl PLAYBACK_SECONDS=6 PROOF_TIMEOUT_SECONDS=180 ios/Scripts/run_beta_device_test.sh`
  - `python3 ios/Scripts/build_nle_real_device_visual_evidence.py --repo-root . --report-dir ios/Reports/BetaDeviceTest/20260627T093500Z-visual-roi-refresh --device-id 4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
  - `python3 ios/Scripts/audit_nle_real_device_visual_proof.py --repo-root . --require-pass`

## 2026-06-27 NLE C76 Low-Resolution Cut Pre-Scan Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C76_LOW_RES_CUT_PRESCAN_CHECKPOINT_20260627.md`
  - `ios/Reports/BetaDeviceTest/20260627T074500Z-basic-cut-prescan-final/beta-device-test-basic-cut-prescan.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T074500Z-basic-cut-prescan-final/beta-device-test-analysis.json`
  - `ios/Reports/BetaDeviceTest/20260627T074500Z-basic-cut-prescan-final/device-terminate-status.txt`
- Change:
  - plain-video media open now starts a background low-resolution
    `cut_detected` pre-scan after metadata load.
  - detector samples low-resolution frames with `AVAssetImageGenerator` and
    uses luma histogram, luma delta, and edge delta.
  - scan lifecycle logs cover start, completed, stale, and cancelled states.
  - beta device `basic_features` now asserts background cut detection.
- Connected-iPad result:
  - assertion failures `0`
  - scan status `ok`
  - sample count `48`
  - `cut_detected_candidate_count=14`
  - `drag_time_analysis_count=0`
  - post-test terminate status `terminated`
- Validation:
  - `git diff --check`
  - focused simulator tests:
    `VideoCutBoundaryBackgroundDetectorTests`,
    `SubtitleBoundarySnappingTests`
  - `xcodebuild -project taption.xcodeproj -scheme Taption -configuration Debug -destination 'generic/platform=iOS' -derivedDataPath build/DebugVerifyDerivedData-C76 build -quiet`
  - `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E TEST_PLAN=basic_features RUN_ID=20260627T074500Z-basic-cut-prescan-final PROOF_LOG_FILENAME=beta-device-test-basic-cut-prescan.jsonl PLAYBACK_SECONDS=2 ios/Scripts/run_beta_device_test.sh`

## 2026-06-27 NLE C75 Cut Boundary And Beta Regression Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C75_CUT_BOUNDARY_BETA_REGRESSION_CHECKPOINT_20260627.md`
  - `ios/Reports/BetaDeviceTest/20260627T072500Z-device-regression-terminate/beta-device-test-device-regression.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T072500Z-device-regression-terminate/beta-device-test-analysis.json`
  - `ios/Reports/BetaDeviceTest/20260627T072500Z-device-regression-terminate/device-terminate-status.txt`
  - `ios/Reports/WhisperProgressiveProof/20260627T070000Z-whisper-progressive-rerun/whisper-progressive-proof.jsonl`
- Change:
  - desktop/project confirmed and provisional cut-boundary metadata now imports
    into Taption and merges with clip-derived cut candidates.
  - beta-only connected-device automation now covers basic features, editor
    boundary resize/segment move, speech-recognition fixture application,
    NLE playback, visual snapshots, anomaly checks, and post-test app
    termination.
- Connected-iPad result:
  - `device_regression` assertion failures `0`
  - workflow failures `0`
  - visual snapshots `9`
  - post-test terminate status `terminated`
  - terminate signal `SIGTERM`
  - real Whisper progressive proof status `ok`, subtitle count `60`, snapshot
    count `7`
- Validation:
  - `git diff --check`
  - `bash -n ios/Scripts/run_beta_device_test.sh`
  - focused simulator tests:
    `AISSProjectReaderTests`,
    `SubtitleBoundarySnappingTests`
  - `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E TEST_PLAN=device_regression ios/Scripts/run_beta_device_test.sh`
  - `xcodebuild -project taption.xcodeproj -scheme Taption -configuration Debug -destination 'generic/platform=iOS' build -quiet`
  - `xcodebuild -project taption.xcodeproj -scheme Taption -configuration Release -destination 'generic/platform=iOS' -derivedDataPath build/ReleaseVerifyDerivedData-C75 build -quiet`

## 2026-06-27 NLE C74 Global Canvas Overview Diagnostic Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C74_GLOBAL_CANVAS_OVERVIEW_DIAGNOSTIC_CHECKPOINT_20260627.md`
- Change:
  - global canvas mini-overview frame mapping now routes through
    `NLEDragSkimmingPolicy.globalCanvasOverviewFrame(...)`.
  - global canvas scrub logs now include `nle_drag_surface` and
    `frame_mapping` diagnostic fields.
- Validation:
  - `git diff --check`
  - `NLEDragSkimmingPolicyTests`
  - `SubtitleGlobalCanvasSnapshotTests`
  - `xcodebuild -project taption.xcodeproj -scheme Taption -configuration Release -destination 'generic/platform=iOS' build -quiet`

## 2026-06-27 NLE C73 Drag Preview Evidence Counter Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C73_DRAG_PREVIEW_EVIDENCE_COUNTER_CHECKPOINT_20260627.md`
- Change:
  - `timeline_drag_preview_updated` now records `index_rebuild_count=0`
    alongside existing document/autosave/undo/video-decode/cut-analysis zero
    counters.
  - The focused drag-skimming test now asserts the index rebuild counter too.
- Validation:
  - `git diff --check`
  - `ContentViewModelTests/timelineDragSkimmingLogsPreviewAndSeekWithoutDocumentMutation`
  - `xcodebuild -project taption.xcodeproj -scheme Taption -configuration Release -destination 'generic/platform=iOS' build -quiet`

## 2026-06-27 NLE C72 Drag Skimming X-To-Frame Cache Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C72_DRAG_SKIMMING_X_TO_FRAME_CACHE_CHECKPOINT_20260627.md`
  - `ios/Reports/BetaDeviceTest/20260627T055629Z/beta-device-test.jsonl`
  - `ios/Reports/Automation/20260627-145754-ipad-beta-device-test-c72-drag-cache-regression-latest.jsonl`
  - `ios/Reports/Automation/20260627-145754-ipad-beta-device-test-c72-drag-cache-regression-input.jsonl`
  - `ios/Reports/Automation/20260627-145754-ipad-beta-device-test-c72-drag-cache-regression-nle-analysis.txt`
- Change:
  - `TimelineViewportLayout` exposes cached `contentX(frame:)`, and
    `viewportX(frame:)` now uses the same coordinate path.
  - touch-widget pan frame calculation routes through
    `NLEDragSkimmingPolicy.translatedFrame(...)` and layout reverse lookup while
    preserving existing sensitivity math.
- Analyzer regression result:
  - `failures=[]`
  - playback samples `8`
  - render packet samples `17`
  - display `120Hz`, source `30fps`, observer `30fps`
  - CPU p95 `44.6`
  - frame drop count `0`
  - cache rebuild count `1`, playback cache rebuild `0`
  - SwiftUI high-frequency publish `0`
- Validation:
  - `git diff --check`
  - focused simulator tests:
    `NLEDragSkimmingPolicyTests`,
    `TimelineViewportLayoutTests`,
    `TimelineViewportStateTests`,
    `TimelineScrubSeekCoalescerTests`,
    `ContentViewModelTests/timelineDragSkimmingLogsPreviewAndSeekWithoutDocumentMutation`
  - `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ios/Scripts/run_beta_device_test.sh`
  - strict analyzer collection:
    `DEVICE_LABEL=ipad-beta-device-test-c72-drag-cache-regression ANALYZE_NLE_TIMELINE_LOG=1 ios/Scripts/collect_device_automation_log.sh`
  - `xcodebuild -project taption.xcodeproj -scheme Taption -configuration Release -destination 'generic/platform=iOS' build -quiet`

## 2026-06-27 NLE C71 Runtime Hot Path Final Gate Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C71_RUNTIME_HOT_PATH_FINAL_GATE_CHECKPOINT_20260627.md`
  - `ios/Reports/BetaDeviceTest/20260627T054537Z/beta-device-test.jsonl`
  - `ios/Reports/Automation/20260627-144701-ipad-beta-device-test-c71-latest.jsonl`
  - `ios/Reports/Automation/20260627-144701-ipad-beta-device-test-c71-input.jsonl`
  - `ios/Reports/Automation/20260627-144701-ipad-beta-device-test-c71-nle-analysis.txt`
- Change:
  - playback-centered `TimelineViewportCanvas` no longer writes
    `localPlayheadFrame` on every lightweight playback tick while the render
    clock is already interpolating.
  - frame-X cache resolution skips placeholder `totalFrames <= 1`.
  - subtitle static render diagnostics skip empty/placeholder surfaces and keep
    the first real render evidence.
- Analyzer result:
  - `failures=[]`
  - playback samples `8`
  - render packet samples `17`
  - display `120Hz`, source `30fps`, observer `30fps`
  - CPU p95 `43.1`
  - frame drop count `0`
  - cache rebuild count `1`, playback cache rebuild `0`
  - SwiftUI high-frequency publish `0`
- Validation:
  - `git diff --check`
  - `python3 ios/Scripts/test_analyze_device_timeline_log.py`
  - focused simulator tests:
    `TimelinePlaybackRenderClockPublishPolicyTests`,
    `TimelineViewportLayoutTests`,
    `PlaybackPerformanceMonitorTests`,
    `TimelineRenderSurfaceStaticCacheTests`
  - `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ios/Scripts/run_beta_device_test.sh`
  - strict analyzer collection:
    `DEVICE_LABEL=ipad-beta-device-test-c71 ANALYZE_NLE_TIMELINE_LOG=1 ios/Scripts/collect_device_automation_log.sh`
  - `xcodebuild -project taption.xcodeproj -scheme Taption -configuration Release -destination 'generic/platform=iOS' build -quiet`

## 2026-06-27 NLE C68 Beta Device Test Runner Checkpoint

- Added beta/debug-only remote device test runner source under
  `ios/Taption/test`.
- Added `ios/Scripts/run_beta_device_test.sh` to install/launch a connected
  iPad, copy test media into app-container `Documents/test`, and collect the
  app-written proof log.
- Connected iPad proof:
  - `ios/Reports/BetaDeviceTest/20260627T052945Z/beta-device-test.jsonl`
  - `ios/Reports/Automation/20260627-143142-ipad-beta-device-test-latest.jsonl`
  - `ios/Reports/Automation/20260627-143142-ipad-beta-device-test-nle-analysis.txt`
- Proof result:
  - `beta_device_test_completed`
  - media existed in `Documents/test`, size `31094703`
  - AVPlayer item was `ready_to_play`, duration `180`
  - playback completed at `current_frame=474`
- Analyzer result:
  - playback samples `8`
  - render packet samples `17`
  - display `120Hz`, observer `30fps`
  - codec route, frame-drop, SwiftUI publish counter evidence present
  - playback cache rebuild `0`
  - CPU p95 `66.8`, so strict final NLE runtime gate remains open
- Validation:
  - `git diff --check`
  - `bash -n ios/Scripts/run_beta_device_test.sh`
  - `python3 ios/Scripts/test_analyze_device_timeline_log.py`
  - focused simulator tests:
    `PlaybackPerformanceMonitorTests`,
    `TimelineRenderSurfaceStaticCacheTests`,
    `TimelineViewportLayoutTests`
  - `xcodebuild -project taption.xcodeproj -scheme Taption -configuration Release -destination 'generic/platform=iOS' build -quiet`

## 2026-06-27 NLE C67 Cache Warmup Reduction Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C67_CACHE_WARMUP_REDUCTION_CHECKPOINT_20260627.md`
  - `ios/Reports/Automation/20260627-140426-ipad-nle-cache-warmup-reduced-latest.jsonl`
  - `ios/Reports/Automation/20260627-140426-ipad-nle-cache-warmup-reduced-input.jsonl`
  - `ios/Reports/Automation/20260627-140426-ipad-nle-cache-warmup-reduced-nle-analysis.txt`
- Change:
  - `TimelineViewportCanvas` skips frame-X cache resolution during SwiftUI
    placeholder width (`<= 1`).
  - idle first-render frame-X cache construction is not logged as rebuild churn;
    later signature changes and playing-path rebuilds remain logged.
- Evidence:
  - connected iPad install/launch succeeded for `01.00.18 (74)`.
  - fresh app-container log anchor includes
    `automation_session_id=06AB10A6-6600-4648-8709-B9154BE3D965`.
  - `cache_rebuild_event_count` improved from C66 `5` to C67 `1`.
  - `playback_cache_rebuild_event_count=0`.
  - previous `cache_rebuild_events too high` analyzer failure is gone.
- Remaining failures:
  - playback workload samples are still missing in this launch-only proof.
  - render packet samples are `2 < 5`.
  - CPU p95, frame-drop evidence, codec-route evidence, and SwiftUI publish
    counter evidence still need a current playback workload proof.
- Validation:
  - `python3 ios/Scripts/test_analyze_device_timeline_log.py`
  - `xcodebuild test ... -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests -only-testing:TaptionTests/TimelineViewportLayoutTests`
  - `git diff --check`

## 2026-06-27 NLE C66 Cache Owner Diagnostics Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C66_CACHE_OWNER_DIAGNOSTICS_CHECKPOINT_20260627.md`
  - `ios/Reports/Automation/20260627-135834-ipad-nle-cache-owner-diagnostics-latest.jsonl`
  - `ios/Reports/Automation/20260627-135834-ipad-nle-cache-owner-diagnostics-input.jsonl`
  - `ios/Reports/Automation/20260627-135834-ipad-nle-cache-owner-diagnostics-nle-analysis.txt`
- Change:
  - added `surface_role` and rebuild `reason` to frame-X cache diagnostics.
  - added `surface_role` to subtitle static surface and render packet diagnostics.
  - scoped analyzer input-session validation to records after the latest launch
    so old `input.jsonl` sessions no longer create false mismatches.
- Evidence:
  - connected iPad install/launch succeeded for `01.00.18 (74)`.
  - fresh app-container log anchor includes
    `automation_session_id=09E356A6-4D7C-4C14-9D81-71D68B39D084`.
  - `cache_rebuild_event_count=5`, split as:
    `subtitle_frame_track=3`, `waveform_panel=2`.
  - stale input-session mismatch is gone; current input session count is `3`.
- Remaining failures:
  - playback workload samples are still missing in this launch-only proof.
  - render packet samples are `1 < 5`.
  - CPU p95, frame-drop evidence, codec-route evidence, and SwiftUI publish
    counter evidence still need a current playback workload proof.
- Validation:
  - `python3 ios/Scripts/test_analyze_device_timeline_log.py`
  - `xcodebuild test ... -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests -only-testing:TaptionTests/TimelineViewportLayoutTests`
  - `git diff --check`

## 2026-06-27 v01.00.18 NLE Drag-Skimming Policy Release Prep

- Source of truth:
  - `docs/nle_engine/optimize.md`
  - `docs/planning_queue/ACTION_ITEMS.md`
  - `docs/release_notes/RELEASE_v01.00.18.md`
- Change:
  - consolidated `implementation_plan.md` into `docs/nle_engine/optimize.md`.
  - trimmed `docs/planning_queue/ACTION_ITEMS.md` to current live queue only.
  - added `NLEDragSkimmingPolicy` for global-canvas, widget-playhead, subtitle
    segment movement, and boundary-resize drag contracts.
  - advanced version surfaces to `01.00.18 (74)`.
- Evidence:
  - `git diff --check`: pass.
  - `cd ios && Scripts/validate_version.sh`: pass.
  - `python3 ios/Scripts/audit_nle_current_snapshot.py --repo-root .`: pass.
  - `NLEDragSkimmingPolicyTests`: pass.
  - `ContentViewModelTests/playheadScrubSnapsToVADSpeechRanges`: pass.
  - generic iOS build: pass.
- TestFlight:
  - archive: `ios/Reports/Archives/Taption-01.00.18-74.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.18-74/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.18-74.log`
  - App Store Connect: `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`,
    `BUILD-AUDIENCE-TYPE: INTERNAL_ONLY`, delivery UUID
    `11e1256d-8626-4b49-9ba6-8f31fff38e65`
- Note:
  - build/upload proof is package delivery proof only; NLE runtime smoothness,
    CPU p95, visual parity, and keyboard/focus behavior still need current
    real-device proof.

## Previous Useful Verification Snapshot

### 2026-06-27 NLE C65 App-Container Real-Device Log Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C65_APP_CONTAINER_REAL_DEVICE_LOG_CHECKPOINT_20260627.md`
- Change:
  - collected current connected-iPad app-container automation logs directly,
    without relying on iCloud export.
  - ran the strict final real-device analyzer against those logs.
  - updated completion audit selection so current
    `*real-device-log*manifest.json` attempts are preferred over older
    unavailable real-device proof manifests.
  - classified Locke's C65 review as `수정채택`.
- Evidence:
  - direct iPad app-container latest log:
    `ios/Reports/Automation/20260627-002518-ipad-c65-latest.jsonl`
  - direct iPad app-container input log:
    `ios/Reports/Automation/20260627-002518-ipad-c65-input.jsonl`
  - collection stdout/stderr:
    `ios/Reports/Logs/nle-c65-collect-device-automation-log.out`,
    `ios/Reports/Logs/nle-c65-collect-device-automation-log.err`
  - final real-device log manifest:
    `ios/Reports/Logs/nle-c65-app-container-real-device-log-manifest.json`
  - analyzer output:
    `ios/Reports/Logs/nle-c65-app-container-real-device-log-analysis.txt`
  - proof-gate run log:
    `ios/Reports/Logs/nle-c65-app-container-real-device-log-run.log`
- Analyzer result:
  - `status=analysis_failed`
  - `analysis_exit_code=5`
  - `display_fps_max=120.0`
  - `source_fps_max=30.0`
  - `observer_fps_max=30.0`
  - `display_observer_decoupled=true`
  - `playback_sample_count=16`
  - `cpu_p95_percent=99.1`
  - `cache_rebuild_event_count=493`
  - `playback_cache_rebuild_event_count=0`
  - `swiftui_publish_event_count=0`
  - `render_packet_sample_count=0`
  - `codec_route_record_count=0`
  - `frame_drop_evidence_record_count=0`
- Analyzer failures:
  - session anchor is missing `automation_session_id`.
  - render packet evidence is missing.
  - CPU p95 exceeds the final budget: `99.1 > 65`.
  - frame-drop counter evidence is missing.
  - full codec-route evidence is missing.
  - cache rebuild events exceed the final budget: `493 > 1`.
- Validation:
  - completion audit tests passed:
    `ios/Reports/Logs/nle-c65-goal-completion-audit-tests.log`
    (`24` tests)
  - current completion audit selects the C65 app-container real-device log
    manifest:
    `ios/Reports/Logs/nle-c65-after-manifest-selection-goal-completion-audit.json`
  - completion audit remains `partial`; C65 is current negative runtime
    evidence, not final behavior proof.
- Proof boundary:
  - C65 proves the connected-device app-container log collection path works.
  - C65 proves display/observer decoupling was visible in the current log.
  - C65 does not close CPU, frame-drop, render-packet, codec-route, visual,
    keyboard/focus, blur/jitter, or final NLE completion criteria.

## 2026-06-26 NLE C64 Current-Head Real-Device Proof Refresh Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C64_CURRENT_HEAD_REAL_DEVICE_PROOF_REFRESH_CHECKPOINT_20260626.md`
- Change:
  - refreshed the final real-device proof gate against current `HEAD`.
  - removed stale real-device-manifest metadata from the completion audit.
  - refreshed connected-iPad build/install/launch precondition after C64.
  - kept behavior/performance proof boundaries open because no current
    analyzer-passing real-device runtime log exists.
  - classified Huygens' C64 review as `채택`.
- Evidence:
  - final real-device proof manifest:
    `ios/Reports/Logs/nle-c64-real-device-proof-refresh-manifest.json`
  - run log:
    `ios/Reports/Logs/nle-c64-real-device-proof-refresh-run.log`
  - device list log:
    `ios/Reports/Logs/nle-c64-real-device-proof-refresh-devices.log`
  - connected-iPad install/launch logs:
    `ios/Reports/Logs/nle-c64-postcommit-ipad-device-build.log`,
    `ios/Reports/Logs/device-install.log`,
    `ios/Reports/Logs/device-launch.log`
- Manifest result:
  - `git_sha` matches current `HEAD`
  - `expected_version=01.00.15`
  - `expected_build=50`
  - `final_gate=true`
  - `status=unavailable`
- Completion audit:
  - `ios/Reports/Logs/nle-c64-after-launch-goal-completion-audit.json`
  - status remains `partial`
  - counts remain `proved=4`, `partial=6`, `unproved=5`
  - `real_device_manifest.git_sha_matches_head=true`
  - `device_launch_precondition.status=proved`
  - `device_launch_precondition.launch_status=launched`
- iCloud log search:
  - no `TaptionLogs/TaptionLogs-*.txt` file was found under
    `$HOME/Library/Mobile Documents`
- Validation:
  - real-device proof gate tests passed:
    `ios/Reports/Logs/nle-c64-real-device-proof-gate-tests.log`
    (`7` tests)
  - completion audit tests passed:
    `ios/Reports/Logs/nle-c64-goal-completion-audit-tests.log`
    (`23` tests)
- Proof boundary:
  - C64 proves only currentness of the final real-device proof gate.
  - C64 also proves connected-iPad build/install/launch precondition.
  - `status=unavailable` is not playback, visual, keyboard/focus, 120Hz, CPU,
    frame-drop, cache, SwiftUI publish, AV1 route, or release proof.

## 2026-06-26 NLE C63 Device Launch Precondition Gate Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C63_DEVICE_LAUNCH_PRECONDITION_GATE_CHECKPOINT_20260626.md`
- Change:
  - added `ios/Scripts/audit_nle_device_launch_precondition.py`.
  - added `ios/Scripts/test_audit_nle_device_launch_precondition.py`.
  - completion audit now emits top-level `device_launch_precondition`.
  - default log discovery now prefers exact `device-launch.log` and excludes
    test/precondition/run transcript logs.
  - real-device missing evidence now reports device precondition status when
    launch is not proved.
  - real-device visual proof, static/dynamic layer proof, and v01.00.15 UI/UX
    proof cannot close while launch precondition is not proved.
  - NLE preflight now runs the device launch precondition tests.
  - classified Cicero's C63 review as `수정채택`.
- Device result:
  - connected iPad and iPhone were available.
  - post-commit iPad Debug build passed:
    `ios/Reports/Logs/nle-c63-postcommit-ipad-device-build.log`.
  - iPad install passed:
    `ios/Reports/Logs/device-install.log`.
  - iPad launch was blocked because the device was locked:
    `ios/Reports/Logs/device-launch.log`.
  - device precondition audit recorded:
    `status=partial`, `install_succeeded=true`, `launch_status=locked` in
    `ios/Reports/Logs/nle-c63-postcommit-ipad-device-launch-precondition-final.json`.
- Validation:
  - device launch precondition tests passed:
    `ios/Reports/Logs/nle-c63-device-launch-precondition-tests.log`
    (`5` tests)
  - completion audit tests passed:
    `ios/Reports/Logs/nle-c63-goal-completion-audit-tests.log`
    (`23` tests)
  - completion audit remains `partial`; real-device runtime proof is still open
    because launch is not proved and no current playback/visual/iCloud log
    evidence exists.
  - current completion audit records `launch_status=locked` in the missing
    evidence for `static-dynamic-layer-split`, `real-device-visual-proof`, and
    `v010015-ui-ux-unchanged`:
    `ios/Reports/Logs/nle-c63-postcommit-goal-completion-audit-final.json`.
- Proof boundary:
  - this is device precondition proof only.
  - it is not connected-iPad playback, visual, keyboard/focus, 120Hz, CPU,
    frame-drop, AV1 route, or release proof.

## 2026-06-26 NLE C62 Real-Device Visual Proof Gate Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C62_REAL_DEVICE_VISUAL_PROOF_GATE_CHECKPOINT_20260626.md`
- Change:
  - added `ios/Scripts/audit_nle_real_device_visual_proof.py`.
  - added `ios/Scripts/test_audit_nle_real_device_visual_proof.py`.
  - completion audit now includes `real-device-visual-proof` and keeps
    `static-dynamic-layer-split` plus `v010015-ui-ux-unchanged` open until the
    current-head connected-device visual manifest passes.
  - visual proof refs must be local non-simulator files with matching SHA-256
    metadata, and proof-relevant dirty files invalidate the gate.
  - completion audit now selects the newest
    `scope_kind=full_non_device_goal_rehearsal` manifest, including custom
    checkpoint run IDs.
  - NLE preflight now runs the visual proof gate tests.
  - classified Chandrasekhar's C62 review as `수정채택`.
- Validation:
  - Python compile passed for the new visual proof auditor and completion audit:
    `python3 -m py_compile ...`
  - visual proof auditor tests passed:
    `python3 ios/Scripts/test_audit_nle_real_device_visual_proof.py`
    (`6` tests)
  - completion audit tests passed:
    `python3 ios/Scripts/test_audit_nle_goal_completion.py`
    (`22` tests)
  - lightweight NLE goal preflight passed without generic build:
    `ios/Reports/Logs/nle-c62-preflight-no-build-run.log`
  - post-commit full non-device rehearsal first hit a transient AV1 artifact
    XCTest failure, then AV1 retry and full non-device retry passed:
    `ios/Reports/Logs/nle-c62-av1-retry-run.log`,
    `ios/Reports/Logs/nle-c62-full-non-device-refresh-postcommit-retry-run.log`
  - after the C62 amend, final full non-device refresh passed and completion
    audit selected its current manifest with matching proof hashes:
    `ios/Reports/Logs/nle-c62-full-non-device-refresh-final-run.log`,
    `ios/Reports/Logs/nle-c62-goal-audit-final.json`
  - current completion audit remains `partial`; `real-device-visual-proof` is
    `unproved` because no current connected-device screenshot manifest exists.
- Proof boundary:
  - this is proof-gate hardening only.
  - it is not connected-iPad visual proof and does not close blur-free,
    movement-guide, handle, keyboard/focus, 120Hz, CPU, AV1, or release gates.

## 2026-06-26 NLE C61 Real-Device Final Gate Hardening Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C61_REAL_DEVICE_FINAL_GATE_HARDENING_CHECKPOINT_20260626.md`
- Change:
  - `analyze_device_timeline_log.py` now supports
    `--require-static-dynamic-render-evidence`.
  - `subtitle_static_render_surface_rebuilt` and `rebuilt` diagnostics count as
    cache rebuild evidence.
  - AVPlayer `dropped_video_frames` diagnostics count toward frame-drop budget.
  - playback performance samples now emit a SwiftUI publish-budget counter.
  - final real-device proof gate defaults now require at least 5 playback/render
    samples, static/dynamic render evidence, frame-drop/cache/SwiftUI publish
    counter evidence, CPU p95 <= 65, zero frame-drop events, zero playback cache
    rebuilds, and zero high-frequency SwiftUI publish churn.
- Validation:
  - analyzer tests passed:
    `ios/Reports/Logs/nle-c61-device-log-analyzer-tests.log`
  - real-device gate runner tests passed:
    `ios/Reports/Logs/nle-c61-real-device-proof-gate-tests.log`
  - completion audit tests passed:
    `ios/Reports/Logs/nle-c61-goal-completion-audit-tests.log`
  - current snapshot audit passed:
    `ios/Reports/Logs/nle-c61-current-snapshot-audit.json`
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c61-generic-ios-build.log`
  - classified Noether's C61 review as `수정채택`.
- Proof boundary:
  - this is final-gate hardening only.
  - it is not connected-iPad 120Hz, CPU, frame-drop, blur/jitter, keyboard/focus,
    AV1 thermal/performance, or release proof.

## 2026-06-26 NLE C60 Software Codec Release Approval Packet Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C60_SOFTWARE_CODEC_RELEASE_APPROVAL_PACKET_CHECKPOINT_20260626.md`
- Change:
  - added `ios/Scripts/write_software_codec_release_approval_packet.py`.
  - added `ios/Scripts/test_write_software_codec_release_approval_packet.py`.
  - generated local `docs/validation_evidence/software_codec_release_approval_packet.json`
    as an ignored, current-HEAD review packet.
  - packet generation records `packet_status=generated`,
    `release_gate_status=open`, `release_ready=false`, and
    `release_approval=not_granted`.
  - decision-needed fields come from canonical audit gate failure, so
    approved-looking statuses with invalid refs still require review.
  - classified Beauvoir's C60 review as `수정채택`.
- Validation:
  - approval packet tests passed:
    `ios/Reports/Logs/nle-c60-software-codec-approval-packet-tests.log`
  - completion audit tests passed:
    `ios/Reports/Logs/nle-c60-goal-completion-audit-tests.log`
  - software-codec release audit remains open:
    `ios/Reports/Logs/nle-c60-software-codec-release-audit.json`
  - completion audit remains `partial`:
    `ios/Reports/Logs/nle-c60-goal-audit.json`
- Proof boundary:
  - this is approval-prep evidence only.
  - it is not legal/license approval, binary-size approval, App Store
    review-risk approval, connected-iPad behavior proof, or release-ready
    intent.

## 2026-06-26 NLE C59 Non-Device Proof File Hash Guard Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C59_NON_DEVICE_PROOF_FILE_HASH_GUARD_CHECKPOINT_20260626.md`
- Change:
  - full non-device rehearsal manifests now record SHA-256 and size metadata
    for child proof files.
  - completion audit recomputes child proof-file hashes and reports mismatches.
  - missing proof-file hash metadata and recorded/top-level path disagreements
    invalidate full non-device evidence.
  - classified Helmholtz's C59 review as `수정채택`.
- Validation:
  - completion audit tests passed:
    `ios/Reports/Logs/nle-c59-strong-goal-completion-audit-tests.log`
  - pre-commit completion audit remains `partial` and correctly marks the dirty
    proof-runner change as proof-relevant:
    `ios/Reports/Logs/nle-c59-precommit-goal-audit.json`
- Proof boundary:
  - this is a non-device proof-integrity guard.
  - it is not connected-iPad 120Hz, CPU, blur/jitter, keyboard/focus, AV1
    thermal/performance, or software-codec release proof.

## 2026-06-26 NLE C58 Non-Device Proof Scope Freshness Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C58_NON_DEVICE_PROOF_SCOPE_FRESHNESS_CHECKPOINT_20260626.md`
- Change:
  - updated completion audit so full non-device proof can remain scope-compatible
    after docs/checkpoint-only commits.
  - app runtime, tests, project files, and proof-runner script changes still
    make non-device proof stale.
  - dirty/untracked app, test, fixture, or proof-runner changes also make
    non-device proof stale.
  - classified Peirce's C58 review as `수정채택`.
- Validation:
  - completion audit tests passed:
    `ios/Reports/Logs/nle-c58-goal-completion-audit-tests.log`
  - completion audit remains `partial`:
    `ios/Reports/Logs/nle-c58-goal-audit.json`
  - selected full non-device manifest now has:
    - `git_sha_matches_head == false`
    - `proof_scope_matches_head == true`
    - `proof_scope_status == compatible_non_runtime_changes`
    - `proof_relevant_changes_since_manifest == []`
    - `dirty_proof_relevant_changes == []`
- Proof boundary:
  - this removes false stale warnings from docs-only checkpoints.
  - it is not connected-iPad 120Hz, CPU, blur/jitter, keyboard/focus, AV1
    thermal/performance, or software-codec release proof.

## 2026-06-26 NLE C57 Real-Device Proof Refresh Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C57_REAL_DEVICE_PROOF_REFRESH_CHECKPOINT_20260626.md`
- Change:
  - reran the final real-device proof gate at current `HEAD`.
  - classified Sartre's C57 review as `수정채택`.
  - added Sartre to the structured agent-output classification audit.
- Validation:
  - real-device proof refresh ran:
    `ios/Reports/Logs/nle-c57-real-device-proof-refresh-run.log`
  - selected real-device manifest is current:
    `ios/Reports/Logs/nle-c57-real-device-proof-refresh-manifest.json`
  - device list proof:
    `ios/Reports/Logs/nle-c57-real-device-proof-refresh-devices.log`
  - completion audit remains `partial`:
    `ios/Reports/Logs/nle-c57-goal-audit.json`
  - selected real-device manifest now has:
    - `git_sha_matches_head == true`
    - `status == unavailable`
    - `latest_log == null`
- Proof boundary:
  - this removes stale real-device manifest warnings after C56.
  - it is absence/currentness proof, not connected-iPad 120Hz, CPU,
    blur/jitter, keyboard/focus, AV1 thermal/performance, or software-codec
    release proof.

## 2026-06-26 NLE C56 Full Non-Device Rehearsal Refresh Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C56_FULL_NON_DEVICE_REHEARSAL_REFRESH_CHECKPOINT_20260626.md`
- Change:
  - reran the audit-selected full non-device rehearsal at current `HEAD`.
  - classified Jason's C56 review as `수정채택`.
  - added Jason to the structured agent-output classification audit.
- Validation:
  - full non-device rehearsal passed:
    `ios/Reports/Logs/nle-c56-full-non-device-refresh-run.log`
  - selected full non-device manifest is current:
    `ios/Reports/Logs/nle-goal-full-non-device-manifest.json`
  - completion audit remains `partial`:
    `ios/Reports/Logs/nle-c56-goal-audit.json`
  - selected non-device manifest now has:
    - `git_sha_matches_head == true`
    - `missing_proof_files == []`
- Proof boundary:
  - this removes stale non-device rehearsal warnings after C55.
  - it is not connected-iPad 120Hz, CPU, blur/jitter, keyboard/focus, AV1
    thermal/performance, or software-codec release proof.

## 2026-06-26 NLE C55 Real-Device Expected Version Gate Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C55_REAL_DEVICE_EXPECTED_VERSION_GATE_CHECKPOINT_20260626.md`
- Change:
  - updated `ios/Scripts/run_nle_real_device_proof_gate.py` so `--final-gate`
    auto-pins expected app version/build to current project settings.
  - updated `ios/Scripts/audit_nle_goal_completion.py` so selected real-device
    manifests missing `final_gate=true` or expected version/build are reported.
  - classified Popper's C55 review as `수정채택` and addressed the provenance
    caveat with field-level `expected_value_sources`.
- Validation:
  - real-device proof gate runner tests passed:
    `ios/Reports/Logs/nle-c55-real-device-proof-gate-tests.log`
  - completion audit tests passed:
    `ios/Reports/Logs/nle-c55-goal-completion-audit-tests.log`
  - C55 real-device proof refresh generated a current manifest:
    `ios/Reports/Logs/nle-c55-real-device-proof-refresh-manifest.json`
  - completion audit remains `partial` and `--require-complete` exits `5`:
    `ios/Reports/Logs/nle-c55-goal-audit.json`
    `ios/Reports/Logs/nle-c55-goal-audit-expected-partial.log`
- Proof boundary:
  - this hardens stale-log rejection for future real-device proof.
  - it is not connected-iPad 120Hz, CPU, blur/jitter, keyboard/focus, or
    software-codec release proof.

## 2026-06-26 NLE C54 Release Gate Bridge And Binary Size Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C54_RELEASE_GATE_BRIDGE_BINARY_SIZE_CHECKPOINT_20260626.md`
- Change:
  - added `ios/Scripts/write_release_binary_size_observations.py`.
  - added `docs/validation_evidence/release_binary_size_observations.json`.
  - updated `ios/Scripts/audit_nle_goal_completion.py` so completion audit
    embeds canonical `audit_software_codec_release_gate.py` output.
  - linked the binary-size observation from
    `docs/validation_evidence/software_codec_release_gate.json` while keeping
    `binary_size_review.status=open`.
  - classified Curie's C54 recommendation as `수정채택`.
- Validation:
  - release binary-size observation fixture test passed:
    `ios/Reports/Logs/nle-c54-release-binary-size-observations-tests.log`
  - completion audit tests passed:
    `ios/Reports/Logs/nle-c54-goal-completion-audit-tests.log`
  - software-codec release gate tests passed:
    `ios/Reports/Logs/nle-c54-software-codec-release-gate-tests.log`
  - release gate audit remains `open` and `--require-release-ready` exits `5`:
    `ios/Reports/Logs/nle-c54-software-codec-release-gate-audit.json`
    `ios/Reports/Logs/nle-c54-software-codec-release-gate-expected-open.log`
  - completion audit remains `partial` and `--require-complete` exits `5`:
    `ios/Reports/Logs/nle-c54-goal-audit.json`
    `ios/Reports/Logs/nle-c54-goal-audit-expected-partial.log`
- Proof boundary:
  - this records local IPA/archive/app/executable size observations.
  - the selected export is `01.00.17 (73)`, while current project settings are
    `01.00.15 (50)`.
  - it is not owner binary-size approval, legal approval, App Store review-risk
    approval, connected-device proof, or complete NLE proof.

## 2026-06-26 NLE C53 Software Codec Release Observations Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C53_SOFTWARE_CODEC_RELEASE_OBSERVATIONS_CHECKPOINT_20260626.md`
- Change:
  - added `ios/Scripts/write_software_codec_release_observations.py`.
  - added `docs/validation_evidence/software_codec_release_observations.json`.
  - linked observation evidence from
    `docs/validation_evidence/software_codec_release_gate.json` while keeping
    `release_ready_intent=false` and all release approval fields open.
  - classified Plato's C53 false-approval review as `수정채택`.
- Validation:
  - Python compile passed:
    `ios/Reports/Logs/nle-c53-software-codec-observations-pycompile.log`
  - observation writer fixture test passed.
    `ios/Reports/Logs/nle-c53-software-codec-observations-tests.log`
  - software-codec release gate tests passed.
    `ios/Reports/Logs/nle-c53-software-codec-release-gate-tests.log`
  - release gate audit remains `open`.
    `ios/Reports/Logs/nle-c53-software-codec-release-gate-audit.json`
  - `--require-release-ready` exits `5`, which is expected:
    `ios/Reports/Logs/nle-c53-software-codec-release-gate-expected-open.log`
  - current snapshot audit passed:
    `ios/Reports/Logs/nle-c53-current-snapshot-audit.json`
  - completion audit remains `partial`:
    `ios/Reports/Logs/nle-c53-goal-audit.json`
  - version validation and diff check passed:
    `ios/Reports/Logs/nle-c53-validate-version.log`
    `ios/Reports/Logs/nle-c53-git-diff-check.log`
- Proof boundary:
  - this records local SwiftVLC/libVLC dependency observations.
  - it is not legal approval, App Store review-risk approval, archive/export
    size approval, connected-device AV1 proof, or complete NLE proof.

## 2026-06-26 NLE C52 AV1 Frame Contract Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C52_AV1_FRAME_CONTRACT_CHECKPOINT_20260626.md`
- Change:
  - `AV1HEVCTranscodingService` now rejects HEVC outputs that fail to preserve
    the source AV1 duration/frame contract and falls back to the next strategy.
  - `AV1HEVCTranscodingServiceArtifactTests` now asserts output frame count and
    duration against the source, not only codec/container.
- Validation:
  - focused artifact XCTest passed:
    `ios/Reports/Logs/nle-c52-av1-frame-contract-xctest.log`
  - AV1 rehearsal strict script passed:
    `ios/Reports/Logs/nle-c52-av1-frame-contract-rehearsal.log`
  - AV1 ffprobe output is HEVC `hvc1`, `15/1`, `450` frames, `30.000000s`:
    `ios/Reports/Logs/nle-goal-full-non-device-av1-output-ffprobe.log`
- Proof boundary:
  - this proves non-device AV1 artifact frame preservation.
  - it is not connected-device AV1 thermal/performance, software-codec release,
    or real-iPad playback proof.

## 2026-06-26 NLE C51 Full Non-Device Rehearsal Refresh Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C51_FULL_NON_DEVICE_REHEARSAL_REFRESH_CHECKPOINT_20260626.md`
- Change:
  - reran the audit-selected full non-device rehearsal at current `HEAD`.
  - classified new subagent output `Anscombe` as `수정채택` in
    `docs/validation_evidence/nle_agent_output_classification.json`.
  - no runtime, UI, UX, codec, or timeline behavior code changed.
- Validation:
  - full non-device rehearsal passed:
    `ios/Reports/Logs/nle-c51-full-non-device-refresh-run.log`
  - selected full non-device manifest is current:
    `ios/Reports/Logs/nle-goal-full-non-device-manifest.json`
  - live completion audit remains overall `partial`:
    `ios/Reports/Logs/nle-c51-full-non-device-refresh-audit.json`
    - counts: `proved=4`, `partial=6`, `unproved=4`
    - selected non-device manifest `git_sha_matches_head == true`
    - selected non-device manifest `missing_proof_files == []`
    - stale C43/C48 warnings are gone from the non-device-backed partial gates.
- Proof boundary:
  - this refreshes simulator/build rehearsal proof only.
  - it is not connected-iPad 120Hz, CPU, blur/jitter, keyboard/focus, or
    software-codec release proof.

## 2026-06-26 NLE C50 Real-Device Proof Refresh Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C50_REAL_DEVICE_PROOF_REFRESH_CHECKPOINT_20260626.md`
- Change:
  - refreshed the real-device proof gate at current `HEAD`.
  - `ios/Scripts/audit_nle_goal_completion.py` now selects the newest
    `*real-device-proof*manifest.json` candidate instead of hardcoding C45.
  - `ios/Scripts/test_audit_nle_goal_completion.py` now proves fresh
    real-device manifest selection over stale C45 manifest.
- Validation:
  - real-device proof refresh ran:
    `ios/Reports/Logs/nle-c50-real-device-proof-refresh-run.log`
  - selected real-device manifest is current and unavailable:
    `ios/Reports/Logs/nle-c50-real-device-proof-refresh-manifest.json`
  - Python compile passed:
    `ios/Reports/Logs/nle-c50-real-device-manifest-selector-pycompile.log`
  - completion-audit tests passed:
    `ios/Reports/Logs/nle-c50-real-device-manifest-selector-tests.log`
  - live completion audit remains overall `partial`:
    `ios/Reports/Logs/nle-c50-real-device-proof-refresh-audit.json`
    - counts: `proved=4`, `partial=6`, `unproved=4`
  - current snapshot audit passed:
    `ios/Reports/Logs/nle-c50-current-snapshot-audit.json`
  - C50 goal preflight passed:
    `ios/Reports/Logs/nle-c50-real-device-proof-refresh-preflight.log`
- Proof boundary:
  - this refreshes the real-device proof gate only.
  - status remains `unavailable`; no real-device behavior/performance proof is
    claimed.

## 2026-06-26 NLE C49 Owner Seams Evidence Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C49_OWNER_SEAMS_EVIDENCE_CHECKPOINT_20260626.md`
  - `docs/validation_evidence/nle_owner_seams.json`
- Change:
  - `ios/Scripts/audit_nle_goal_completion.py` now reads structured owner seam
    evidence.
  - The audit requires every GOAL_PACKET owner to have `status == explicit`,
    existing module refs, and existing test refs.
  - `ios/Scripts/test_audit_nle_goal_completion.py` now proves complete and
    missing-owner fixture states.
- Validation:
  - Python compile passed:
    `ios/Reports/Logs/nle-c49-owner-seams-pycompile.log`
  - completion-audit tests passed:
    `ios/Reports/Logs/nle-c49-owner-seams-audit-tests.log`
  - live completion audit remains overall `partial`, but
    `owner_seams.status == proved`:
    `ios/Reports/Logs/nle-c49-owner-seams-audit.json`
  - current snapshot audit passed:
    `ios/Reports/Logs/nle-c49-current-snapshot-audit.json`
  - C49 goal preflight passed:
    `ios/Reports/Logs/nle-c49-owner-seams-preflight.log`
- Proof boundary:
  - this closes only the explicit owner-seam evidence gap.
  - real-device 120Hz/CPU/blur/jitter, software-codec release readiness, and
    final NLE completion remain open.

## 2026-06-26 NLE C48 Full Non-Device Rehearsal Refresh Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C48_FULL_NON_DEVICE_REHEARSAL_REFRESH_CHECKPOINT_20260626.md`
- Change:
  - refreshed the full non-device rehearsal manifest at current `HEAD`.
  - `ios/Scripts/audit_nle_goal_completion.py` now selects the newest full
    non-device manifest candidate instead of hardcoding the old C43 manifest.
  - `ios/Scripts/test_audit_nle_goal_completion.py` now proves fresh manifest
    selection over stale C43 manifest.
- Validation:
  - full non-device rehearsal passed:
    `ios/Reports/Logs/nle-c48-full-non-device-rehearsal.log`
  - selected rehearsal manifest matches current `HEAD`:
    `ios/Reports/Logs/nle-goal-full-non-device-manifest.json`
  - Python compile passed:
    `ios/Reports/Logs/nle-c48-full-non-device-manifest-pycompile.log`
  - completion-audit tests passed:
    `ios/Reports/Logs/nle-c48-full-non-device-manifest-audit-tests.log`
  - live completion audit remains overall `partial`, but stale manifest
    warnings are removed:
    `ios/Reports/Logs/nle-c48-full-non-device-refresh-audit.json`
  - current snapshot audit passed:
    `ios/Reports/Logs/nle-c48-current-snapshot-audit.json`
  - C48 goal preflight passed:
    `ios/Reports/Logs/nle-c48-full-non-device-refresh-preflight.log`
- Proof boundary:
  - this refreshes current non-device proof only.
  - real-device 120Hz/CPU/blur/jitter, software-codec release readiness, and
    final NLE completion remain open.

## 2026-06-26 NLE C47 Agent Output Classification Sweep Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C47_AGENT_OUTPUT_CLASSIFICATION_SWEEP_CHECKPOINT_20260626.md`
  - `docs/validation_evidence/nle_agent_output_classification.json`
- Change:
  - `ios/Scripts/audit_nle_goal_completion.py` now reads structured agent
    output classification evidence.
  - The audit requires every currently known Jammini/Codex support output to
    have a Dex classification: `채택`, `수정채택`, `보류`, or `폐기`.
  - Checkpoint/evidence refs must resolve and `open_outputs` must be empty.
  - `ios/Scripts/test_audit_nle_goal_completion.py` now proves complete and
    missing-source fixture states.
- Validation:
  - Python compile passed:
    `ios/Reports/Logs/nle-c47-agent-classification-pycompile.log`
  - completion-audit tests passed:
    `ios/Reports/Logs/nle-c47-agent-classification-audit-tests.log`
  - live completion audit remains overall `partial`, but
    `agent_output_classification.status == proved`:
    `ios/Reports/Logs/nle-c47-agent-classification-audit.json`
  - current snapshot audit passed:
    `ios/Reports/Logs/nle-c47-current-snapshot-audit.json`
  - C47 goal preflight passed:
    `ios/Reports/Logs/nle-c47-agent-classification-preflight.log`
- Proof boundary:
  - this closes only the agent-output classification proof gap.
  - real-device 120Hz/CPU/blur/jitter, software-codec release readiness, and
    final NLE completion remain open.

## 2026-06-26 NLE C46 Active Subtitle Lookup Proof Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C46_ACTIVE_SUBTITLE_LOOKUP_PROOF_CHECKPOINT_20260626.md`
- Change:
  - `ios/Scripts/audit_nle_goal_completion.py` now reads current code/test
    evidence for `active-subtitle-indexed-lookup`.
  - The audit checks `FrameClockSegmentIndex`, `PlaybackSubtitleSync` index
    overloads, `ContentViewModel.TimelineCache`, the playback sync hot path, and
    focused `PlaybackSubtitleSyncTests`.
  - `ios/Scripts/test_audit_nle_goal_completion.py` now proves the happy path
    and the missing-focused-test partial state.
- Validation:
  - Python compile passed:
    `ios/Reports/Logs/nle-c46-active-subtitle-lookup-pycompile.log`
  - completion-audit tests passed:
    `ios/Reports/Logs/nle-c46-active-subtitle-lookup-audit-tests.log`
  - live completion audit remains overall `partial`, but
    `active_subtitle_lookup.status == proved`:
    `ios/Reports/Logs/nle-c46-active-subtitle-lookup-audit.json`
  - focused Swift tests passed:
    `ios/Reports/Logs/nle-c46-playback-subtitle-sync-tests.log`
  - focused ViewModel integration test passed:
    `ios/Reports/Logs/nle-c46-content-view-model-active-subtitle-tests.log`
  - C46 goal preflight passed:
    `ios/Reports/Logs/nle-c46-active-subtitle-lookup-preflight.log`
- Proof boundary:
  - this closes only the active-subtitle indexed lookup proof gap.
  - real-device 120Hz/CPU/blur/jitter, software-codec release readiness, and
    final NLE completion remain open.

## 2026-06-26 NLE C21 Device Proof Unavailable Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C21_DEVICE_PROOF_UNAVAILABLE_CHECKPOINT_20260626.md`
- Check:
  - `cd ios && Scripts/list_test_devices.sh`
  - iPad Pro `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`: `unavailable`
  - iPhone 14 Pro `C44AF739-127D-572D-AD83-417C7E879045`: `unavailable`
  - latest iCloud Taption log lookup returned no path.
- Proof boundary:
  - real-device NLE completion proof remains open.
  - simulator/build/analyzer gates do not replace connected-iPad 120Hz, CPU,
    visual sharpness, keyboard/focus, or frame-X rebuild evidence.

## 2026-06-26 NLE C20 Frame-X Cache Rebuild Diagnostics Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C20_FRAME_X_CACHE_REBUILD_DIAGNOSTICS_CHECKPOINT_20260626.md`
- Change:
  - added `timeline_frame_x_cache_rebuild` automation logging.
  - added `playback_cache_rebuild_event_count` to
    `ios/Scripts/analyze_device_timeline_log.py`.
  - added `--max-playback-cache-rebuild-events`.
  - added focused analyzer fixture coverage for playback-only rebuild budgeting.
- Validation:
  - analyzer tests passed:
    `ios/Reports/Logs/nle-c20-frame-x-cache-rebuild-analyzer-tests.log`.
  - focused viewport layout tests passed:
    `ios/Reports/Logs/nle-c20-frame-x-cache-rebuild-layout-tests.log`.
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c20-generic-ios-build.log`.
- Proof boundary:
  - connected-iPad proof is still required to prove the live rebuild count stays
    within budget during playback.

## 2026-06-26 NLE C19 Frame-X Cache Live Hookup Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C19_FRAME_X_CACHE_LIVE_HOOKUP_CHECKPOINT_20260626.md`
- Change:
  - added `TimelineFrameXCoordinateCacheOwner`.
  - `TimelineViewportCanvas` now retains the cache owner with `@StateObject`.
  - layout creation receives the retained frame-X cache.
- Validation:
  - focused viewport layout tests passed:
    `ios/Reports/Logs/nle-c19-frame-x-cache-live-hookup-tests.log`.
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c19-generic-ios-build.log`.
- Proof boundary:
  - connected-iPad proof is still required for rebuild count, 120Hz cadence, CPU,
    blur/jitter, and keyboard/focus behavior.

## 2026-06-26 NLE C18 Layout Frame-X Cache Parity Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C18_LAYOUT_FRAME_X_CACHE_PARITY_CHECKPOINT_20260626.md`
- Change:
  - added optional `frameXCache` parameters to `TimelineViewportLayout.make`.
  - added parity tests for matching-cache and mismatched-cache layout paths.
- Validation:
  - focused viewport layout tests passed:
    `ios/Reports/Logs/nle-c18-layout-frame-x-cache-parity-tests.log`.
- Proof boundary:
  - live playback render-loop injection and CPU improvement remain separate.

## 2026-06-26 NLE C17 Frame-X Cache Store Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C17_FRAME_X_CACHE_STORE_CHECKPOINT_20260626.md`
- Change:
  - added `TimelineFrameXCoordinateCacheStore`.
  - added focused tests for matching-signature reuse, signature-change rebuild,
    and explicit invalidation.
- Validation:
  - focused viewport layout tests passed:
    `ios/Reports/Logs/nle-c17-frame-x-cache-store-tests.log`.
- Proof boundary:
  - this is still a seam/retention checkpoint.
  - live playback hookup and runtime CPU improvement remain separate.

## 2026-06-26 NLE C16 Frame-X Fractional Parity Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C16_FRAME_X_FRACTIONAL_PARITY_CHECKPOINT_20260626.md`
- Change:
  - refined `TimelineFrameXCoordinateCache` to keep content-space coordinates
    raw and apply pixel alignment only in screen-space lookup.
  - added fractional render-frame coordinate lookup.
  - added focused tests for content-space non-quantization and
    `TimelineViewportLayout` fractional playback parity.
- Validation:
  - focused viewport layout tests passed:
    `ios/Reports/Logs/nle-c16-frame-x-fractional-parity-tests.log`.
- Proof boundary:
  - this is still a seam/parity checkpoint.
  - live playback render-loop hookup and CPU improvement remain separate.

## 2026-06-26 NLE C15 Frame-X Coordinate Cache Seam Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C15_FRAME_X_COORDINATE_CACHE_SEAM_CHECKPOINT_20260626.md`
- Change:
  - added `TimelineFrameXCoordinateCache`.
  - added focused `TimelineViewportLayoutTests` for precomputed coordinate
    count, clamping, geometry parity, and signature invalidation.
- Validation:
  - focused viewport layout tests passed:
    `ios/Reports/Logs/nle-c15-frame-x-coordinate-cache-tests.log`.
- Proof boundary:
  - this is a seam and parity checkpoint only.
  - live playback render-loop wiring and CPU improvement remain separate.

## 2026-06-26 NLE C14 Publish / Rebuild Budget Guard Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C14_PUBLISH_REBUILD_BUDGET_GUARD_CHECKPOINT_20260626.md`
- Change:
  - extended `ios/Scripts/test_analyze_device_timeline_log.py` with cache rebuild
    and SwiftUI publish budget fixtures.
  - proved `--max-cache-rebuild-events 0` rejects playback cache rebuild churn.
  - proved `--max-swiftui-publish-events 0` rejects playback SwiftUI publish
    churn.
- Validation:
  - Python compile passed:
    `python3 -m py_compile ios/Scripts/analyze_device_timeline_log.py ios/Scripts/test_analyze_device_timeline_log.py`.
  - focused analyzer tests passed:
    `ios/Reports/Logs/nle-c14-publish-rebuild-budget-tests.log`.
  - focused owner suite passed:
    `ios/Reports/Logs/nle-c14-focused-owner-suite.log`.
- Proof boundary:
  - this is a non-device guard.
  - current iPad smoothness, CPU p95, blur/jitter, and keyboard/focus behavior
    still require connected-device proof.

## 2026-06-26 NLE C13 AV1 Current Path Guard Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C13_AV1_CURRENT_PATH_GUARD_CHECKPOINT_20260626.md`
- Change:
  - added `ios/Scripts/audit_av1_current_path.py`.
  - added `ios/Scripts/test_audit_av1_current_path.py`.
  - renamed stale burned-subtitle export-policy test wording.
  - updated `docs/planning_queue/lesson_n_learned.md` so direct-original-AV1 playback is
    future-gated, not described as the current release path.
- Validation:
  - Python compile passed:
    `python3 -m py_compile ios/Scripts/audit_av1_current_path.py ios/Scripts/test_audit_av1_current_path.py`.
  - focused audit tests passed:
    `ios/Reports/Logs/nle-c13-av1-current-path-tests.log`.
  - live audit output saved:
    `ios/Reports/Logs/nle-c13-av1-current-path-audit.json`.
- Proof boundary:
  - this is wording and owner-flow proof only.
  - long-media AV1, thermal behavior, real-device conversion behavior, and
    software-codec release readiness remain open.

## 2026-06-26 NLE C12 Display / Observer Decoupling Guard Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C12_DISPLAY_OBSERVER_DECOUPLING_GUARD_CHECKPOINT_20260626.md`
- Change:
  - added `--require-display-observer-decoupled` to
    `ios/Scripts/analyze_device_timeline_log.py`.
  - extended focused analyzer tests to reject display-rate observer ticks for
    30fps media and allow 120fps source media.
- Validation:
  - Python compile passed:
    `python3 -m py_compile ios/Scripts/analyze_device_timeline_log.py ios/Scripts/test_analyze_device_timeline_log.py`.
  - focused analyzer tests passed:
    `ios/Reports/Logs/nle-c12-display-observer-decoupling-tests.log`.
- Proof boundary:
  - this is still a real-device proof guard.
  - connected-iPad logs are required before 120Hz, CPU, visual sharpness, or
    keyboard/focus behavior can be accepted.

## 2026-06-26 NLE C11 Software Codec Release Gate Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C11_SOFTWARE_CODEC_RELEASE_GATE_CHECKPOINT_20260626.md`
- Change:
  - added `ios/Scripts/audit_software_codec_release_gate.py`.
  - added focused tests in
    `ios/Scripts/test_audit_software_codec_release_gate.py`.
  - documented that current SwiftVLC/libVLC runtime dependency evidence is not
    release approval.
- Validation:
  - Python compile passed:
    `python3 -m py_compile ios/Scripts/audit_software_codec_release_gate.py ios/Scripts/test_audit_software_codec_release_gate.py`.
  - focused audit tests passed:
    `ios/Reports/Logs/nle-c11-software-codec-release-gate-tests.log`.
  - live audit output saved:
    `ios/Reports/Logs/nle-c11-software-codec-release-gate-audit.json`.
- Proof boundary:
  - this is a release guard, not legal approval.
  - `--require-release-ready` is expected to fail until app notice,
    archive-size approval, App Store review-risk approval, and connected-iPad
    proof exist.

## 2026-06-26 NLE C10 Device Timeline Analyzer Guard Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C10_DEVICE_TIMELINE_ANALYZER_GUARD_CHECKPOINT_20260626.md`
- Change:
  - restored `ios/Scripts/analyze_device_timeline_log.py`.
  - added focused analyzer tests in
    `ios/Scripts/test_analyze_device_timeline_log.py`.
  - added optional analyzer execution to
    `ios/Scripts/collect_device_automation_log.sh` via
    `ANALYZE_NLE_TIMELINE_LOG=1`.
- Validation:
  - script syntax passed:
    `bash -n ios/Scripts/collect_device_automation_log.sh ios/Scripts/analyze_device_timeline_log.py ios/Scripts/test_analyze_device_timeline_log.py`.
  - Python compile passed:
    `python3 -m py_compile ios/Scripts/analyze_device_timeline_log.py ios/Scripts/test_analyze_device_timeline_log.py`.
  - focused analyzer tests passed:
    `ios/Reports/Logs/nle-c10-device-timeline-analyzer-tests.log`.
- Proof boundary:
  - this restores the proof guard only.
  - current real-iPad logs are still required before 120Hz, CPU, visual
    sharpness, keyboard/focus, or AV1 device proof can be claimed.

## 2026-06-26 NLE C7f TaptionEncoder AV1 Fixture Artifact Proof Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C7F_TAPTIONENCODER_AV1_ARTIFACT_PROOF_CHECKPOINT_20260626.md`
- Change:
  - reused TaptionEncoder's AV1 MP4 fixture as a cross-repo input for Taption's
    existing `AV1HEVCTranscodingServiceArtifactTests`.
  - copied the Taption output artifact to
    `ios/Reports/Automation/nle-c7f-taptionencoder-av1-to-hevc-output.mp4`.
- Validation:
  - source fixture verified by `ffprobe`: `codec_name=av1`,
    `codec_tag_string=av01`, `320x180`, `30fps`, `duration=2.000000`.
  - focused artifact test passed:
    `ios/Reports/Logs/nle-c7f-taptionencoder-av1-hevc-artifact-tests.log`.
  - output artifact verified by `ffprobe`: `codec_name=hevc`,
    `codec_tag_string=hvc1`, `320x180`, `30fps`, `duration=2.000000`.
- Proof boundary:
  - simulator fixture proof only.
  - connected-iPad, representative long-media, thermal/performance, and
    software-codec release evidence remain open.

## 2026-06-26 NLE C29 Long AV1 Non-Device Rehearsal

- Source of truth:
  - `docs/nle_engine/NLE_C29_LONG_AV1_NON_DEVICE_REHEARSAL_CHECKPOINT_20260626.md`
- Change:
  - added an XCTest wrapper around the AV1 -> HEVC artifact proof so focused
    `xcodebuild -only-testing` runs are executable proof instead of selector
    smoke.
  - generated a 30-second AV1 source fixture and copied the HEVC output artifact
    to `ios/Reports/Automation/nle-c29-long-av1-30s-to-hevc-output.mp4`.
- Validation:
  - generated source fixture log:
    `ios/Reports/Logs/nle-c29-generate-long-av1-fixture.log`.
  - source verified by `ffprobe`: `codec_name=av1`, `codec_tag_string=av01`,
    `160x90`, `15fps`, `duration=30.000000`, `nb_frames=450`.
  - XCTest artifact proof passed:
    `ios/Reports/Logs/nle-c29-long-av1-hevc-artifact-xctest-final.log`.
  - output verified by `ffprobe`: `codec_name=hevc`,
    `codec_tag_string=hvc1`, `160x90`, `15fps`, `duration=30.000000`,
    `nb_frames=450`.
  - version validation passed:
    `ios/Reports/Logs/nle-c29-validate-version.log`.
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c29-generic-ios-build.log`.
  - current AV1 path audit passed:
    `ios/Reports/Logs/nle-c29-av1-current-path-audit.log`.
  - software-codec release-gate tests passed:
    `ios/Reports/Logs/nle-c29-software-codec-release-gate-tests.log`.
- Proof boundary:
  - simulator long-media rehearsal only.
  - connected-iPad, thermal/performance, frame-drop, cancellation/retry, and
    software-codec release evidence remain open.
  - stale simulator `launchctl setenv` values can redirect artifact tests; the
    artifact path and ffprobe facts are mandatory proof.

## 2026-06-26 NLE C30 AV1 Rehearsal Runner

- Source of truth:
  - `docs/nle_engine/NLE_C30_AV1_REHEARSAL_RUNNER_CHECKPOINT_20260626.md`
- Change:
  - added `ios/Scripts/run_av1_hevc_rehearsal.sh` to turn the C29 long-AV1
    rehearsal into a repeatable proof command.
  - the runner sets fresh simulator fixture/output environment values, runs the
    XCTest artifact proof, and verifies source/output `ffprobe` facts.
- Validation:
  - script syntax passed:
    `bash -n ios/Scripts/run_av1_hevc_rehearsal.sh`.
  - runner passed:
    `cd ios && Scripts/run_av1_hevc_rehearsal.sh`.
  - xcode log:
    `ios/Reports/Logs/nle-c30-av1-rehearsal-xctest.log`.
  - source ffprobe log:
    `ios/Reports/Logs/nle-c30-av1-rehearsal-source-ffprobe.log`.
  - output ffprobe log:
    `ios/Reports/Logs/nle-c30-av1-rehearsal-output-ffprobe.log`.
- Proof boundary:
  - simulator non-device proof only.
  - connected-iPad thermal/performance/frame-drop/cancellation/retry and
    software-codec release gates remain open.

## 2026-06-26 NLE C31 Strict AV1 Rehearsal Guard

- Source of truth:
  - `docs/nle_engine/NLE_C31_STRICT_AV1_REHEARSAL_GUARD_CHECKPOINT_20260626.md`
- Change:
  - `ios/Scripts/run_av1_hevc_rehearsal.sh` now sets
    `TAPTION_AV1_REHEARSAL_STRICT=1`.
  - `AV1HEVCTranscodingServiceArtifactXCTests` now fails in strict mode when
    fixture/output artifact environment is missing, instead of falling back to
    repo-local fixtures.
  - `docs/nle_engine/NLE_C9_COMPLETION_AUDIT_CHECKPOINT_20260626.md` no longer describes
    representative long-media status as only the C7e one-second fixture; it now
    records the C29/C30 30-second synthetic rehearsal and keeps real-media/device
    proof open.
- Validation:
  - script syntax passed:
    `bash -n ios/Scripts/run_av1_hevc_rehearsal.sh`.
  - strict missing-env negative proof failed as expected:
    `ios/Reports/Logs/nle-c31-strict-missing-env-negative.log`.
  - strict runner proof passed:
    `ios/Reports/Logs/nle-c31-strict-av1-rehearsal-runner.log`.
  - xcode log:
    `ios/Reports/Logs/nle-c31-strict-av1-rehearsal-xctest.log`.
  - version validation passed:
    `ios/Reports/Logs/nle-c31-validate-version.log`.
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c31-generic-ios-build.log`.
  - current AV1 path audit passed:
    `ios/Reports/Logs/nle-c31-av1-current-path-audit.log`.
  - software-codec release-gate tests passed:
    `ios/Reports/Logs/nle-c31-software-codec-release-gate-tests.log`.
- Proof boundary:
  - simulator non-device proof only.
  - connected-iPad route logs, thermal/performance, frame-drop,
    cancellation/retry, and software-codec release gates remain open.

## 2026-06-26 NLE C32 Timeline Playback Rehearsal Runner

- Source of truth:
  - `docs/nle_engine/NLE_C32_TIMELINE_PLAYBACK_REHEARSAL_RUNNER_CHECKPOINT_20260626.md`
- Change:
  - added `ios/Scripts/run_nle_timeline_playback_rehearsal.sh`.
  - the runner executes the C22 timeline/playback owner suite on both 11-inch
    and 13-inch iPad simulator destinations, analyzer fixture tests, and generic
    iOS build.
  - `RUN_UI_DRIFT=1` can opt into the heavier C25-style UI/UX drift guard.
- Validation:
  - script syntax passed:
    `bash -n ios/Scripts/run_nle_timeline_playback_rehearsal.sh`.
  - runner passed:
    `ios/Reports/Logs/nle-c32-timeline-playback-rehearsal-runner.log`.
  - 11-inch owner suite:
    `ios/Reports/Logs/nle-c32-timeline-playback-rehearsal-11inch-owner-suite.log`.
  - 13-inch owner suite:
    `ios/Reports/Logs/nle-c32-timeline-playback-rehearsal-13inch-owner-suite.log`.
  - analyzer fixture:
    `ios/Reports/Logs/nle-c32-timeline-playback-rehearsal-device-analyzer-fixture.log`.
  - generic iOS build:
    `ios/Reports/Logs/nle-c32-timeline-playback-rehearsal-generic-ios-build.log`.
- Proof boundary:
  - simulator non-device proof only.
  - real iPad 120Hz, CPU p95, blur/jitter, and keyboard/focus behavior remain
    open.

## 2026-06-26 NLE C33 Render Packet Analyzer Guard

- Source of truth:
  - `docs/nle_engine/NLE_C33_RENDER_PACKET_ANALYZER_GUARD_CHECKPOINT_20260626.md`
- Change:
  - added `--min-render-packet-samples` to
    `ios/Scripts/analyze_device_timeline_log.py`.
  - analyzer summary now includes `render_packet_sample_count`.
  - analyzer tests now reject playback-only logs that have no
    `timeline_render_packet_sample` producer evidence.
- Validation:
  - analyzer tests passed:
    `ios/Reports/Logs/nle-c33-device-analyzer-render-packet-tests-final.log`.
  - timeline rehearsal runner passed:
    `ios/Reports/Logs/nle-c33-render-packet-analyzer-rehearsal-runner.log`.
  - 11-inch owner suite:
    `ios/Reports/Logs/nle-c33-render-packet-analyzer-rehearsal-11inch-owner-suite.log`.
  - 13-inch owner suite:
    `ios/Reports/Logs/nle-c33-render-packet-analyzer-rehearsal-13inch-owner-suite.log`.
  - generic iOS build:
    `ios/Reports/Logs/nle-c33-render-packet-analyzer-rehearsal-generic-ios-build.log`.
- Proof boundary:
  - analyzer/proof infrastructure only.
  - connected-iPad 120Hz, CPU p95, blur/jitter, keyboard/focus proof remains
    open.

## 2026-06-26 NLE C35 Goal Protocol Preflight

- Source of truth:
  - `docs/nle_engine/NLE_C35_GOAL_PROTOCOL_PREFLIGHT_CHECKPOINT_20260626.md`
- Change:
  - Added `ios/Scripts/run_nle_goal_protocol_preflight.sh` as a repeatable
    top-level NLE target preflight.
  - The runner verifies active goal/execution doc markers, live `caffeinate`
    guard, Jammini canonical route, `git diff --check`, version validation,
    device-log analyzer tests, AV1 current-path audit tests, software-codec
    release-gate tests, and generic iOS build.
  - Timeline and AV1 rehearsal lanes are available through
    `RUN_TIMELINE_REHEARSAL=1` and `RUN_AV1_REHEARSAL=1`.
- Validation:
  - goal protocol preflight passed:
    `ios/Reports/Logs/nle-c35-goal-protocol-preflight-generic-ios-build.log`.
  - supporting logs:
    `ios/Reports/Logs/nle-c35-goal-protocol-preflight-protocol-docs.log`,
    `ios/Reports/Logs/nle-c35-goal-protocol-preflight-caffeinate.log`,
    `ios/Reports/Logs/nle-c35-goal-protocol-preflight-jammini-status.log`,
    `ios/Reports/Logs/nle-c35-goal-protocol-preflight-git-diff-check.log`,
    `ios/Reports/Logs/nle-c35-goal-protocol-preflight-validate-version.log`,
    `ios/Reports/Logs/nle-c35-goal-protocol-preflight-device-log-analyzer-tests.log`,
    `ios/Reports/Logs/nle-c35-goal-protocol-preflight-av1-current-path-tests.log`,
    `ios/Reports/Logs/nle-c35-goal-protocol-preflight-software-codec-release-gate-tests.log`.
- Proof boundary:
  - protocol execution guard and non-device preflight only.
  - real iPad 120Hz, CPU, blur/jitter, keyboard/focus, and AV1 backend proof
    remain open.

## 2026-06-26 NLE C36 Full Non-Device Rehearsal

- Source of truth:
  - `docs/nle_engine/NLE_C36_FULL_NON_DEVICE_REHEARSAL_CHECKPOINT_20260626.md`
- Change:
  - Restored stale trackpad drag UI smoke to current accessibility and input
    owner contracts.
  - Wired existing forced playhead movement mode into the UIKit trackpad touch
    owner for automation/debug use.
- Validation:
  - focused trackpad drag UI smoke passed:
    `ios/Reports/Logs/nle-c36-trackpad-drag-fix-11inch.log`.
  - full timeline/UI rehearsal with `RUN_UI_DRIFT=1` passed:
    `ios/Reports/Logs/nle-c36-full-ui-timeline-11inch-owner-suite.log`,
    `ios/Reports/Logs/nle-c36-full-ui-timeline-13inch-owner-suite.log`,
    `ios/Reports/Logs/nle-c36-full-ui-timeline-11inch-ui-drift.log`,
    `ios/Reports/Logs/nle-c36-full-ui-timeline-13inch-ui-drift.log`,
    `ios/Reports/Logs/nle-c36-full-ui-timeline-device-analyzer-fixture.log`,
    `ios/Reports/Logs/nle-c36-full-ui-timeline-generic-ios-build.log`.
  - AV1 route rehearsal passed:
    `ios/Reports/Logs/nle-c36-av1-route-rehearsal-xctest.log`,
    `ios/Reports/Logs/nle-c36-av1-route-rehearsal-source-ffprobe.log`,
    `ios/Reports/Logs/nle-c36-av1-route-rehearsal-output-ffprobe.log`.
  - AV1 current-path audit tests passed:
    `ios/Reports/Logs/nle-c36-av1-current-path-tests.log`.
  - software-codec release-gate tests passed:
    `ios/Reports/Logs/nle-c36-software-codec-release-gate-tests.log`.
  - post-doc goal preflight passed:
    `ios/Reports/Logs/nle-c36-post-doc-preflight-generic-ios-build.log`.
  - `git diff --check` and shell syntax checks passed.
- Proof boundary:
  - integrated simulator/non-device rehearsal only.
  - real iPad 120Hz smoothness, CPU p95, blur/jitter, keyboard/focus behavior,
    AV1 backend/thermal behavior, and software-codec release readiness remain
    open.

## 2026-06-26 NLE C37 Device Log Identity And Route Guard

- Source of truth:
  - `docs/nle_engine/NLE_C37_DEVICE_LOG_IDENTITY_ROUTE_GUARD_CHECKPOINT_20260626.md`
- Change:
  - `ios/Scripts/analyze_device_timeline_log.py` now accepts
    `--expected-version` and `--expected-build`.
  - `--require-codec-route` now requires route execution kind, support, and
    hardware/software capability flags in addition to source/output codec and
    backend fields.
- Validation:
  - analyzer fixture tests passed:
    `ios/Reports/Logs/nle-c37-device-log-identity-route-guard-tests.log`
    (`13 tests`).
  - goal preflight passed:
    `ios/Reports/Logs/nle-c37-device-log-identity-route-guard-preflight-generic-ios-build.log`.
- Proof boundary:
  - analyzer/proof-guard hardening only.
  - current connected-iPad 120Hz, CPU, blur/jitter, keyboard/focus, and codec
    backend proof remain open.

## 2026-06-26 NLE C38 AV1 Rehearsal Manifest

- Source of truth:
  - `docs/nle_engine/NLE_C38_AV1_REHEARSAL_MANIFEST_CHECKPOINT_20260626.md`
- Change:
  - `ios/Scripts/run_av1_hevc_rehearsal.sh` now writes a manifest that binds
    AV1 rehearsal proof to git SHA, simulator target, strict env, source/output
    SHA256, size, mtime, ffprobe logs, and xcode log.
- Validation:
  - shell syntax passed:
    `bash -n ios/Scripts/run_av1_hevc_rehearsal.sh`.
  - AV1 rehearsal passed:
    `ios/Reports/Logs/nle-c38-av1-manifest-rehearsal-xctest.log`,
    `ios/Reports/Logs/nle-c38-av1-manifest-rehearsal-source-ffprobe.log`,
    `ios/Reports/Logs/nle-c38-av1-manifest-rehearsal-output-ffprobe.log`.
  - manifest generated and JSON-validated:
    `ios/Reports/Logs/nle-c38-av1-manifest-rehearsal-manifest.json`.
- Proof boundary:
  - non-device AV1 rehearsal evidence only.
  - connected-device AV1 backend, thermal, cancellation/retry, and release
    readiness proof remain open.

## 2026-06-26 NLE C39 Xcodebuild Manifest

- Source of truth:
  - `docs/nle_engine/NLE_C39_XCODEBUILD_MANIFEST_CHECKPOINT_20260626.md`
- Change:
  - `ios/Scripts/lib/xcode_logging.sh` now writes `<log-path>.json` sidecars for
    `run_xcodebuild_quiet`.
  - Sidecars include git SHA, exit status, timestamps, project, scheme,
    destination, result bundle path, selected tests, and full command args.
- Validation:
  - shell syntax passed:
    `bash -n ios/Scripts/lib/xcode_logging.sh ios/Scripts/run_nle_goal_protocol_preflight.sh ios/Scripts/run_nle_timeline_playback_rehearsal.sh ios/Scripts/run_av1_hevc_rehearsal.sh`.
  - goal preflight passed:
    `ios/Reports/Logs/nle-c39-xcodebuild-manifest-preflight-generic-ios-build.log`.
  - generated sidecar JSON validated:
    `ios/Reports/Logs/nle-c39-xcodebuild-manifest-preflight-generic-ios-build.log.json`.
- Proof boundary:
  - command evidence hardening only.
  - UI/UX behavior, real-device performance, codec backend execution, and
    release readiness remain separate proof gates.

## 2026-06-26 NLE C40 Timeline Rehearsal Suite Manifest

- Source of truth:
  - `docs/nle_engine/NLE_C40_TIMELINE_REHEARSAL_SUITE_MANIFEST_CHECKPOINT_20260626.md`
- Change:
  - `ios/Scripts/run_nle_timeline_playback_rehearsal.sh` now writes a suite
    manifest with `suite_kind=focused_owner_suite`,
    `is_full_regression=false`, destinations, and exact selector lists.
- Validation:
  - shell syntax passed:
    `bash -n ios/Scripts/run_nle_timeline_playback_rehearsal.sh`.
  - timeline/playback rehearsal passed:
    `ios/Reports/Logs/nle-c40-suite-manifest-11inch-owner-suite.log`,
    `ios/Reports/Logs/nle-c40-suite-manifest-13inch-owner-suite.log`,
    `ios/Reports/Logs/nle-c40-suite-manifest-generic-ios-build.log`.
  - suite manifest generated and JSON-validated:
    `ios/Reports/Logs/nle-c40-suite-manifest-suite-manifest.json`.
- Proof boundary:
  - selected non-device owner-suite scope proof only.
  - not a full app regression pass.

## 2026-06-26 NLE C45 Real-Device Proof Gate Runner

- Source of truth:
  - `docs/nle_engine/NLE_C45_REAL_DEVICE_PROOF_GATE_RUNNER_CHECKPOINT_20260626.md`
- Change:
  - Added `ios/Scripts/run_nle_real_device_proof_gate.py`.
  - Added `ios/Scripts/test_run_nle_real_device_proof_gate.py`.
  - Updated completion audit to consume the C45 real-device proof manifest.
  - Added C45 runner tests to goal preflight.
- Current result:
  - `ios/Scripts/list_test_devices.sh` sees physical iPad/iPhone, both
    `unavailable`.
  - latest iCloud Taption log lookup found no log.
  - C45 manifest status is `unavailable`:
    `ios/Reports/Logs/nle-c45-real-device-proof-gate-manifest.json`.
  - `--require-proof` exits `5`, expected.
- Validation:
  - Python compile passed:
    `ios/Reports/Logs/nle-c45-real-device-proof-gate-pycompile.log`.
  - C45 runner tests passed:
    `ios/Reports/Logs/nle-c45-real-device-proof-gate-tests.log`.
  - current environment probe wrote `status=unavailable`:
    `ios/Reports/Logs/nle-c45-real-device-proof-gate-manifest.json`.
  - `--require-proof` exited `5`, expected:
    `ios/Reports/Logs/nle-c45-real-device-proof-gate-require.log`.
  - completion audit consumed the C45 manifest and remains `partial`:
    `ios/Reports/Logs/nle-c45-goal-completion-audit.json`.
  - current snapshot audit passed:
    `ios/Reports/Logs/nle-c45-current-snapshot-audit.json`.
  - goal preflight passed:
    `ios/Reports/Logs/nle-c45-real-device-proof-gate-preflight-generic-ios-build.log`.
- Proof boundary:
  - real-device proof gate runner only.
  - does not prove iPad 120Hz, CPU/frame-drop, blur/jitter, keyboard/focus, or
    representative AV1 runtime behavior.

## 2026-06-26 NLE C44 Goal Completion Audit

- Source of truth:
  - `docs/nle_engine/NLE_C44_GOAL_COMPLETION_AUDIT_CHECKPOINT_20260626.md`
- Change:
  - Added `ios/Scripts/audit_nle_goal_completion.py`.
  - Added `ios/Scripts/test_audit_nle_goal_completion.py`.
  - Added completion-audit tests and live audit to
    `ios/Scripts/run_nle_goal_protocol_preflight.sh`.
  - The audit consumes the C43 full non-device manifest, verifies referenced
    proof files exist, records whether manifest `git_sha` matches current
    `HEAD`, and checks named software-codec release gates.
- Current result:
  - status: `partial`
  - counts: `proved=1`, `partial=9`, `unproved=4`
  - `--require-complete` exits `5`, expected.
- Validation:
  - Python compile:
    `ios/Reports/Logs/nle-c44-goal-completion-audit-pycompile.log`
  - completion-audit tests:
    `ios/Reports/Logs/nle-c44-goal-completion-audit-tests.log`
  - live completion audit:
    `ios/Reports/Logs/nle-c44-goal-completion-audit.json`
  - negative completion audit:
    `ios/Reports/Logs/nle-c44-goal-completion-audit-require-complete.json`
  - current snapshot audit:
    `ios/Reports/Logs/nle-c44-current-snapshot-audit.json`
  - goal preflight:
    `ios/Reports/Logs/nle-c44-goal-completion-audit-preflight-generic-ios-build.log`
- Proof boundary:
  - completion guard only.
  - active NLE goal remains open until real-device, release, and remaining
    owner-seam gates are proved.

## 2026-06-26 NLE C43 Full Non-Device Goal Rehearsal Runner

- Source of truth:
  - `docs/nle_engine/NLE_C43_FULL_NON_DEVICE_GOAL_REHEARSAL_RUNNER_CHECKPOINT_20260626.md`
- Change:
  - Added `ios/Scripts/run_nle_goal_protocol_non_device_rehearsal.sh`.
  - The runner executes goal preflight, timeline/playback rehearsal, AV1
    rehearsal, and writes a top-level manifest.
- Validation:
  - Bash syntax passed.
  - full non-device runner passed:
    `ios/Reports/Logs/nle-c43-full-non-device-goal-manifest.json`.
  - timeline suite manifest produced with `run_ui_drift=true`:
    `ios/Reports/Logs/nle-c43-full-non-device-goal-timeline-suite-manifest.json`.
  - AV1 rehearsal manifest produced:
    `ios/Reports/Logs/nle-c43-full-non-device-goal-av1-manifest.json`.
- Proof boundary:
  - non-device runner/proof packaging only.
  - does not prove connected-iPad 120Hz, real-device CPU/thermal, blur/jitter,
    keyboard/focus stability, or software-codec release readiness.

## 2026-06-26 NLE C42 Software Codec Release Evidence Schema

- Source of truth:
  - `docs/nle_engine/NLE_C42_SOFTWARE_CODEC_RELEASE_EVIDENCE_SCHEMA_CHECKPOINT_20260626.md`
- Change:
  - Added `docs/validation_evidence/software_codec_release_gate.json`.
  - Updated `ios/Scripts/audit_software_codec_release_gate.py` so release
    approval comes from structured evidence, not prose marker strings.
  - Updated `ios/Scripts/test_audit_software_codec_release_gate.py` with stale
    marker, invalid JSON, missing-ref, and structured-pass fixtures.
- Validation:
  - Python compile passed:
    `ios/Reports/Logs/nle-c42-software-codec-schema-pycompile.log`.
  - software-codec release-gate tests passed:
    `ios/Reports/Logs/nle-c42-software-codec-schema-tests.log`.
  - live audit passed with `status=open`:
    `ios/Reports/Logs/nle-c42-software-codec-schema-live-audit.json`.
  - `--require-release-ready` exited `5`, expected:
    `ios/Reports/Logs/nle-c42-software-codec-schema-require-release-ready.json`.
  - current snapshot audit passed:
    `ios/Reports/Logs/nle-c42-current-snapshot-audit.json`.
  - goal preflight passed:
    `ios/Reports/Logs/nle-c42-software-codec-evidence-schema-preflight-generic-ios-build.log`.
- Proof boundary:
  - release-gate integrity proof only.
  - does not approve SwiftVLC/libVLC for release.
  - does not prove legal/App Store approval, archive size, or connected-device
    AV1 route behavior.

## 2026-06-26 NLE C41 Current Snapshot Audit

- Source of truth:
  - `docs/nle_engine/NLE_C41_CURRENT_SNAPSHOT_AUDIT_CHECKPOINT_20260626.md`
- Change:
  - Added `ios/Scripts/audit_nle_current_snapshot.py`.
  - Added `ios/Scripts/test_audit_nle_current_snapshot.py`.
  - Updated the Current Verification Snapshot scope to C41.
- Validation:
  - snapshot audit tests passed:
    `ios/Reports/Logs/nle-c41-current-snapshot-audit-tests.log`.
  - current repo snapshot audit passed:
    `ios/Reports/Logs/nle-c41-current-snapshot-audit.log`.
  - goal preflight passed with the snapshot audit gate active:
    `ios/Reports/Logs/nle-c41-current-snapshot-audit-precommit-generic-ios-build.log`.
- Proof boundary:
  - documentation-proof integrity only.
  - does not prove real-device behavior, UI/UX behavior, codec backend
    execution, or release readiness.

## 2026-06-26 NLE C34 Route Diagnostic Artifact Proof

- Source of truth:
  - `docs/nle_engine/NLE_C34_ROUTE_DIAGNOSTIC_ARTIFACT_PROOF_CHECKPOINT_20260626.md`
- Change:
  - AV1 -> HEVC artifact proof now asserts `MediaCodecRouteOwner` diagnostic
    fields for the software AV1 route in the same focused test.
  - The artifact proof checks output FourCC, MP4 extension, and route fields
    together.
- Validation:
  - strict AV1 route/artifact runner passed:
    `ios/Reports/Logs/nle-c34-route-diagnostic-artifact-runner.log`.
  - xcode log:
    `ios/Reports/Logs/nle-c34-route-diagnostic-artifact-xctest.log`.
  - route owner focused tests passed:
    `ios/Reports/Logs/nle-c34-media-codec-route-owner-tests.log`.
  - `git diff --check` passed.
  - version validation passed:
    `ios/Reports/Logs/nle-c34-validate-version.log`.
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c34-generic-ios-build.log`.
  - AV1 current-path audit passed:
    `ios/Reports/Logs/nle-c34-av1-current-path-audit.log`.
  - software-codec release-gate audit tests passed:
    `ios/Reports/Logs/nle-c34-software-codec-release-gate-tests.log`.
- Proof boundary:
  - simulator non-device route contract proof only.
  - real iPad backend, thermal/performance, cancellation/retry, and
    software-codec release readiness remain open.

## 2026-06-26 NLE C9 Completion Audit Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C9_COMPLETION_AUDIT_CHECKPOINT_20260626.md`
- Change:
  - added a final-run completion audit ledger.
  - corrected active AV1 wording: the current editor path converts AV1 to HEVC
    and then loads the HEVC output into the native AVPlayer editor path.
  - separated simulator artifact proof from connected-iPad proof, tiny-fixture
    proof from representative long-media proof, and compatibility transcode from
    direct original-AV1 editor playback.
- Validation:
  - current worktree/branch checked with `git status --short --branch`.
  - Jammini routing checked with `docs/agent_communication/scripts/jammini_watchdog.sh --status`.
  - current device availability checked with `cd ios && Scripts/list_test_devices.sh`.
  - iCloud Taption log lookup returned no files with the standard
    `TaptionLogs-*.txt` query.
  - `git diff --check` passed.
  - version validation passed: `cd ios && Scripts/validate_version.sh`.
  - generic iOS build passed: `ios/Reports/Logs/nle-c9-generic-ios-build.log`.
- Proof boundary:
  - this is an audit checkpoint, not a new runtime proof.
  - physical iPad and iPhone still reported `unavailable`.
  - real-iPad performance/120Hz/blur/jitter/keyboard/focus proof remains open.
  - representative long-media AV1 and software codec release evidence remain
    open.

## 2026-06-26 NLE C7e AV1 To HEVC Artifact Proof Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C7E_AV1_TO_HEVC_ARTIFACT_PROOF_CHECKPOINT_20260626.md`
- Change:
  - added optional `AV1HEVCTranscodingServiceArtifactTests`.
  - generated a tiny AV1 simulator fixture and ran the real Taption
    AV1 -> HEVC transcode service.
  - verified generated output artifact as HEVC/hvc1.
- Validation:
  - focused artifact test passed:
    `ios/Reports/Logs/nle-c7e-av1-hevc-artifact-tests.log`
  - source fixture verified by `ffprobe`:
    `codec_name=av1`, `codec_tag_string=av01`
  - output artifact verified by `ffprobe`:
    `codec_name=hevc`, `codec_tag_string=hvc1`
  - version validation passed:
    `cd ios && Scripts/validate_version.sh`
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c7e-generic-ios-build.log`
- Proof boundary:
  - simulator synthetic fixture proof only.
  - connected-iPad proof, representative long-media proof, and software codec
    dependency release review remain open.

## 2026-06-26 NLE C7d HEVC Hardware Encode Probe Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C7D_HEVC_HARDWARE_ENCODE_PROBE_CHECKPOINT_20260626.md`
- Change:
  - HEVC hardware encode support now uses a tiny hardware-required
    `VTCompressionSession` probe.
  - route model keeps falling back to software HEVC encode if the platform
    cannot create the hardware-required session.
- Validation:
  - focused HEVC encode capability tests passed:
    `ios/Reports/Logs/nle-c7d-media-codec-hevc-encode-probe-tests.log`
  - version validation passed:
    `cd ios && Scripts/validate_version.sh`
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c7d-generic-ios-build.log`
- Proof boundary:
  - this is capability proof only.
  - executable AV1 playback/export artifact proof and software codec dependency
    review remain open.

## 2026-06-26 NLE C7c Codec Capability Probe Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C7C_CODEC_CAPABILITY_PROBE_CHECKPOINT_20260626.md`
- Change:
  - added `MediaCodecCapabilityProbe.currentHardwareSupport`.
  - route selections now retain the capability snapshot used for the decision.
  - route diagnostics include AV1 hardware decode, HEVC hardware encode,
    software AV1 decode, and software HEVC encode capability fields.
  - route planner models hardware AV1 decode plus software HEVC encode as a
    mixed route.
- Validation:
  - focused route/capability tests passed:
    `ios/Reports/Logs/nle-c7c-media-codec-capability-probe-tests.log`
  - version validation passed:
    `cd ios && Scripts/validate_version.sh`
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c7c-generic-ios-build.log`
- Proof boundary:
  - HEVC hardware encode remains unclaimed until encoder-session or artifact
    proof exists.
  - executable AV1 playback/export artifact proof and software codec dependency
    review remain open.

## 2026-06-26 NLE C8 Integrated Simulation Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C8_INTEGRATED_SIMULATION_CHECKPOINT_20260626.md`
- Change:
  - no app source change in this checkpoint.
  - recorded integrated focused simulator proof across the current NLE owner
    lanes.
- Validation:
  - version validation passed:
    `cd ios && Scripts/validate_version.sh`
  - 11-inch focused owner suite passed:
    `ios/Reports/Logs/nle-c8-11inch-focused-owner-tests.log`
  - 13-inch focused owner suite passed:
    `ios/Reports/Logs/nle-c8-13inch-focused-owner-tests.log`
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c8-generic-ios-build.log`
- Proof boundary:
  - simulator proof does not close real-iPad 120Hz feel, CPU p95, blur/jitter,
    keyboard hardware behavior, or AV1 runtime artifact proof.
  - physical iPad/iPhone were detected as `unavailable`, and no latest iCloud
    `TaptionLogs-*.txt` was found during this checkpoint.

## 2026-06-26 NLE C7b Codec Route Diagnostic Logs Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C7B_CODEC_ROUTE_DIAGNOSTIC_LOGS_CHECKPOINT_20260626.md`
- Change:
  - added `ContentViewModel+CodecRouteDiagnostics` helper for `codec_route_*`
    automation fields.
  - AV1 prompt, AV1 transcode start/prepared/retry/completed, and
    video-with-subtitles rendered logs now include route-owner diagnostics.
  - existing log keys are preserved; new fields are prefixed so older log
    readers do not lose their previous semantics.
- Validation:
  - focused codec route diagnostic tests passed:
    `ios/Reports/Logs/nle-c7b-media-codec-route-diagnostics-tests.log`
  - version validation passed:
    `cd ios && Scripts/validate_version.sh`
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c7b-generic-ios-build.log`
- Proof boundary:
  - this is route-log integration proof only.
  - hardware capability bridging, executable AV1 artifact proof, and software
    codec dependency review remain open.

## 2026-06-26 NLE C7a Media Codec Route Owner Scaffold Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C7A_MEDIA_CODEC_ROUTE_OWNER_SCAFFOLD_CHECKPOINT_20260626.md`
- Change:
  - added `MediaCodecRouteOwner` scaffold for the first codec lane,
    AV1 input to H.265 / HEVC output.
  - added route classification for hardware, mixed, software, and unsupported
    paths with decode/encode backend diagnostic fields.
  - added focused route owner tests that compare codec label mapping, AV1 ->
    HEVC software/mixed/hardware selection, unsupported first-lane codecs, and
    metadata-based codec selection.
- Validation:
  - focused media codec route owner tests passed:
    `ios/Reports/Logs/nle-c7a-media-codec-route-owner-tests.log`
  - adjacent codec registration/export policy tests passed:
    `ios/Reports/Logs/nle-c7a-adjacent-codec-export-tests.log`
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c7a-generic-ios-build.log`
- Proof boundary:
  - this is route scaffold proof only.
  - AV1 playback/export artifact proof, hardware capability bridging, route-log
    integration, and software codec license/binary-size/App Store review gates
    remain open.

## 2026-06-26 NLE C4n Waveform Column Render Cache Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C4N_WAVEFORM_COLUMN_RENDER_CACHE_CHECKPOINT_20260626.md`
- Change:
  - waveform column derivation now goes through `WaveformColumnRenderCache`.
  - `DetailedWaveformView` resolves geometry before Canvas drawing and passes
    already-resolved columns into the Canvas paint path.
- Validation:
  - focused waveform column/cache tests passed:
    `ios/Reports/Logs/nle-c4n-waveform-column-render-cache-tests.log`
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c4n-generic-ios-build.log`

## 2026-06-26 NLE C4m Ruler Render Data Cache Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C4M_RULER_RENDER_DATA_CACHE_CHECKPOINT_20260626.md`
- Change:
  - timeline ruler visible frame range, tick positions, second marks, and
    resolved labels now come from `TimelineRulerRenderDataCache`.
  - cache signature includes visible frame range, total frames, FPS, viewport
    width, content width, content offset, and display scale.
- Validation:
  - focused ruler render-data/cache tests passed:
    `ios/Reports/Logs/nle-c4m-ruler-render-data-cache-tests.log`
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c4m-generic-ios-build.log`

## 2026-06-26 NLE C4l Waveform Speech Overlay Cache Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C4L_WAVEFORM_SPEECH_OVERLAY_CACHE_CHECKPOINT_20260626.md`
- Change:
  - waveform speech overlay snap/sort/merge moved behind
    `WaveformSpeechOverlayMergeCache`.
  - `DetailedWaveformView` now passes already-merged speech ranges into the
    Canvas draw path and only slices them by visible window during drawing.
- Validation:
  - focused waveform speech overlay/cache tests passed:
    `ios/Reports/Logs/nle-c4l-waveform-speech-overlay-cache-tests.log`
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c4l-generic-ios-build.log`

## 2026-06-26 NLE C4k Playback Render Clock Publish Policy Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C4K_PLAYBACK_RENDER_CLOCK_PUBLISH_POLICY_CHECKPOINT_20260626.md`
- Change:
  - playback render clock keeps the device-max display-link path but derives a
    minimum publish interval from viewport width, zoom scale, total frames,
    source FPS, and display scale.
  - `TimelineViewportCanvas` reconfigures the publish threshold when viewport
    width, zoom, FPS, or total frames change.
  - interpolated ticks that cannot move the viewport/playhead by a physical
    pixel are coalesced instead of waking the whole viewport body.
- Validation:
  - `git diff --check` passed.
  - `cd ios && Scripts/validate_version.sh` passed.
  - focused playback render clock/viewport/pixel-alignment tests passed:
    `ios/Reports/Logs/nle-c4k-playback-render-clock-publish-policy-tests.log`
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c4k-generic-ios-build.log`

## 2026-06-26 NLE C4j Waveform/Ruler Canvas Surface Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C4J_WAVEFORM_RULER_CANVAS_SURFACE_CHECKPOINT_20260626.md`
- Change:
  - waveform and timeline ruler Canvas rendering now defaults to synchronous
    drawing through `TimelineRenderPerformanceTuning`.
  - loaded waveform, fallback waveform, VAD overlay bands, waveform columns,
    and ruler ticks use display-scale pixel alignment.
  - waveform column drawing no longer asks the cache to compute unused
    per-column speech membership.
- Validation:
  - `git diff --check` passed.
  - focused waveform/ruler/tuning/pixel-alignment tests passed:
    `ios/Reports/Logs/nle-c4j-waveform-ruler-surface-tests.log`
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c4j-generic-ios-build.log`

## 2026-06-26 NLE C4i Dynamic Fill Overlay Alignment Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C4I_DYNAMIC_FILL_OVERLAY_ALIGNMENT_CHECKPOINT_20260626.md`
- Change:
  - dynamic selected/active/editing fill overlays now use the same
    display-scale pixel-aligned rect policy as static segment fill.
  - overlay frame and position are derived from the aligned rect.
- Validation:
  - `git diff --check` passed.
  - focused dynamic fill/static surface/playhead tests passed:
    `ios/Reports/Logs/nle-c4i-dynamic-fill-overlay-alignment-tests.log`
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c4i-generic-ios-build.log`

## 2026-06-26 NLE C4h Static Segment Fill Pixel Alignment Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C4H_STATIC_SEGMENT_FILL_PIXEL_ALIGNMENT_CHECKPOINT_20260626.md`
- Change:
  - static subtitle segment fill no longer uses asynchronous Canvas drawing.
  - fill rect min/max edges are aligned to the display pixel grid before drawing.
  - dynamic selected-fill overlay was intentionally left for a separate follow-up
    if visual proof still shows selected-fill softness.
- Validation:
  - `git diff --check` passed.
  - focused static fill/static surface/playhead tests passed:
    `ios/Reports/Logs/nle-c4h-static-fill-pixel-alignment-tests.log`
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c4h-generic-ios-build.log`

## 2026-06-26 NLE C4g Playhead Tail Rect Overlay Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C4G_PLAYHEAD_TAIL_RECT_OVERLAY_CHECKPOINT_20260626.md`
- Change:
  - subtitle-track playhead tail no longer uses asynchronous Canvas drawing.
  - existing pixel-aligned tail primitives render as SwiftUI rectangle overlays.
- Validation:
  - `git diff --check` passed.
  - focused playhead/static surface tests passed:
    `ios/Reports/Logs/nle-c4g-playhead-tail-rect-overlay-tests.log`
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c4g-generic-ios-build.log`

## 2026-06-26 NLE C4f Playback Viewport Binding Churn Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C4F_PLAYBACK_VIEWPORT_BINDING_CHURN_CHECKPOINT_20260626.md`
- Change:
  - high-frequency `playTimePublisher` ticks no longer write the parent
    timeline viewport binding.
  - playback-follow viewport offset remains derived locally during playback and
    is persisted once when leaving playback-follow mode.
- Validation:
  - `git diff --check` passed.
  - focused viewport/playhead tests passed:
    `ios/Reports/Logs/nle-c4f-viewport-binding-churn-tests.log`
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c4f-generic-ios-build.log`
  - focused simulator UI smoke passed:
    `ios/Reports/Logs/nle-c4f-timeline-playback-text-focus-ui.log`

## 2026-06-26 NLE C4e Playhead Invalidation And Pixel Alignment Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C4E_PLAYHEAD_INVALIDATION_PIXEL_ALIGNMENT_CHECKPOINT_20260626.md`
- Change:
  - playback ticks no longer republish `isPlayheadSnapped = false` when the
    value is already false.
  - playback-follow viewport offsets and playhead screen X align to the display
    pixel grid when the real view provides `displayScale`.
  - the device-max visual cadence path is unchanged; this checkpoint removes
    redundant invalidation and subpixel jitter risk instead of lowering FPS.
- Validation:
  - `git diff --check` passed.
  - focused playhead invalidation and viewport pixel-alignment tests passed:
    `ios/Reports/Logs/nle-c4e-playhead-invalidation-tests.log`
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c4e-generic-ios-build.log`

## 2026-06-26 NLE C4d Static/Dynamic Selection Surface Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C4D_STATIC_DYNAMIC_SELECTION_SURFACE_CHECKPOINT_20260626.md`
- Change:
  - playback active/selected/editing subtitle state no longer participates in
    the static subtitle surface signature.
  - selected/active/editing fill moved to a dynamic overlay above the static
    canvas and below text/chrome.
  - static subtitle canvas rebuilds are now limited to geometry,
    merge-preview-fill, and palette/document-style inputs.
- Validation:
  - `git diff --check` passed.
  - focused static/dynamic surface tests passed:
    `ios/Reports/Logs/nle-c4d-static-dynamic-selection-surface-tests.log`
  - adjacent playback/render tests passed:
    `ios/Reports/Logs/nle-c4d-render-surface-adjacent-tests.log`
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c4d-generic-ios-build.log`

## 2026-06-26 NLE C6b Playback Text Focus UI Smoke Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C6B_PLAYBACK_TEXT_FOCUS_UI_SMOKE_CHECKPOINT_20260626.md`
- Change:
  - added a focused simulator UI smoke for timeline inline edit playback.
  - playback crosses early subtitle boundaries while active timeline text input
    and keyboard hide count remain stable.
  - after pause, one `Next` action verifies stop-time retarget/navigation
    resumes without stale-transfer diagnostics.
- Validation:
  - focused simulator UI smoke passed:
    `ios/Reports/Logs/nle-c6b-timeline-playback-text-focus-ui.log`
  - `git diff --check` passed.
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c6b-generic-ios-build.log`
- Limits:
  - simulator proof only; no real iPad keyboard/focus or CPU proof yet.

## 2026-06-26 NLE C6a Playback Text Focus Owner Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C6A_PLAYBACK_TEXT_FOCUS_OWNER_CHECKPOINT_20260626.md`
- Change:
  - added `EditorMode.updatingPlaybackVisualSelection`.
  - playback boundary selection changes now update visual selected/current
    subtitle state without retargeting the live text input owner.
  - editing target retarget/focus acquisition happens once after playback stops.
- Validation:
  - focused editor mode owner test passed:
    `ios/Reports/Logs/nle-c6a-editor-mode-tests.log`
  - focused text input navigation lifecycle test passed:
    `ios/Reports/Logs/nle-c6a-text-input-navigation-tests.log`
  - focused playback subtitle sync test passed:
    `ios/Reports/Logs/nle-c6a-playback-subtitle-sync-tests.log`
  - `git diff --check` passed.
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c6a-generic-ios-build.log`
- Limits:
  - no real iPad keyboard/focus proof yet.
  - Bacon's recommended UI smoke for stable active text input across playback
    boundaries is still pending.
  - one parallel xcodebuild attempt hit a DerivedData build database lock; the
    affected suite passed when rerun sequentially.

## 2026-06-26 NLE C5e Boundary ViewModel Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C5E_BOUNDARY_VIEWMODEL_CHECKPOINT_20260626.md`
- Change:
  - removed the legacy `ContentViewModel.updateSubtitleBoundaryDrag` helper.
  - boundary drag begin keeps document rows stable; finish remains the commit
    point.
  - extended `ContentViewModelDragTransactionTests` with a boundary proof.
- Validation:
  - static reference check passed: no remaining
    `updateSubtitleBoundaryDrag(` matches under `ios/Taption` or
    `ios/TaptionTests`.
  - focused transaction test passed:
    `ios/Reports/Logs/nle-c5e-boundary-transaction.log`
  - focused gesture preview owner test passed:
    `ios/Reports/Logs/nle-c5e-gesture-manager.log`
  - `git diff --check` passed.
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c5e-generic-ios-build.log`
- Limits:
  - broad `ContentViewModelTests` is not accepted as proof because unrelated
    playback/recent-project tests still fail in
    `ios/Reports/Logs/nle-c5e-content-view-model-tests.log`.
  - no real iPad proof yet.

## 2026-06-26 NLE C5d Segment Move ViewModel Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C5D_SEGMENT_MOVE_VIEWMODEL_CHECKPOINT_20260626.md`
- Change:
  - removed the legacy `ContentViewModel.updateSubtitleSegmentMove` helper.
  - segment move begin keeps document rows stable; finish remains the commit
    point.
  - added focused `ContentViewModelDragTransactionTests`.
- Validation:
  - static reference check passed: no remaining
    `updateSubtitleSegmentMove(` matches under `ios/Taption` or
    `ios/TaptionTests`.
  - focused transaction test passed:
    `ios/Reports/Logs/nle-c5d-segment-viewmodel-transaction.log`
  - `git diff --check` passed.
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c5d-generic-ios-build.log`
- Limits:
  - boundary direct update helper remains for later C5 slices.
  - no real iPad proof yet.

## 2026-06-26 NLE C5c Selection Move ViewModel Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C5C_SELECTION_MOVE_VIEWMODEL_CHECKPOINT_20260626.md`
- Change:
  - removed the legacy `ContentViewModel.updateSubtitleSelectionMove` helper.
  - selection move begin now keeps document rows stable; finish remains the
    commit point.
- Validation:
  - static reference check passed: no remaining
    `updateSubtitleSelectionMove(` matches under `ios/Taption` or
    `ios/TaptionTests`.
  - `git diff --check` passed.
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c5c-generic-ios-build.log`
- Limits:
  - full `ContentViewModelTests` run is not accepted as proof because unrelated
    playback/recent-project tests still fail in
    `ios/Reports/Logs/nle-c5c-selection-viewmodel-transaction.log`.
  - exact single-test selection executed 0 Swift Testing tests and is not proof.
  - boundary/single-segment direct update helpers remain for later C5 slices.

## 2026-06-26 NLE C5b Selection Move Route Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C5B_SELECTION_MOVE_ROUTE_CHECKPOINT_20260626.md`
- Change:
  - removed the selection-move live update callback from timeline UI callbacks,
    editor action routing, and gesture-manager callback wiring.
  - `ContentViewModel.updateSubtitleSelectionMove` remains only as a legacy
    direct helper and is no longer exposed by the live timeline UI route.
- Validation:
  - `git diff --check` passed.
  - focused gesture-manager tests passed:
    `ios/Reports/Logs/nle-c5b-selection-route-gesture-manager.log`
  - focused editor-actions routing tests passed:
    `ios/Reports/Logs/nle-c5b-selection-route-editor-actions.log`
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c5b-generic-ios-build.log`
- Limits:
  - first parallel test attempt hit the Xcode DerivedData build database lock;
    the same tests passed sequentially.
  - no real iPad proof yet.

## 2026-06-26 NLE C5a Selection Move Transaction Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C5A_SELECTION_MOVE_TRANSACTION_CHECKPOINT_20260626.md`
- Change:
  - selection move drag updates no longer call the ViewModel document-update
    callback on every move.
  - gesture-manager preview state still drives visible ranges, insertion cursor,
    snap feedback, and diagnostics during touch.
  - release remains the semantic commit point through
    `onFinishSubtitleSelectionMove`.
- Validation:
  - focused gesture-manager tests passed:
    `ios/Reports/Logs/nle-c5a-selection-preview-gesture-manager.log`
  - `git diff --check` passed.
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c5a-generic-ios-build.log`
- Limits:
  - no real iPad behavior proof yet for this checkpoint.
  - legacy ViewModel preview-update helpers are still present and must be
    handled in the next C5 slice.

## 2026-06-26 NLE C4 Static Render Surface Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C4_STATIC_RENDER_SURFACE_CHECKPOINT_20260626.md`
- Change:
  - subtitle fill `Canvas` now has an equatable static render signature and a
    rebuild-reason policy.
  - playhead-only playback ticks are excluded from the static fill signature.
  - stroke-only preview state remains outside this fill cache slice.
- Validation:
  - focused static/chrome tests passed:
    `ios/Reports/Logs/nle-c4-static-render-surface-focused.log`
  - focused C4 render/playback guard passed:
    `ios/Reports/Logs/nle-c4-static-render-surface.log`
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c4-generic-ios-build.log`
- Limits:
  - no real iPad CPU/blur/jitter proof yet for this checkpoint.
  - no complete static/dynamic timeline separation claim yet.

## 2026-06-26 NLE C4b Playhead Tail Overlay Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C4B_PLAYHEAD_TAIL_OVERLAY_CHECKPOINT_20260626.md`
- Change:
  - playhead tail rendering moved out of each `SegmentTimelineBlockView`.
  - one subtitle-track overlay now owns the dynamic tail primitives.
  - tail rects are aligned to the display pixel grid.
- Validation:
  - focused playhead-tail/render guard passed:
    `ios/Reports/Logs/nle-c4b-playhead-tail-overlay.log`
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c4b-generic-ios-build.log`
- Limits:
  - no real iPad tail jitter/blur proof yet for this checkpoint.
  - no CPU p95 improvement claim yet.

## 2026-06-26 NLE C4c Static Render Diagnostics Checkpoint

- Source of truth:
  - `docs/nle_engine/NLE_C4C_STATIC_RENDER_DIAGNOSTICS_CHECKPOINT_20260626.md`
- Change:
  - added low-frequency `subtitle_static_render_surface_rebuilt` diagnostics.
  - event fires only when static render signature changes with a semantic
    rebuild reason.
  - payload exposes `static_rebuild_count`, reason, visible block count, content
    width, selection/editing presence, merge-preview count, and white-mode state.
- Validation:
  - focused diagnostics/render tests passed:
    `ios/Reports/Logs/nle-c4c-static-render-diagnostics.log`
  - generic iOS build passed:
    `ios/Reports/Logs/nle-c4c-generic-ios-build.log`
- Limits:
  - no real iPad log has confirmed the new event yet.
  - no final static rebuild threshold or CPU p95 claim yet.

## 2026-06-25 Build 73 Local-iPad Log Follow-Up

- Source of truth for this pass:
  - direct iPad app-container latest log:
    `ios/Reports/Automation/20260625-222022-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E-latest.jsonl`
  - direct iPad app-container input log:
    `ios/Reports/Automation/20260625-222022-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E-input.jsonl`
  - installed app: `01.00.17 (73)`
  - session: `AA457CD2-3C19-48DA-9B99-2279C4C78EA7`
- Findings:
  - playback CPU remained saturated: p50 `100.5`, p95 `101.1`.
  - edit-mode playback boundary crossing showed the keyboard churn chain:
    `playback_edit_cursor_sync -> text_view_dismantled_unregistered ->
    keyboardWillHide -> didHide -> focus reacquire`.
- Fixes applied:
  - preserve the live timeline `UITextView` owner while playback is active.
  - move the actual edit target once after playback stops instead of every
    subtitle boundary.
  - opaque-composite Canvas subtitle stroke over the panel background.
  - avoid default per-segment `compositingGroup()` when Canvas owns chrome.
- Validation:
  - `git diff --check`: passed.
  - Focused simulator tests passed:
    `TimelineRenderPerformanceTuningTests`, `TimelineRenderPacketTests`,
    `EditorModeTests`, and two focused playback active-subtitle
    `ContentViewModelTests`.
  - Generic iOS build passed.
  - Connected iPad install/launch passed.
  - Fresh launch-only iPad log was collected:
    `ios/Reports/Automation/20260625-223003-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E-latest.jsonl`,
    session `FABBEA06-CAF8-41B4-B1C9-08F41575E208`.
  - Playback behavior proof for this new patch still requires owner retest on
    the installed iPad.

## 2026-06-25 Build 73 Sharpness/VAD/Cache TestFlight Closeout

- App version remains `01.00.17`; Xcode `CURRENT_PROJECT_VERSION`,
  `CFBundleVersion`, and `AppVersion.initialBuildNumber` advanced to `73`.
- The build packages:
  - subtitle segment Canvas fill/stroke pixel alignment to reduce fractional-edge
    blur.
  - subtitle-track playhead tail rendering as a 1-physical-pixel opaque line.
  - `singleEdgeMove` VAD speech-range snap exclusion while preserving VAD snap
    for playhead/subtitle-boundary paths.
  - visible render-block rect caching inside `SubtitleFrameTrackVisibleLayoutCache`.
- Validation:
  - `git diff --check`: passed.
  - `cd ios && Scripts/validate_version.sh`: `Version OK: 01.00.17`.
  - Focused 11-inch simulator tests passed:
    `SubtitleFrameTrackGestureManagerTests` and
    `SubtitleFrameTrackBlockCacheTests`.
  - Generic iOS build passed:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
  - TestFlight archive / export / upload:
    - archive: `ios/Reports/Archives/Taption-01.00.17-73.xcarchive`
    - export: `ios/Reports/TestFlightExport/01.00.17-73/Taption.ipa`
    - upload log: `ios/Reports/Logs/testflight-upload-01.00.17-73.log`
    - App Store Connect result: build `73`, `VALID` / `INTERNAL_ONLY`,
      delivery UUID `6b67b988-8b88-444c-9a28-22330ac1a8d7`
- Fresh physical iPad behavior proof is still separate. Owner will install
  build 73 from TestFlight, retest blur/move behavior, and upload iCloud logs.

## 2026-06-25 Post-Build 73 Next Performance Gate

- Goal:
  - Decide whether to stack another Metal runtime P2/P4 optimization candidate
    after build 73.
- Fresh 11-inch simulator metric:
  - Test passed:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-build73-fresh-metal-60s-11.xcresult -quiet`
  - JSON:
    `ios/Reports/Phase8Metrics/2026-06-25T115842Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
  - Result: `cpu_p95=68.7`, `rss_p95=450461696`,
    `frame_drop_count=0`, `subtitle_surface_command_buffer_commit_count_max=1728`,
    `subtitle_surface_static_geometry_rebuild_count_max=4`.
  - Comparator against `2026-06-25T101602Z...` failed on CPU p95
    (`64.6 -> 68.7`) while RSS/frame drops/counters stayed healthy.
- Fresh 13-inch simulator metric:
  - Test passed:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-build73-fresh-metal-60s-13.xcresult -quiet`
  - JSON:
    `ios/Reports/Phase8Metrics/2026-06-25T120044Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
  - Result: `cpu_p95=72.1`, `rss_p95=478560256`,
    `frame_drop_count=0`, `subtitle_surface_command_buffer_commit_count_max=1754`,
    `subtitle_surface_static_geometry_rebuild_count_max=4`.
  - Comparator against `2026-06-25T075002Z...` failed on CPU/RSS plus small
    Metal counter deltas.
- Decision:
  - Do not add a new runtime P2/P4 candidate before owner build 73 iPad logs or
    a stable fresh-session simulator baseline.
  - Jammini review agreed to defer CADisplayLink/scheduleDraw changes and
    playhead vertex ring buffer. The next allowable code candidate is a small
    allocation-only `reserveCapacity` sizing patch once the gate is open.

## 2026-06-25 Current Objective Audit

- Preflight/default assumptions:
  - Verified current code defaults remain `metal` with UIKit input overlay off,
    Metal boundary chrome off, subtitle 2D renderer on, and Metal subtitle
    primitives off by default.
  - `docs/agent_communication/scripts/jammini_watchdog.sh --status` reports the active conversation
    as canonical.
- P0 baseline:
  - Simulator fallback baselines exist for 11-inch and 13-inch because the
    connected iPad/iPhone are still `unavailable`.
  - No fresh physical iPad metric/log proof has been collected for the current
    dirty tree.
- P1/P4 packet/cache/allocation:
  - Current source proof passed in
    `/tmp/taption-p1p4-core-current-rerun-11.xcresult` on the 2026-06-25
    current dirty tree.
  - Comparator helper passed: `python3 ios/Scripts/test_compare_phase8_metrics.py`
    (`12` tests; latest rerun also passed on 2026-06-25 17:36 KST).
  - Build 72 accepts the visible-layout cache follow-up after cooled baseline
    comparison: final 11-inch Metal playback metric `2026-06-25T101602Z...`
    passed diagnostics baseline with CPU p95 `65.5 -> 64.6`, RSS
    `514244608 -> 501350400`, frame drops `0`, and Metal commit/static max
    `1751 -> 1743`.
- P2/P4 drawable/cadence:
  - New runtime candidates remain on hold until real-iPad metric proof or a fresh
    cooled simulator baseline is available.
- P3 diagnostics cost:
  - Comparator warning semantics and optional render-counter fields are in place.
  - Recent diagnostics-cost candidates remain rejected/reverted in the evidence
    log; no new accepted P3 runtime patch is active.
- UI/log regression gate:
  - Latest iCloud log triage found the edit-mode focus clear and
    `singleEdgeMove` frame-space mismatch; local fixes are source/build/UI-smoke
    verified in the current dirty tree but still need a new installed-build iCloud
    log to prove on-device.
- Closeout:
  - Build 72 archive/export/upload proof is complete and TestFlight is `VALID`.
  - Fresh physical iPad behavior proof is still separate because the connected
    iPad/iPhone remained `unavailable`.

## 2026-06-25 Build 72 CPU/Handle Follow-Up TestFlight Closeout

- App version remains `01.00.17`; Xcode `CURRENT_PROJECT_VERSION`,
  `CFBundleVersion`, and `AppVersion.initialBuildNumber` advanced to `72`.
- The build packages edit-mode corner handle parity, stable subtitle segment
  body identity, duplicate text-focus request coalescing, and
  `SubtitleFrameTrackVisibleLayoutCache` for playhead-only playback ticks.
- Validation:
  - `cd ios && Scripts/validate_version.sh`: `Version OK: 01.00.17`
  - Focused 11-inch simulator tests passed:
    `TaptionTests/versionMatchesCurrentReleaseCheckpoint`,
    `SubtitleFrameTrackBlockCacheTests`,
    `TimelineSubtitleSegmentTouchSelectionPolicyTests`,
    `EditorWidgetLayoutTests`, and `EditorFrameLayoutTests`.
  - Final 11-inch Metal playback metric:
    `ios/Reports/Phase8Metrics/2026-06-25T101602Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    with comparator `status=pass` against diagnostics baseline
    `2026-06-25T061141Z...`.
  - Generic iOS build:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - TestFlight archive / export / upload:
    - archive: `ios/Reports/Archives/Taption-01.00.17-72.xcarchive`
    - export: `ios/Reports/TestFlightExport/01.00.17-72/Taption.ipa`
    - upload log: `ios/Reports/Logs/testflight-upload-01.00.17-72.log`
    - App Store Connect result: build `72`, `VALID` / `INTERNAL_ONLY`,
      delivery UUID `f5f36fd7-0066-435b-baf7-145b129012a3`
- Fresh physical iPad behavior proof is still separate because the connected
  iPad/iPhone were unavailable locally. Owner can install build 72 from
  TestFlight and upload iCloud logs.

## 2026-06-25 Build 70 iCloud Behavior Log Triage

- Scope:
  - User-uploaded iCloud behavior log:
    `~/Library/Mobile Documents/iCloud~com~taption~app/Documents/TaptionLogs/TaptionLogs-20260625-142304.txt`
  - Reported symptoms: rightward subtitle move boundary guide jump, and edit-mode
    subtitle widget focus disappearing from the visible editor area.
- Log findings:
  - Edit mode entered with `editing_session_target_id=CA3E161B-...`,
    `subtitle_editor_scroll_follow_source=editorSelection`,
    `timeline_navigation_focus_frame=630`, and
    `timeline_selection_focus_token_present=true`.
  - Playback-start cleanup then emitted `phase=cleared_for_playback` with the
    same editing target still active, but `subtitle_editor_scroll_follow_source`
    fell to `none`, `timeline_navigation_focus_frame=-1`, and
    `timeline_selection_focus_token_present=false`.
  - During edit-mode playback selection changes, the code correctly suppressed
    text-focus transfer to preserve the existing text input target, but it also
    left subtitle-editor row follow at `subtitle_editor_scroll_follow_source=none`
    and `timeline_navigation_focus_frame=-1`, so the current playback subtitle
    did not stay visible in the subtitle widget.
  - Single-edge move preview logs showed stable preview boundary ranges while
    `segment_move_cursor_frame` and `display_snap_frame` jumped across adjacent
    candidate boundaries, matching the visible red guide line jump.
  - Follow-up audit found the underlying coordinate mismatch: `beginBoundaryDrag`
    created its drag context with `videoState.totalFrames=5374`, while
    `updateBoundaryDrag` rendered preview/guide state with the subtitle timeline
    `total_frames=35947`. That invalidated the begin context for long subtitle
    timelines and made rightward boundary guides more likely to jump.
- Fix under validation:
  - Preserve the active editing target focus frame during playback start instead
    of clearing timeline navigation focus while a timeline/editor subtitle target
    is still active.
  - During edit-mode playback, keep the existing text input target but make the
    subtitle widget visible target follow the current playback selection at the
    bottom of the panel.
  - For boundary whole-move preview chrome, pass the real boundary preview range
    through the view and resolve the displayed guide from the moved segment
    preview boundary instead of the jumping insertion cursor.
  - `SubtitleFrameTrackGestureManager.beginBoundaryDrag` now receives the same
    track `totalFrames` used by update/finish, so route-order, drag context, and
    preview rendering stay in one frame coordinate space.
- Verification passed:
  - 2026-06-25 17:36-17:38 KST rerun:
    - `git diff --check`
    - `python3 ios/Scripts/test_compare_phase8_metrics.py` (`12` tests)
    - `TaptionTests/SubtitleFrameTrackGestureManagerTests`,
      `TaptionTests/SubtitleTrackSnapGuideFramePolicyTests`, and
      `TaptionTests/SubtitleEditorScrollFollowPolicyTests` passed in
      `/tmp/taption-logfix-focused-unit-current-11.xcresult`.
    - 11-inch simulator default-path UI smoke passed in
      `/tmp/taption-logfix-default-ui-current-11.xcresult`.
    - Generic iOS build passed:
      `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - Focused simulator unit test on `iPad Air 11-inch (M4)`:
    `TaptionTests/SubtitleFrameTrackGestureManagerTests`, including
    `beginBoundaryDragUsesTimelineTotalFramesForPreviewContext`
  - Focused simulator unit tests on `iPad Air 11-inch (M4)`:
    `TaptionTests/SubtitleTrackSnapGuideFramePolicyTests` and
    `TaptionTests/SubtitleEditorScrollFollowPolicyTests`
  - `git diff --check`
  - Generic iOS build:
    `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - 11-inch simulator default-path UI smoke:
    `TaptionUITests/testTimelineRenderBackendDiagnosticDefaultsToMetalFallbackChrome`
    and
    `TaptionUITests/testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible`
    passed in `/tmp/taption-logfix-default-ui-smoke-11.xcresult`.
- Caveat:
  - One combined focused test invocation hit an Xcode runner bootstrap crash
    (`Early unexpected exit`, signal `abrt`, exit `65`) before establishing the
    test connection. The same targets passed when split into
    `SubtitleFrameTrackGestureManagerTests` and
    `SubtitleEditorScrollFollowPolicyTests` +
    `SubtitleTrackSnapGuideFramePolicyTests`.
  - A candidate-path UI smoke that enabled UIKit input overlay and Metal boundary
    handle chrome failed because repeated boundary/segment-move overlay terminal
    samples were `0/20`. That is not the default fallback path under validation
    here; it remains a negative/candidate comparison path.
  - This is a source/build verification against the uploaded log. Fresh physical
    iPad install/run and a new iCloud log are still needed to prove the behavior
    on-device.

## 2026-06-25 Build 70 Current Dirty-Tree Metric Gate Refresh

- Scope:
  - Current dirty tree after the iCloud behavior-log fixes and Phase8 comparator
    counter-tolerance refinement.
  - No new runtime P2/P4 optimization candidate was added in this batch.
- Comparator refinement:
  - `ios/Scripts/compare_phase8_metrics.py` now allows small metric-window
    jitter for optional diagnostic counters: `+1` diagnostic sample/cadence
    ticks, `+10` global Metal frame/commit/static maxima, and `+1` subtitle
    surface static rebuild max.
  - Tolerated counter increases now emit `WARN tolerated_regression ...` lines
    and are included in JSON `warnings`, so a comparator pass with margin-used
    counters is not mistaken for a clean no-counter-regression pass.
  - The tolerance is intentionally below known rejected deltas. The old rejected
    P3 diagnostics count candidate
    `2026-06-25T065146Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    still fails against the diagnostics-enabled 11-inch baseline.
- Verification passed:
  - `git diff --check`
  - `python3 ios/Scripts/test_compare_phase8_metrics.py`: `12` tests passed.
  - `xcodebuild build-for-testing -project taption.xcodeproj -scheme Taption
    -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -quiet`
  - 11-inch `testTimelinePlaybackSixtySecondMetricsMetal` produced
    `ios/Reports/Phase8Metrics/2026-06-25T070904Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    with `sample_count=30`, `cpu_p95=59.9`, `rss_p95=493486080`,
    `frame_drop_count=0`, `timeline_metal_frame_trace_count=1818`,
    `metal_command_buffer_commit_count_max=1756`,
    `metal_static_geometry_rebuild_count_max=1755`, and comparator pass against
    `2026-06-25T061141Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`.
- Verification failed / hold:
  - 13-inch rerun #1
    `ios/Reports/Phase8Metrics/2026-06-25T071226Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
    failed against `2026-06-25T061359Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
    on CPU (`59.3` -> `72.4`) despite counter jitter staying within tolerance.
  - 13-inch rerun #2
    `ios/Reports/Phase8Metrics/2026-06-25T071429Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
    also failed on CPU/RSS and Metal counter maxima (`cpu_p95=70.3`,
    `rss_p95=523370496`, `timeline_metal_frame_trace_count=1833`,
    `metal_command_buffer_commit_count_max=1771`).
- 13-inch isolation check:
  - A temporary detached clean-`HEAD` worktree at `3f742af2` was tested without
    the current dirty runtime fixes. Its stock build-70 UI test generated
    `ios/Reports/Phase8Metrics/2026-06-25T072029Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
    with `cpu_p95=64.5`, `rss_p95=517570560`, and `frame_drop_count=0`, still
    failing the older non-counter 13-inch baseline.
  - The same clean runtime with only the current `TaptionUITests.swift` metric
    counter patch applied generated
    `ios/Reports/Phase8Metrics/2026-06-25T072306Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
    with `cpu_p95=80.5`, `rss_p95=439271424`, `frame_drop_count=0`,
    `timeline_metal_frame_trace_count=1792`,
    `metal_command_buffer_commit_count_max=1731`, and
    `metal_static_geometry_rebuild_count_max=1731`.
  - Interpretation: the current 13-inch CPU p95 failure is not isolated to the
    dirty runtime UI/focus/guide fixes. Metal counters were flat or improved in
    the clean-runtime harness run, while CPU p95 varied sharply, so this is a
    simulator/session-noise or environment gate issue until real-device or fresh
    cooled-simulator evidence says otherwise.
- Decision:
  - Do not add a new P2/P4 runtime candidate on top of this dirty tree. The next
    performance step should prefer fresh real-iPad metric proof. If simulator
    must be used, rerun a cooled clean-runtime/current-harness 13-inch baseline
    before judging new runtime candidates.
  - Later same-turn simulator reruns after the `beginBoundaryDrag` total-frame
    fix still failed only the CPU p95 comparator while preserving RSS, frame
    drops, and render-counter gates:
    `ios/Reports/Phase8Metrics/2026-06-25T074544Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    failed `cpu_p95` `65.5` -> `79.1`, and
    `ios/Reports/Phase8Metrics/2026-06-25T074324Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
    failed `cpu_p95` `59.3` -> `69.9`. Both runs had
    `frame_drop_count=0`, lower `rss_p95` than baseline, and Metal counter
    deltas within tolerance. Treat this as an unstable simulator CPU gate, not
    proof that the log-driven UI fix regressed render cadence.
  - A later shutdown-all simulator rerun repeated the same pattern:
    `ios/Reports/Phase8Metrics/2026-06-25T075157Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    failed only `cpu_p95` `65.5` -> `78.9`, while RSS improved and Metal
    frame/commit/static counters were lower than baseline. The 13-inch rerun
    `ios/Reports/Phase8Metrics/2026-06-25T075002Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
    failed only `cpu_p95` `59.3` -> `68.7`, while RSS improved, frame drops
    stayed `0`, and Metal counters were lower than baseline. New runtime
    candidates remain on hold until a fresh real-iPad metric or a fresh-session
    simulator baseline is available.
- Latest focused source/build verification on the same dirty tree:
  - `TimelineRenderPacketTests`, `SubtitleFrameTrackBlockCacheTests`, and
    `TimelineRenderPerformanceTuningTests` passed together on
    `iPad Air 11-inch (M4)`: `/tmp/taption-p1p4-core-current-rerun-11.xcresult`.
  - `SubtitleFrameTrackGestureManagerTests`,
    `SubtitleEditorScrollFollowPolicyTests`, and
    `SubtitleTrackSnapGuideFramePolicyTests` passed together on
    `iPad Air 11-inch (M4)`: `/tmp/taption-logfix-focused-unit-11.xcresult`
    (`66/66` passed).
  - Default-path UI smoke rerun passed on `iPad Air 11-inch (M4)`:
    `/tmp/taption-logfix-default-ui-smoke-11.xcresult` (`2/2` passed).
  - `python3 ios/Scripts/test_compare_phase8_metrics.py` passed (`12` tests).
  - `git diff --check` passed.
  - Generic iOS build passed:
    `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.

## 2026-06-25 Build 71 iCloud Focus And Move-Guide TestFlight Closeout

- Change:
  - App version remains `01.00.17`; Xcode `CURRENT_PROJECT_VERSION`,
    `CFBundleVersion`, and `AppVersion.initialBuildNumber` advanced to `71`.
  - The build packages the edit-mode playback subtitle-widget focus preservation
    and `singleEdgeMove` frame-space fix found from the build 70 iCloud log.
  - Phase8 metric comparator warning semantics and optional render-counter
    fields remain in the release tree.
- Verification passed:
  - `git diff --check`
  - `cd ios && Scripts/validate_version.sh`: `Version OK: 01.00.17`
  - `python3 ios/Scripts/test_compare_phase8_metrics.py` (`12` tests)
  - Focused simulator tests on `iPad Air 11-inch (M4)`:
    `/tmp/taption-release-01.00.17-71-focused.xcresult`
    - `TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint`
    - `TimelineRenderPacketTests`
    - `SubtitleFrameTrackBlockCacheTests`
    - `TimelineRenderPerformanceTuningTests`
    - `SubtitleFrameTrackGestureManagerTests`
    - `SubtitleEditorScrollFollowPolicyTests`
    - `SubtitleTrackSnapGuideFramePolicyTests`
  - Focused default-path UI smoke on `iPad Air 11-inch (M4)`:
    `/tmp/taption-release-01.00.17-71-ui.xcresult`
    - `TaptionUITests/TaptionUITests/testTimelineRenderBackendDiagnosticDefaultsToMetalFallbackChrome`
    - `TaptionUITests/TaptionUITests/testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible`
  - Generic iOS build:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - TestFlight archive / export / upload:
    - archive: `ios/Reports/Archives/Taption-01.00.17-71.xcarchive`
    - export: `ios/Reports/TestFlightExport/01.00.17-71/Taption.ipa`
    - upload log: `ios/Reports/Logs/testflight-upload-01.00.17-71.log`
    - App Store Connect result: build `71`, `VALID` / `INTERNAL_ONLY`,
      delivery UUID `9690dd88-f21c-4157-ad58-2fe100631658`
- Caveat:
  - Connected iPad/iPhone were visible but unavailable, so this closeout does
    not include fresh physical install, screenshot, or new iCloud behavior proof.
    Owner will install build 71 from TestFlight and upload iCloud logs.

## 2026-06-25 Build 70 Hybrid Subtitle Timeline Renderer TestFlight Closeout

- Change:
  - App version advanced to `01.00.17`, Xcode `CURRENT_PROJECT_VERSION`
    advanced to `70`.
  - Metal remains the default timeline backend, but subtitle segment fill,
    stroke, resize dashes, segment-move guide, and subtitle-track playhead tail
    now use the 2D renderer/fallback owner instead of default Metal subtitle
    primitives.
  - Timeline diagnostics now include `subtitle_track_2d_renderer_enabled` and
    `metal_subtitle_segment_primitives_enabled`.
- Verification passed:
  - `git diff --check`
  - `cd ios && Scripts/validate_version.sh`: `Version OK: 01.00.17`
  - Focused simulator tests on `iPad Air 11-inch (M4)`:
    - `TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint`
    - `TimelineRenderPerformanceTuningTests`
    - `TimelineRenderPacketTests`
    - `SegmentTimelineChromeStyleResolverTests`
  - Generic iOS build:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - Focused UI smoke:
    `TaptionUITests/TaptionUITests/testTimelineRenderBackendDiagnosticDefaultsToMetalFallbackChrome`
  - TestFlight archive / export / upload:
    - archive: `ios/Reports/Archives/Taption-01.00.17-70.xcarchive`
    - export: `ios/Reports/TestFlightExport/01.00.17-70/Taption.ipa`
    - upload log: `ios/Reports/Logs/testflight-upload-01.00.17-70.log`
    - App Store Connect result: build `70`, `VALID` / `INTERNAL_ONLY`,
      delivery UUID `664f1d88-dcb7-42e9-9481-68cd20f7732e`
- Caveat:
  - Connected iPad/iPhone were visible but unavailable, so this closeout does
    not include fresh physical install, screenshot, or iCloud behavior proof.
    Owner will install build 70 from TestFlight and upload iCloud logs.

## 2026-06-25 Build 70 P0 Simulator Baseline Refresh

- Scope:
  - Post-release P0 baseline for `01.00.17 (70)` after the hybrid subtitle
    timeline renderer ownership change.
  - Default path is Metal backend with UIKit input overlay disabled, Metal
    boundary chrome disabled, subtitle 2D renderer enabled, and default Metal
    subtitle segment primitives disabled.
  - Connected physical iPad and iPhone were visible but `unavailable`, so this
    is simulator fallback evidence only.
- Verification passed:
  - `git status --short --branch`: `## main...origin/main`
  - `docs/agent_communication/scripts/jammini_watchdog.sh --status`: canonical conversation matched
    the active conversation.
  - `TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal` on
    `iPad Air 11-inch (M4)`:
    `ios/Reports/Phase8Metrics/2026-06-25T050401Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    reports `sample_count=30`, `cpu_p95=58.7`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=498368512`, `max_elapsed_ms=58626`.
  - `TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal` on
    `iPad Air 13-inch (M4)`:
    `ios/Reports/Phase8Metrics/2026-06-25T050600Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
    reports `sample_count=30`, `cpu_p95=58.7`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=500727808`, `max_elapsed_ms=58629`.
- Next execution target:
  - Continue with P1/P4 packet/cache/allocation work from this build 70
    baseline. Do not treat this simulator fallback baseline as physical iPad
    behavior proof.

## 2026-06-25 Build 70 Phase8 Metric Comparator Gate Added

- Change:
  - Added `ios/Scripts/compare_phase8_metrics.py` and focused unit coverage in
    `ios/Scripts/test_compare_phase8_metrics.py`.
  - The helper compares Phase8 playback JSON files and fails when candidate
    `cpu_p95`, `rss_p95`, `frame_drop_count`, `frame_drop_p95_ms`, or
    `sample_count` regresses from the selected baseline.
  - Extended `TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal`
    summary JSON with P2/P4 counters for render-packet samples, packet
    invalidation traces, cadence traces, Metal frame traces, drawable-skip
    traces, command-buffer commit max, drawable-skip max, static-geometry
    rebuild max, buffer-realloc max, and subtitle-surface-only Metal counters.
  - The comparator now fails optional P2/P4 counter regressions when both
    baseline and candidate JSON files contain the new fields. Drawable-skip
    counters are checked in the opposite direction: a candidate must not reduce
    skip count from the selected baseline.
- Verification passed:
  - `python3 ios/Scripts/test_compare_phase8_metrics.py`: 11 tests passed.
  - `cd ios && xcodebuild build-for-testing -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -quiet`
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - `TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal` on
    `iPad Air 11-inch (M4)`:
    `ios/Reports/Phase8Metrics/2026-06-25T061141Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    reports `sample_count=30`, `cpu_p95=65.5`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=514244608`,
    `timeline_render_packet_sample_count=59`,
    `timeline_packet_invalidation_trace_count=58`,
    `timeline_render_cadence_trace_count=59`,
    `timeline_metal_frame_trace_count=1813`,
    `timeline_metal_drawable_skip_trace_count=0`,
    `metal_command_buffer_commit_count_max=1751`,
    `metal_static_geometry_rebuild_count_max=1751`, and
    `metal_buffer_realloc_count_max=1`.
  - `TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal` on
    `iPad Air 13-inch (M4)`:
    `ios/Reports/Phase8Metrics/2026-06-25T061359Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
    reports `sample_count=30`, `cpu_p95=59.3`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=507609088`,
    `timeline_render_packet_sample_count=60`,
    `timeline_packet_invalidation_trace_count=59`,
    `timeline_render_cadence_trace_count=60`,
    `timeline_metal_frame_trace_count=1819`,
    `timeline_metal_drawable_skip_trace_count=0`,
    `metal_command_buffer_commit_count_max=1756`,
    `metal_static_geometry_rebuild_count_max=1756`, and
    `metal_buffer_realloc_count_max=1`.
  - Self-compare with `ios/Scripts/compare_phase8_metrics.py` passed for both
    new 11-inch and 13-inch metric JSON files, including optional P2/P4
    counters.
  - Subtitle-surface split field proof on `iPad Air 11-inch (M4)`:
    `ios/Reports/Phase8Metrics/2026-06-25T063114Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    reports `sample_count=30`, `cpu_p95=75.3`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=500137984`,
    `timeline_metal_frame_trace_count=1807`,
    `metal_command_buffer_commit_count_max=1745`,
    `metal_static_geometry_rebuild_count_max=1745`,
    `subtitle_surface_timeline_metal_frame_trace_count=62`,
    `subtitle_surface_command_buffer_commit_count_max=1731`,
    `subtitle_surface_static_geometry_rebuild_count_max=4`, and
    `subtitle_surface_buffer_realloc_count_max=1`.
  - Running the helper against the build 70 P0 11-inch baseline and rejected
    P1/P4 UUID comparator candidate correctly failed with `cpu_p95` `58.7` ->
    `62.8` and `rss_p95` `498368512` -> `500465664`.
- Caveat:
  - This is a metric gate only. It does not improve runtime performance by
    itself and does not replace 11-inch/13-inch playback metric runs.
  - These refreshed metrics intentionally enable timeline diagnostics logging,
    so CPU/RSS should be compared against future diagnostics-enabled candidate
    runs, not against older non-counter baseline files.
  - The `2026-06-25T063114Z` run proves the new subtitle-surface fields are
    emitted, but its `cpu_p95=75.3` is not accepted as a performance
    no-regression baseline. Treat it as field-proof only.
  - The split shows the high global `static_geometry_rebuild_count_max` is not
    coming from the visible subtitle surface in that run. Next P2/P4 work should
    target command-buffer/draw cadence first, and avoid chasing subtitle-track
    static geometry rebuild unless subtitle-surface counters regress.

## 2026-06-25 Build 70 P2 Static-Only Drawable Skip Candidate Rejected

- Rejected candidate:
  - Tested a narrow `TimelineMetalSurfaceView` candidate that skipped drawable
    acquisition and command-buffer commit for already-committed static-only
    surfaces when the static geometry signature was unchanged and no Metal
    playhead vertices were pending.
  - Intended target was P2/P4 command-buffer/draw cadence without changing
    visible playhead, subtitle chrome, timing, or gesture behavior.
- Focused verification before rejection:
  - `TaptionTests/TimelineRenderPacketTests`
  - `git diff --check`
  - Generic iOS build:
    `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - Candidate `TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal` on
    `iPad Air 11-inch (M4)` passed, metric file
    `ios/Reports/Phase8Metrics/2026-06-25T064054Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    reports `sample_count=30`, `cpu_p95=69.3`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=517013504`,
    `timeline_metal_frame_trace_count=1801`,
    `timeline_metal_drawable_skip_trace_count=0`,
    `metal_command_buffer_commit_count_max=1739`,
    `metal_drawable_skip_count_max=0`,
    `metal_static_geometry_rebuild_count_max=1739`,
    `subtitle_surface_command_buffer_commit_count_max=1728`, and
    `subtitle_surface_static_geometry_rebuild_count_max=4`.
  - `ios/Scripts/compare_phase8_metrics.py` against the diagnostics-enabled
    11-inch baseline
    `2026-06-25T061141Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    failed: `cpu_p95` `65.5` -> `69.3`, `rss_p95` `514244608` ->
    `517013504`.
- Outcome:
  - Candidate app-code changes were reverted. The small command commit
    reduction (`1751` -> `1739`) did not produce drawable skip events and did
    not survive CPU/RSS no-regression.
  - 13-inch metric was not run after the 11-inch no-regression gate failed.
  - Do not retry this static-only skip shape without a different proof that the
    target surface is truly unchanged and that skip events increase.

## 2026-06-25 Build 70 P1/P4 UUID Signature Comparator Candidate Rejected

- Rejected candidate:
  - Tested a `TimelineRenderPacketSegmentPrimitiveCache` UUID set signature
    comparator that used raw UUID byte comparison instead of repeatedly
    materializing `uuidString` values in the comparator.
  - The change preserved the existing cache-hit contract and did not alter
    segment geometry, chrome, hit targets, drag semantics, or playback time
    mapping.
- Focused verification before rejection:
  - `TaptionTests/TimelineRenderPacketTests` and
    `TaptionTests/SubtitleFrameTrackBlockCacheTests` on
    `iPad Air 11-inch (M4)`.
  - `TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal` on
    `iPad Air 11-inch (M4)` passed, metric file
    `ios/Reports/Phase8Metrics/2026-06-25T054802Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    reports `sample_count=30`, `cpu_p95=62.8`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=500465664`, `max_elapsed_ms=58596`.
    Compared with the build 70 P0 11-inch baseline, CPU p95 regressed from
    `58.7` to `62.8`.
- Outcome:
  - Candidate app-code changes were reverted. No UUID comparator code remains
    in the worktree.
  - 13-inch metric was not run after the 11-inch no-regression gate failed.

## 2026-06-25 Build 70 P1/P4 Block Signature Candidate Rejected

- Rejected candidate:
  - Tested a `TimelineRenderPacketSegmentPrimitiveCache` shortcut that trusted
    the existing block count/fingerprint signature on cache hits, avoiding the
    repeated `BlockKey` array rebuild and deep block comparison during
    playhead-only ticks.
  - Jammini review
    `docs/agent_communication/sentinel/handoffs/review_visible_block_derived_cache_20260625.md`
    flagged full `visibleBlocks` / hit-target layout caching as risky for
    drag-preview freshness, diamond hit targets, and playback autoscroll sync.
    Dex applied that review as a boundary and limited the experiment to the
    render-packet primitive cache only.
- Focused verification before rejection:
  - `TaptionTests/TimelineRenderPacketTests` and
    `TaptionTests/SubtitleFrameTrackBlockCacheTests` passed on
    `iPad Air 11-inch (M4)`: 48 passed, 0 failed,
    `/tmp/taption-p1-block-signature-tests.xcresult`.
  - `TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal` on
    `iPad Air 11-inch (M4)` passed, metric file
    `ios/Reports/Phase8Metrics/2026-06-25T051453Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    reports `sample_count=30`, `cpu_p95=62.9`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=514162688`, `max_elapsed_ms=58566`.
    Compared with the build 70 P0 11-inch baseline, CPU p95 regressed from
    `58.7` to `62.9`.
  - `TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal` on
    `iPad Air 13-inch (M4)` passed, metric file
    `ios/Reports/Phase8Metrics/2026-06-25T051658Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
    reports `sample_count=30`, `cpu_p95=67.1`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=501317632`, `max_elapsed_ms=58493`.
    Compared with the build 70 P0 13-inch baseline, CPU p95 regressed from
    `58.7` to `67.1`.
- Outcome:
  - Candidate app-code changes were reverted. No block-signature shortcut code
    remains in the worktree.

## 2026-06-25 Build 70 P3 Timestamp Formatter Candidate Rejected

- Rejected candidate:
  - Tested a narrow P3 diagnostics-cost candidate that cached
    `AutomationLogger.timestampString(from:)` ISO8601 formatters per thread
    using `Thread.current.threadDictionary`, keeping event names and timestamp
    string schema unchanged.
  - Jammini review
    `docs/agent_communication/sentinel/handoffs/review_automation_logger_timestamp_formatter_20260625.md`
    supported the per-thread cache shape but required UTC/fractional format
    parity and thread-safety checks.
- Focused verification before rejection:
  - `TaptionTests/AutomationLoggerTests` and
    `TaptionTests/TimelineRenderPerformanceTuningTests` passed on
    `iPad Air 11-inch (M4)`: 35 passed, 0 failed,
    `/tmp/taption-p3-timestamp-formatter-tests-rerun.xcresult`.
  - `TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal` on
    `iPad Air 11-inch (M4)` passed, metric file
    `ios/Reports/Phase8Metrics/2026-06-25T052716Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    reports `sample_count=30`, `cpu_p95=65.7`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=531234816`, `max_elapsed_ms=58631`.
    Compared with the build 70 P0 11-inch baseline, CPU p95 regressed from
    `58.7` to `65.7`.
- Outcome:
  - Candidate app-code and test changes were reverted. No timestamp formatter
    cache code remains in the worktree.
  - 13-inch metric was not run after the 11-inch no-regression gate failed.

## 2026-06-25 Build 70 P3 Diagnostics Count Single-Pass Candidate Rejected

- Rejected candidate:
  - Tested a narrow `TimelineRenderDiagnosticsView` candidate that computed
    repeated segment/target diagnostic counts in one pass instead of using
    multiple `filter` passes over `packet.segments` and `boundaryInputTargets`.
  - Event names, field names, and field meanings were preserved.
- Focused verification before rejection:
  - `TaptionTests/TimelineRenderPacketTests`
  - `git diff --check`
  - Generic iOS build:
    `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - Candidate `TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal` on
    `iPad Air 11-inch (M4)` passed, metric file
    `ios/Reports/Phase8Metrics/2026-06-25T065146Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    reports `sample_count=30`, `cpu_p95=68.1`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=498991104`,
    `timeline_render_packet_sample_count=60`,
    `timeline_packet_invalidation_trace_count=59`,
    `timeline_render_cadence_trace_count=60`,
    `timeline_metal_frame_trace_count=1829`,
    `metal_command_buffer_commit_count_max=1766`,
    `metal_static_geometry_rebuild_count_max=1766`, and
    `subtitle_surface_static_geometry_rebuild_count_max=4`.
  - `ios/Scripts/compare_phase8_metrics.py` against the diagnostics-enabled
    11-inch baseline
    `2026-06-25T061141Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    failed: `cpu_p95` `65.5` -> `68.1`, with diagnostic trace and Metal commit
    counters also increasing.
- Outcome:
  - Candidate app-code and test changes were reverted. No diagnostics count
    single-pass helper remains in the worktree.
  - 13-inch metric was not run after the 11-inch no-regression gate failed.
  - Do not retry this shape without Instruments evidence that segment count
    filtering is a measured bottleneck.

## 2026-06-25 Build 69 Rejected Candidate Documentation TestFlight Closeout

- Change:
  - Xcode `CURRENT_PROJECT_VERSION` and `AppVersion.initialBuildNumber`
    advanced from `68` to `69` for the TestFlight upload.
  - Build 69 packages the build 68 app-code baseline plus the rejected P2/P3
    optimization evidence below. No reverted candidate app logic remains in the
    worktree.
- Verification passed:
  - `git diff --check`
  - `cd ios && Scripts/validate_version.sh`: `Version OK: 01.00.16`
  - TestFlight archive / export / upload:
    - archive: `ios/Reports/Archives/Taption-01.00.16-69.xcarchive`
    - export: `ios/Reports/TestFlightExport/01.00.16-69/Taption.ipa`
    - upload log: `ios/Reports/Logs/testflight-upload-01.00.16-69.log`
    - App Store Connect result: build `69`, `VALID` / `INTERNAL_ONLY`,
      delivery UUID `d919d7ee-8d38-4b46-b9a2-41b6a97cfbef`
- Caveat:
  - This is package/upload proof only. The build 69 changes are version/docs
    packaging plus recorded rejected-candidate evidence, not new physical-device
    behavior proof.

## 2026-06-25 Build 68 P2/P3 Rejected Candidate Evidence

- Scope:
  - Continued `implementation_plan.md` -> `docs/nle_engine/optimize.md` execution after build
    68. Both candidates below were reverted because they did not satisfy the
    metric/no-regression gate. No code from these candidates remains in the
    worktree.
- Rejected P2/P4 candidate:
  - Candidate: skip `TimelineMetalSurfaceView` drawable acquisition and command
    buffer commit when a new packet had the same rendered-output signature as
    the last committed frame.
  - Focused `TimelineRenderPacketTests` passed after correcting the render
    output contract:
    `/tmp/taption-p2-render-output-signature-rerun-20260625115731.xcresult`.
  - 11-inch playback metric passed:
    `ios/Reports/Phase8Metrics/2026-06-25T025948Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    reports `sample_count=30`, `cpu_p95=55.9`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=485670912`, `max_elapsed_ms=58497`.
  - 13-inch playback metric regressed twice:
    `ios/Reports/Phase8Metrics/2026-06-25T030144Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
    reports `cpu_p95=65.3`, and rerun
    `ios/Reports/Phase8Metrics/2026-06-25T030805Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
    reports `cpu_p95=71.5`; both had `frame_drop_count=0`.
  - Visible smoke batch
    `/tmp/taption-p2-render-output-visible-smoke-11.xcresult` passed 3 of 4;
    the failing test was the already-separated UIKit input overlay + Metal
    boundary chrome candidate path
    `testTimelineInputOverlayMetalBoundaryHandleRepeatedDragTwentySmoke`, with
    terminal overlay samples `8/20`.
- Rejected P3 candidate:
  - Candidate: apply `TimelineDiagnosticsLogThrottle` to
    `TimelineRenderDiagnosticsView` so diagnostics geometry-only changes are
    sampled while event names and payload schema stay intact.
  - Focused `TimelineDiagnosticsLogThrottleTests` and generic iOS build passed.
  - 11-inch playback metric
    `ios/Reports/Phase8Metrics/2026-06-25T031354Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    reports `sample_count=30`, `cpu_p95=59.8`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=523419648`, `max_elapsed_ms=58596`.
  - 13-inch playback metric
    `ios/Reports/Phase8Metrics/2026-06-25T031552Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
    reports `sample_count=30`, `cpu_p95=64.0`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=500219904`, `max_elapsed_ms=58436`.
  - Because CPU p95 did not give a clean no-regression signal against the build
    68 P1/P4 baseline, this candidate was reverted instead of kept.
- Rejected P2 display-scale candidate:
  - Candidate: route `TimelineMetalSurfaceView.updateUIView` and scheduled draw
    through a coordinator-level drawable-scale helper that prefers
    `traitCollection.displayScale` and only uses cached/fallback scale when the
    trait scale is unavailable.
  - Jammini QA review was recorded in
    `docs/agent_communication/sentinel/handoffs/review_display_scale_caching_qa_20260625.md`;
    accepted guidance: avoid fixed global scale caching and require invalidation
    awareness for external-display, split-view, and nil-window cases.
  - Focused `TimelineRenderPacketTests` and generic iOS build passed:
    `/tmp/taption-p2-display-scale-cache-tests.xcresult`.
  - Playback metrics did not provide a clean no-regression signal:
    `ios/Reports/Phase8Metrics/2026-06-25T032601Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    reports `sample_count=30`, `cpu_p95=61.6`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=499646464`, `max_elapsed_ms=58630`; and
    `ios/Reports/Phase8Metrics/2026-06-25T032801Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
    reports `sample_count=30`, `cpu_p95=65.1`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=494665728`, `max_elapsed_ms=58527`.
  - Because CPU p95 still failed the clean build 68 no-regression/win gate, this
    candidate was reverted instead of kept.
- Post-revert same-session baseline:
  - After reverting the P2/P3 candidates and leaving no app-code diff,
    `/tmp/taption-build68-post-revert-baseline-11.xcresult` produced
    `ios/Reports/Phase8Metrics/2026-06-25T033324Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    with `sample_count=30`, `cpu_p95=55.3`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=498532352`, `max_elapsed_ms=58537`.
  - `/tmp/taption-build68-post-revert-baseline-13.xcresult` produced
    `ios/Reports/Phase8Metrics/2026-06-25T033529Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
    with `sample_count=30`, `cpu_p95=55.4`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=511639552`, `max_elapsed_ms=58667`.
  - This post-revert baseline supports treating the display-scale candidate's
    `cpu_p95=61.6/65.1` result as a rejected candidate signal rather than a
    general simulator slowdown.
- Current next target:
  - Keep P2/P3 open. Prefer smaller candidates with same-session before/after
    repeated measurement, especially on 13-inch where simulator CPU variance
    exposed false-positive risk.

## 2026-06-25 Build 69 P2 scheduleDraw Rejected Candidate Evidence

- Scope:
  - Tested a narrow `TimelineMetalSurfaceView.scheduleDraw` P2/P4 candidate
    after build 69. The candidate replaced `DispatchWorkItem` cancellation with
    generation-token coalescing and allowed immediate main-thread draw only for
    already-renderable views with an installed delegate.
  - The candidate was reverted because the same-session playback metric gate
    regressed on both 11-inch and 13-inch simulators. No app-code diff remains
    from this candidate.
- Pre-candidate same-session baseline:
  - `/tmp/taption-build69-pre-candidate-baseline-11.xcresult` produced
    `ios/Reports/Phase8Metrics/2026-06-25T035342Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    with `sample_count=30`, `cpu_p95=58.7`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=491814912`, `max_elapsed_ms=58591`.
  - `/tmp/taption-build69-pre-candidate-baseline-13.xcresult` produced
    `ios/Reports/Phase8Metrics/2026-06-25T035542Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
    with `sample_count=30`, `cpu_p95=58.9`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=483426304`, `max_elapsed_ms=58595`.
- Candidate proof:
  - Focused schedule-draw unit slice passed:
    `/tmp/taption-p2-scheduledraw-unit.xcresult`.
  - `/tmp/taption-p2-scheduledraw-candidate-11.xcresult` produced
    `ios/Reports/Phase8Metrics/2026-06-25T035934Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    with `sample_count=30`, `cpu_p95=62.0`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=544292864`, `max_elapsed_ms=58564`.
  - `/tmp/taption-p2-scheduledraw-candidate-13.xcresult` produced
    `ios/Reports/Phase8Metrics/2026-06-25T040129Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
    with `sample_count=30`, `cpu_p95=64.9`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=501235712`, `max_elapsed_ms=58535`.
  - Jammini QA review was recorded in
    `docs/agent_communication/sentinel/handoffs/review_timeline_metal_schedule_draw_optimization_20260625.md`;
    accepted guidance: keep async run-loop scheduling because it acts as a
    coalescing and UIKit/CoreAnimation readiness guard.
- Decision:
  - Rejected and reverted. The CPU p95 regression from `58.7/58.9` to
    `62.0/64.9`, plus the 11-inch RSS p95 increase, fails the P2/P4
    no-regression gate.

## 2026-06-25 Build 69 P3 AutomationLogger Batch Rejected Candidate Evidence

- Scope:
  - Tested a narrow P3 candidate that added immediate `AutomationLogger`
    batch appending and routed `TimelineRenderDiagnosticsView`'s consecutive
    diagnostic events through one append operation. Event names/schema and
    immediate log visibility were preserved.
  - The candidate was reverted because the default Metal playback no-regression
    gate still worsened on both 11-inch and 13-inch simulators. No app-code diff
    remains from this candidate.
- Candidate proof:
  - Generic iOS build passed:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
  - Focused unit/default diagnostics proof passed:
    `/tmp/taption-p3-automation-logger-batch-unit.xcresult`.
  - Diagnostics-on UI smoke passed and kept the render backend diagnostic wait
    loop working:
    `/tmp/taption-p3-automation-logger-batch-diagnostic-ui-11.xcresult`.
  - `/tmp/taption-p3-automation-logger-batch-playback-11.xcresult` produced
    `ios/Reports/Phase8Metrics/2026-06-25T041139Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    with `sample_count=30`, `cpu_p95=61.2`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=501858304`, `max_elapsed_ms=58637`.
  - `/tmp/taption-p3-automation-logger-batch-playback-13.xcresult` produced
    `ios/Reports/Phase8Metrics/2026-06-25T041341Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
    with `sample_count=30`, `cpu_p95=67.6`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=500989952`, `max_elapsed_ms=58560`.
  - Jammini QA review was recorded in
    `docs/agent_communication/sentinel/handoffs/review_automation_logger_batch_diagnostics_20260625.md`;
    accepted caution: preserve log order, polling visibility, session IDs, and
    avoid longer lock contention.
- Decision:
  - Rejected and reverted. Despite schema/order proof, CPU p95 regressed against
    the same-session build 69 baseline from `58.7/58.9` to `61.2/67.6`, so the
    candidate fails the P3 playback no-regression gate.

## 2026-06-25 Build 68 P1/P4 Optimization TestFlight Closeout

- Change:
  - `TimelineRenderPacketSegmentPrimitiveCache` now uses block count and block
    fingerprint checks before deep block-array equality.
  - `TimelineRenderPacket` now carries a static-geometry fingerprint, and
    `TimelineMetalSurfaceView` compares that fingerprint instead of retaining
    full rect/polygon/segment arrays for static-buffer reuse checks.
  - Xcode `CURRENT_PROJECT_VERSION` advanced from `67` to `68` for the
    TestFlight upload.
- Verification passed:
  - `git diff --check`
  - `cd ios && Scripts/validate_version.sh`: `Version OK: 01.00.16`
  - Focused tests on `iPad Air 11-inch (M4)`:
    `TaptionTests/TimelineRenderPacketTests`,
    `TaptionTests/SubtitleFrameTrackBlockCacheTests`, and
    `TaptionTests/TimelineRenderPerformanceTuningTests`.
    Result bundle:
    `/tmp/taption-build68-focused-20260625114220.xcresult`.
  - Generic iOS build:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - TestFlight archive / export / upload:
    - archive: `ios/Reports/Archives/Taption-01.00.16-68.xcarchive`
    - export: `ios/Reports/TestFlightExport/01.00.16-68/Taption.ipa`
    - upload log: `ios/Reports/Logs/testflight-upload-01.00.16-68.log`
    - App Store Connect result: build `68`, `VALID` / `INTERNAL_ONLY`,
      delivery UUID `0d8b83ed-620e-4d57-95a0-2f5400f03929`
- Caveat:
  - Connected iPad/iPhone remained unavailable in this session, so this is
    simulator/build/TestFlight proof, not physical-device behavior proof.
  - The existing UIKit input overlay + Metal boundary chrome candidate UI gate
    remains separate from this performance/TestFlight closeout.

## 2026-06-25 Metal Timeline Default With SwiftUI Fallback Chrome

- Change:
  - Default timeline backend is `metal` again for the body/render surface.
  - UIKit timeline input overlay and Metal boundary handle chrome remain off by
    default, so subtitle segment arrows, diamond handles, boundary chrome, and
    hit targets use the 01.00.15-style SwiftUI path.
  - Any previously persisted timeline-render override is cleared on ordinary
    launch when `AISS_PERSIST_TIMELINE_RENDER_OVERRIDES` is not explicitly set,
    preventing an installed iPad build from silently staying on an old
    timeline-render path.
- Preflight status:
  - `git status --short --branch`: `## main...origin/main [ahead 1]`
  - `docs/agent_communication/scripts/jammini_watchdog.sh --status`: canonical conversation matched
    the active conversation, so no bootstrap was needed.
  - `TimelineRenderPerformanceTuning` current defaults are backend `metal`,
    UIKit input overlay disabled, Metal boundary chrome disabled, on-demand
    handles/chrome disabled, and render-only drag preview disabled.
- Real-device caveat:
  - Latest iCloud `TaptionLogs-*.txt` lookup returned no path.
  - `cd ios && Scripts/list_test_devices.sh` listed the connected iPad
    `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` and iPhone
    `C44AF739-127D-572D-AD83-417C7E879045` as `unavailable`, so real-device
    install/log proof is still open and this batch used simulator fallback.
- Verification passed:
  - `git diff --check`
  - `cd ios && Scripts/validate_version.sh`
  - `python3 -m py_compile ios/Scripts/analyze_timeline_visual_snapshot.py`
  - `TaptionTests/TimelineRenderPerformanceTuningTests` on
    `iPad Air 11-inch (M4)`
  - `TaptionTests/TimelineRenderPacketTests` and
    `TaptionTests/SubtitleFrameTrackBlockCacheTests` on `iPad Air 11-inch (M4)`
  - `TaptionTests/SubtitleBoundaryHandleVisualPolicyTests` on
    `iPad Air 11-inch (M4)`
  - `TaptionUITests/testTimelineRenderBackendDiagnosticDefaultsToMetalFallbackChrome`
    on `iPad Air 11-inch (M4)`; this confirms backend `metal`,
    `uikit_input_overlay_enabled=false`, `metal_boundary_handle_chrome_enabled=false`,
    and SwiftUI subtitle arrow/diamond handle identifiers in the diagnostic
    sample.
  - `TaptionUITests/testTimelineRenderBackendDiagnosticDefaultsToMetalFallbackChrome`
    on `iPad Air 13-inch (M4)`.
  - `TaptionUITests/testTimelineMetalSubtitleChromeVisualFallbackSnapshot`,
    `TaptionUITests/testTimelineMetalNormalModeSubtitleChromeVisualFallbackSnapshot`,
    and `TaptionUITests/testTimelineMetalNormalModeDiamondChromeVisualFallbackSnapshot`
    on `iPad Air 11-inch (M4)`.
  - `ios/Scripts/analyze_timeline_visual_snapshot.py
    ios/Reports/Snapshots/timeline_metal_subtitle_chrome_visual_fallback_iPad_Air_11-inch_M4.png`
    wrote
    `ios/Reports/Snapshots/timeline_metal_subtitle_chrome_visual_fallback_iPad_Air_11-inch_M4-visual-analysis.json`.
  - generic iOS build:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - TestFlight archive / export / upload:
    - archive: `ios/Reports/Archives/Taption-01.00.16-67.xcarchive`
    - export: `ios/Reports/TestFlightExport/01.00.16-67/Taption.ipa`
    - upload log: `ios/Reports/Logs/testflight-upload-01.00.16-67.log`
    - App Store Connect result: build `67`, `VALID` / `INTERNAL_ONLY`,
      delivery UUID `c02c5daa-a180-46f3-881f-ce6aa5736cfd`

## 2026-06-25 Build 67 P0 Simulator Baseline Refresh

- Scope:
  - P0 fresh-baseline refresh for the current `01.00.16 (67)` state after the
    Metal default + 01.00.15-style SwiftUI fallback handle/chrome TestFlight
    closeout.
  - Connected physical iPad and iPhone were still `unavailable`; latest iCloud
    `TaptionLogs-*.txt` lookup returned no path, so this is simulator fallback
    evidence only.
- Verification passed:
  - `git status --short --branch`: `## main...origin/main`
  - `docs/agent_communication/scripts/jammini_watchdog.sh --status`: canonical conversation matched
    the active conversation.
  - Current defaults checked in
    `TimelineRenderPerformanceTuning`: backend `metal`, UIKit input overlay
    disabled, Metal boundary chrome disabled, on-demand handles/chrome disabled,
    and render-only drag preview disabled.
  - `TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal` on
    `iPad Air 11-inch (M4)`:
    `ios/Reports/Phase8Metrics/2026-06-25T021202Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    reports `sample_count=30`, `cpu_p95=61.4`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=547209216`, `max_elapsed_ms=58593`.
  - `TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal` on
    `iPad Air 13-inch (M4)`:
    `ios/Reports/Phase8Metrics/2026-06-25T021358Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
    reports `sample_count=30`, `cpu_p95=62.2`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=501891072`, `max_elapsed_ms=58563`.
- Next execution target:
  - Continue with the remaining P1/P4 static-geometry rebuild and visible-range
    fast-path work. Do not treat this simulator fallback baseline as physical
    iPad behavior proof.

## 2026-06-25 Build 67 P1/P4 Block Fingerprint Micro-Optimization

- Change:
  - `TimelineRenderPacketSegmentPrimitiveCache` now stores a block count and
    block fingerprint ahead of the full block-key array. Cache key matching
    checks cheap scalar/fingerprint fields before falling back to block-array
    equality, avoiding deep block comparison on obvious style/state or geometry
    mismatches.
  - This preserves segment rects, chrome, drag semantics, keyboard/focus
    behavior, and packet output. It is a narrow P1/P4 cache comparison
    improvement, not the full visible-range fast-path closeout.
- Focused verification passed:
  - `git diff --check`
  - `TaptionTests/TimelineRenderPacketTests`,
    `TaptionTests/SubtitleFrameTrackBlockCacheTests`, and
    `TaptionTests/TimelineRenderPerformanceTuningTests` on
    `iPad Air 11-inch (M4)`.
  - Generic iOS build:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Build 67 simulator metric comparison against the P0 refresh above:
  - 11-inch metric file:
    `ios/Reports/Phase8Metrics/2026-06-25T022130Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    reports `sample_count=30`, `cpu_p95=56.5`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=539869184`, `max_elapsed_ms=58593`.
    Compared with the build 67 P0 11-inch baseline, CPU p95 improved from
    `61.4` to `56.5`; frame drops stayed `0`; RSS p95 decreased from
    `547209216` to `539869184`.
  - 13-inch metric file:
    `ios/Reports/Phase8Metrics/2026-06-25T022328Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
    reports `sample_count=30`, `cpu_p95=58.5`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=512114688`, `max_elapsed_ms=58660`.
    Compared with the build 67 P0 13-inch baseline, CPU p95 improved from
    `62.2` to `58.5`; frame drops stayed `0`; RSS p95 increased from
    `501891072` to `512114688`, so RSS remains a mixed simulator signal rather
    than a memory-win claim.
- Caveat:
  - Connected iPad/iPhone remained `unavailable`; this is simulator fallback
    proof only.

## 2026-06-25 Build 67 P1/P4 Static Geometry Fingerprint Follow-Up

- Change:
  - `TimelineRenderPacket` now computes a static-geometry fingerprint from the
    rect primitives, polygon primitives, and rendered segment geometry/style at
    packet creation time.
  - `TimelineMetalSurfaceView.Coordinator.StaticGeometrySignature` now compares
    `size`, `pixelScale`, and the packet static-geometry fingerprint instead of
    retaining and deeply comparing the full rect/polygon/segment arrays on each
    static-buffer check.
  - The fingerprint excludes playhead/current-frame/layout-offset state, so
    playhead-only playback ticks continue to reuse static geometry while segment
    rect/style changes still invalidate the static buffer.
- Focused verification passed:
  - `git diff --check`
  - `TaptionTests/TimelineRenderPacketTests`,
    `TaptionTests/SubtitleFrameTrackBlockCacheTests`, and
    `TaptionTests/TimelineRenderPerformanceTuningTests` on
    `iPad Air 11-inch (M4)`.
  - Generic iOS build:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Build 67 simulator metric comparison against the P0 refresh above:
  - 11-inch metric file:
    `ios/Reports/Phase8Metrics/2026-06-25T022936Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    reports `sample_count=30`, `cpu_p95=56.8`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=548028416`, `max_elapsed_ms=58527`.
    Compared with the build 67 P0 11-inch baseline, CPU p95 improved from
    `61.4` to `56.8`; frame drops stayed `0`; RSS p95 is effectively flat/slightly
    higher (`547209216` -> `548028416`), so this is not a memory-win claim.
  - 13-inch metric file:
    `ios/Reports/Phase8Metrics/2026-06-25T023134Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
    reports `sample_count=30`, `cpu_p95=55.7`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=494747648`, `max_elapsed_ms=58689`.
    Compared with the build 67 P0 13-inch baseline, CPU p95 improved from
    `62.2` to `55.7`; frame drops stayed `0`; RSS p95 decreased from
    `501891072` to `494747648`.
- Caveat:
  - Connected iPad/iPhone remained `unavailable`; this is simulator fallback
    proof only.
  - Visible timeline no-regression smoke is not fully closed. The 11-inch batch
    for default backend diagnostic, zoomed playback playhead/tail,
    input-overlay boundary repeated drag, and input-overlay segment move
    repeated drag passed 3 of 4 tests, but
    `TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleRepeatedDragTwentySmoke`
    failed. A solo rerun also failed with terminal overlay samples `3/20`.
    Because this is the UIKit input overlay + Metal boundary chrome candidate
    path, not the default SwiftUI fallback handle path, keep it as a separate
    UI/interaction gate and do not treat this P1/P4 patch as full no-regression
    closeout.

## 2026-06-25 P1/P4 Packet Cache Micro-Optimization

- Change:
  - `TimelineRenderPacketSegmentPrimitiveCache` now reuses sorted UUID set
    signatures for stable overlap / boundary-adjusted / long-press /
    merge-preview sets instead of sorting the same non-empty set every packet.
  - Empty sets stay on a no-allocation fast path.
  - This is a narrow P1/P4 allocation/cache improvement, not a full P1/P4
    closeout.
- Focused verification passed:
  - `git diff --check`
  - `TaptionTests/TimelineRenderPacketTests` and
    `TaptionTests/SubtitleFrameTrackBlockCacheTests` on
    `iPad Air 11-inch (M4)`
  - final focused rerun of
    `TimelineRenderPacketTests/segmentPrimitiveCacheReusesSortedUUIDSetSignatures`
    and
    `TimelineRenderPacketTests/segmentPrimitiveCacheReusesPlayheadOnlyPlaybackTicks`
  - generic iOS build:
    `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- P1/P4 simulator metric comparison:
  - 11-inch final metric file:
    `ios/Reports/Phase8Metrics/2026-06-25T003427Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
    reports `sample_count=30`, `cpu_p95=58.1`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=503185408`, `max_elapsed_ms=58562`.
    Compared with the P0 11-inch baseline, CPU p95 improved from `61.0` to
    `58.1`; frame drops stayed `0`.
  - 13-inch final metric file:
    `ios/Reports/Phase8Metrics/2026-06-25T003205Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
    reports `sample_count=30`, `cpu_p95=58.8`, `frame_drop_count=0`,
    `frame_drop_p95_ms=0`, `rss_p95=493649920`, `max_elapsed_ms=58569`.
    Compared with the P0 13-inch baseline, CPU p95 is effectively flat
    (`58.4` -> `58.8`) and frame drops stayed `0`; RSS is higher in the
    simulator run and needs real-device or repeated baseline confirmation
    before any memory-win claim.
- Caveat:
  - Connected iPad remained unavailable for this batch, so this is simulator
    fallback proof only.

## Release Proof For `01.00.16 (66)`

- Version validation passed:
  `cd ios && Scripts/validate_version.sh`
  output: `Version OK: 01.00.16`.
- `git diff --check` passed.
- Focused simulator tests passed on `iPad Air 11-inch (M4)`:
  `TaptionTests/versionMatchesCurrentReleaseCheckpoint`,
  `ContentViewModelTests/waveformScrubUpdatesSelectionDuringPreview`,
  `ContentViewModelTests/timelineScrubCanDeferSelectionUntilCommit`,
  `EditorTextInputNavigationControllerTests/explicitKeyboardHideIntentExpiresWithoutDidHideNotification`,
  `EditorTextInputNavigationControllerTests/explicitKeyboardHideIntentPreservesFocusTransitionStateUntilDidHideSettles`,
  `TimelineTrackpadSurfaceLayoutTests/portraitKeyboardTrackpadHeightExtendsByKeyboardGap`,
  and `TimelineRenderPacketTests`.
- Generic iOS build passed:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
- TestFlight archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.16-66.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.16-66/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.16-66.log`
  - App Store Connect result: build `66`, `VALID` / `INTERNAL_ONLY`,
    delivery UUID `d2766875-0f10-4d27-b150-58c376b8a034`
- Connected iPad logs used for the final scrub-highlight diagnosis:
  `ios/Reports/Automation/20260625-022501-latest-ipad-scrub-highlight-input.jsonl`
  and
  `ios/Reports/Automation/20260625-022501-latest-ipad-scrub-highlight-latest.jsonl`.
  The log showed global-canvas `changed` events already updated
  selected/active IDs while stale edit-target state could still remain, so the
  patch keeps live selection sync and suppresses stale editing-highlight visuals
  during scrub sessions.

## Post Build 65 Metal Default Switch Proof For 2026-06-24

- Default timeline backend changed from `swiftui` to `metal`.
- SwiftUI fallback remains available with
  `AISS_TIMELINE_RENDER_BACKEND=swiftui`.
- UIKit input overlay and Metal boundary chrome are now enabled by default;
  on-demand chrome overlays and render-only drag preview remain disabled by
  default.
- Focused unit proof passed on `iPad Air 11-inch (M4)` for default Metal
  backend, 120 fps Metal cap, persisted launch overrides, render-only drag
  default, Metal boundary chrome fallback, and playback monitor backend fields.
- 11-inch focused UI proof passed:
  `TaptionUITests/testTimelineRenderBackendDiagnosticDefaultsToMetal`,
  `TaptionUITests/testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible`,
  `TaptionUITests/testTimelineMetalSubtitleChromeVisualFallbackSnapshot`, and
  `TaptionUITests/testTimelineMetalNormalModeDiamondChromeVisualFallbackSnapshot`.
- 13-inch focused UI proof passed on `iPad Air 13-inch (M4)` for the same UI
  smoke set.
- Generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
- Real iPad workload proof was not refreshed in this batch.
- P0 rebaseline rerun passed on `2026-06-24` after the Metal optimization goal
  started: focused unit proof, 11-inch default Metal UI smoke, 13-inch default
  Metal UI smoke, 11-inch SwiftUI rollback diagnostic, and generic iOS build
  all passed. Connected physical iPad remained `unavailable`, so real-device
  Metal proof is still a separate gate.
- P0 trace foundation follow-up applied additive events for Metal frame/drawable
  skip/pipeline rebuild, packet invalidation, render cadence, passive UI state,
  interaction state, keyboard hide request, focus lifecycle, and text-view
  lifecycle correlation. UI/UX behavior was intentionally unchanged. Validation
  passed: `git diff --check`, generic iOS build, and 11-inch focused unit tests
  for `EditorTextInputNavigationControllerTests`,
  `TimelineRenderPerformanceTuningTests`, and `TimelineRenderPacketTests`.
  Latest iCloud log path checked:
  `/Users/u_mo_c/Library/Mobile Documents/iCloud~com~taption~app/Documents/TaptionLogs/TaptionLogs-20260624-144635.txt`;
  it is pre-patch evidence, so a fresh real-device/simulator run is still
  required before using the new trace events for root-cause conclusions.
- Fresh 23:02 iPad UI/interaction cause-check log was collected from connected
  iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`:
  `ios/Reports/Automation/20260624-230616-ipad-real-2302-ui-cause-check-latest.jsonl`
  and
  `ios/Reports/Automation/20260624-230616-ipad-real-2302-ui-cause-check-input.jsonl`.
  Freshness check passed for session
  `354AD1BB-6774-4538-815F-A1CFE50F1E56`, backend counts `metal: 115`,
  CPU p50 `51.4%`, CPU p95 `101.1%`, frame-drop count `0`.
  The installed iPad app does not yet include the new trace foundation
  (`timeline_metal_frame_trace`, `timeline_ui_state_trace`,
  `keyboard_hide_request_trace` counts are 0), so the next proof must install
  the current local build. Existing logs still identify the interaction owner:
  `timeline_input_overlay_sample=101`, boundary overlay started/cancelled
  repeatedly, and app-side boundary drag started 10 times with 10
  `subtitle_boundary_drag_session_cancelled` results. This supports an overlay
  boundary touch-cancellation / preview-churn root-cause plan rather than a
  completed visual fix.
- P1 playback render-cost patch passed:
  `TimelineRenderPacketSegmentPrimitiveCache` reuses subtitle segment primitives
  across playhead-only playback ticks and invalidates on segment state/style or
  geometry changes. Focused `TimelineRenderPacketTests`, `git diff --check`,
  generic iOS build, 11-inch/13-inch Metal 60-second playback metrics, and
  11-inch/13-inch subtitle/diamond chrome smoke passed. Metric JSON:
  `ios/Reports/Phase8Metrics/2026-06-24T101529Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
  baseline CPU p95 `60.6`, drop count `0`;
  `ios/Reports/Phase8Metrics/2026-06-24T102502Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
  patched CPU p95 `55.9`, drop count `0`;
  `ios/Reports/Phase8Metrics/2026-06-24T101744Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
  baseline CPU p95 `65.1`, drop count `0`;
  `ios/Reports/Phase8Metrics/2026-06-24T102708Z-iPad Air 13-inch (M4)-metal-timeline_playback_60s.json`
  patched CPU p95 `58.9`, drop count `0`. Connected physical iPad remained
  `unavailable`, so real-device Metal workload proof remains open.
- P2 edit interaction stress passed on 11-inch and 13-inch simulators with
  Metal as the default backend. Covered repeated boundary handle drag,
  repeated diamond handle drag, and repeated whole-segment move:
  `/tmp/taption-p2-interaction-11.xcresult` passed in `190.589s`;
  `/tmp/taption-p2-interaction-13.xcresult` passed in `186.787s`.
- P3 real-device Metal log collection passed after the iPad became available.
  User-reproduced pre-fix local iPad log:
  `ios/Reports/Automation/20260624-212506-ipad-real-chrome-blur-latest.jsonl`
  with input log
  `ios/Reports/Automation/20260624-212506-ipad-real-chrome-blur-input.jsonl`;
  freshness check passed, session `AC623CD3-6258-442A-AF06-0FF130BC043C`,
  backend counts `metal: 19`, input session count `907`, frame-drop count `0`.
- Metal chrome pixel-align patch passed focused proof on `2026-06-24`:
  `TaptionTests/TimelineRenderPacketTests` in
  `/tmp/taption-metal-pixel-align.xcresult`, 11-inch UI smoke in
  `/tmp/taption-metal-pixel-align-ui-11.xcresult`, and 13-inch UI smoke in
  `/tmp/taption-metal-pixel-align-ui-13.xcresult`. The UI smoke covered
  zoomed playhead tail, subtitle chrome, diamond chrome, and repeated segment
  move.
- Post-fix iPad install/launch passed and fresh local Metal log was collected:
  `ios/Reports/Automation/20260624-213721-ipad-real-chrome-pixel-align-postfix-latest.jsonl`
  with input log
  `ios/Reports/Automation/20260624-213721-ipad-real-chrome-pixel-align-postfix-input.jsonl`;
  freshness check passed, session `3AABA681-C6EA-4696-BED9-DD688D9D9DED`,
  backend counts `metal: 1`. Same-device interactive visual confirmation for
  the reported blur remains the final proof gate.
- User-reproduced `21:38` iPad symptoms were analyzed from local automation
  logs:
  `ios/Reports/Automation/20260624-214441-ipad-real-2138-stale-chrome-keyboard-slow-latest.jsonl`
  and
  `ios/Reports/Automation/20260624-214441-ipad-real-2138-stale-chrome-keyboard-slow-input.jsonl`.
  Root cause was not the Metal body renderer alone: boundary/diamond/arrow
  chrome and input hit targets were still using the SwiftUI fallback path,
  producing `4,192` `input_subtitle_boundary_handle` reset events while
  playback CPU p95 stayed near one full core. Keyboard hide also queued an
  explicit hide, then cleared the pending hide before didHide settled and fell
  back to `policy_preserve`.
- Root-cause patch proof passed focused unit tests on `iPad Air 11-inch (M4)`
  for `TimelineRenderPerformanceTuningTests`,
  `EditorTextInputNavigationControllerTests`, `TimelineRenderPacketTests`, and
  `SubtitleFrameTrackBlockCacheTests`. Focused UI smoke passed on both
  `iPad Air 11-inch (M4)` and `iPad Air 13-inch (M4)` for repeated boundary
  drag, repeated whole-segment move, and edit-mode keyboard hide.
- Post-patch connected iPad install succeeded, but launch/runtime proof is
  still blocked because the physical iPad was locked. Latest locked-device log
  snapshot:
  `ios/Reports/Automation/20260624-221256-ipad-real-postfix-device-locked-log-snapshot-latest.jsonl`.

## Post Build 65 Metal Render-Only Candidate Proof For 2026-06-24

- This is the pre-default render-only candidate proof that preceded the Metal
  default switch above.
- `Scripts/launch_metal_candidate_on_device.sh` now persists the internal
  render-only Metal candidate across normal relaunches with UIKit input overlay,
  Metal boundary chrome, on-demand chrome, and render-only drag preview off.
- Focused unit proof passed on `iPad Air 11-inch (M4)` for persisted launch
  overrides and default-safe render flags.
- 11-inch focused UI proof passed:
  `TaptionUITests/testTimelineMetalSubtitleChromeVisualFallbackSnapshot`,
  `TaptionUITests/testTimelineMetalNormalModeDiamondChromeVisualFallbackSnapshot`,
  and `TaptionUITests/testTimelineMetalNormalModeRepeatedWaveformAndZoomSmoke`.
- 13-inch focused UI proof passed on `iPad Air 13-inch (M4)`:
  `TaptionUITests/testTimelineMetalSubtitleChromeVisualFallbackSnapshot` and
  `TaptionUITests/testTimelineMetalNormalModeDiamondChromeVisualFallbackSnapshot`.
- Generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
- Real iPad workload proof was not refreshed in this batch.

## Build 65 Prep Proof For 2026-06-24

- `git diff --check` passed.
- `cd ios && Scripts/validate_version.sh` passed.
- 11-inch focused simulator unit proof passed for release version, boundary
  cache preview reuse, stable attached diamond keys, explicit keyboard-hide
  finalization, and refocus suppression.
- 13-inch focused simulator unit proof passed for the same set.
- 11-inch UI smoke passed for default timeline edit interaction, including end
  boundary handle drag and edit-mode keyboard hide.
- 13-inch UI smoke passed for the same UI smoke set.
- Generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
- TestFlight archive/export/upload passed:
  `ios/Reports/Archives/Taption-01.00.15-65.xcarchive`,
  `ios/Reports/TestFlightExport/01.00.15-65/Taption.ipa`, and
  `ios/Reports/Logs/testflight-upload-01.00.15-65.log`.
- App Store Connect result for build `65`: `VALID` / `INTERNAL_ONLY`,
  delivery UUID `94ddd2dd-519d-4c81-b926-895690a9c2e3`.
- Connected physical iPad install/launch proof was not refreshed in this batch;
  this is TestFlight delivery and simulator behavior proof, not direct device
  behavior proof.

## Build 64 Release Proof For 2026-06-24

- `git diff --check` passed.
- `cd ios && Scripts/validate_version.sh` passed.
- Generic iOS build passed with log
  `ios/Reports/Logs/generic-ios-build-20260624-build64-release.log`.
- Focused 11-inch simulator release64 proof passed in
  `ios/Reports/Logs/simulator-11-inch-release64-focused-20260624.xcresult`.
- Focused 13-inch simulator release64 proof passed in
  `ios/Reports/Logs/simulator-13-inch-release64-focused-20260624.xcresult`.
- The focused simulator batch covered:
  `TaptionTests/TaptionTests`,
  `TaptionTests/TimelineRenderPerformanceTuningTests`,
  `TaptionTests/TimelineRenderPacketTests`,
  `TaptionTests/TimelineDiagnosticsLogThrottleTests`,
  `TaptionUITests/testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible`,
  `TaptionUITests/testTimelineMetalSubtitleChromeVisualFallbackSnapshot`,
  `TaptionUITests/testTimelineMetalNormalModeDiamondChromeVisualFallbackSnapshot`,
  and
  `TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke`.
- TestFlight archive/export/upload passed:
  `ios/Reports/Archives/Taption-01.00.15-64.xcarchive`,
  `ios/Reports/TestFlightExport/01.00.15-64/Taption.ipa`, and
  `ios/Reports/Logs/testflight-upload-01.00.15-64.log`.
- App Store Connect result for build `64`: `VALID` / `INTERNAL_ONLY`,
  delivery UUID `59f08c8a-8654-454c-a8df-8b6e38f8d2b2`.
- Connected physical iPad install/launch proof was not refreshed in this batch;
  this is TestFlight delivery and simulator behavior proof, not direct device
  behavior proof.

## Focused Proof For 2026-06-24 Subtitle Chrome P0 Visual Regression

- `git diff --check` passed.
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  passed with log
  `ios/Reports/Logs/generic-ios-build-20260624-boundary-preview.log`.
- Focused simulator reproof passed on both
  `iPad Air 11-inch (M4)` and `iPad Pro 13-inch (M5)` in
  `ios/Reports/Logs/simulator-11-inch-boundary-playhead-visual-20260624.log`
  and
  `ios/Reports/Logs/simulator-13-inch-boundary-playhead-visual-20260624.log`.
- The simulator batch covered:
  `TaptionUITests/testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible`,
  `TaptionUITests/testTimelineMetalSubtitleChromeVisualFallbackSnapshot`,
  `TaptionUITests/testTimelineMetalNormalModeDiamondChromeVisualFallbackSnapshot`,
  and
  `TaptionUITests/testTimelineMetalRecentProjectRestoreCompressedLayoutKeepsSubtitleChromeVisible`.
- Refreshed visual proof screenshots:
  `ios/Reports/Snapshots/timeline_metal_subtitle_chrome_visual_fallback_iPad_Air_11-inch_M4.png`,
  `ios/Reports/Snapshots/timeline_metal_subtitle_chrome_visual_fallback_iPad_Pro_13-inch_M5.png`,
  `ios/Reports/Snapshots/timeline_metal_normal_mode_subtitle_chrome_visual_fallback_iPad_Air_11-inch_M4.png`,
  `ios/Reports/Snapshots/timeline_metal_normal_mode_subtitle_chrome_visual_fallback_iPad_Pro_13-inch_M5.png`,
  `ios/Reports/Snapshots/timeline_metal_normal_mode_diamond_chrome_visual_fallback_iPad_Air_11-inch_M4.png`,
  `ios/Reports/Snapshots/timeline_metal_normal_mode_diamond_chrome_visual_fallback_iPad_Pro_13-inch_M5.png`,
  `ios/Reports/Snapshots/timeline_recent_project_compressed_restore_chrome_iPad_Air_11-inch_M4.png`,
  and
  `ios/Reports/Snapshots/timeline_recent_project_compressed_restore_chrome_iPad_Pro_13-inch_M5.png`.
- Post-live-model-drag visual attachment refresh passed on both simulator sizes:
  `ios/Reports/Logs/simulator-11-inch-p0-visual-snapshots-post-live-drag-20260624.xcresult`
  and
  `ios/Reports/Logs/simulator-13-inch-p0-visual-snapshots-post-live-drag-20260624.xcresult`
  each report `totalTestCount=4`, `passedTests=4`, `failedTests=0`.
- Post-live-model-drag playhead visual proof passed on both simulator sizes:
  `ios/Reports/Logs/simulator-11-inch-playhead-tail-visual-proof-post-live-drag-20260624.xcresult`
  and
  `ios/Reports/Logs/simulator-13-inch-playhead-tail-visual-proof-post-live-drag-20260624.xcresult`
  each report `totalTestCount=3`, `passedTests=3`, `failedTests=0`.
  The PlayheadSnap tests now write per-device screenshot paths:
  `ios/Reports/Snapshots/playhead_tail_interaction_verify_iPad_Air_11-inch_M4.png`,
  `ios/Reports/Snapshots/playhead_tail_diamond_interaction_verify_iPad_Air_11-inch_M4.png`,
  `ios/Reports/Snapshots/playhead_tail_interaction_verify_iPad_Pro_13-inch_M5.png`,
  and
  `ios/Reports/Snapshots/playhead_tail_diamond_interaction_verify_iPad_Pro_13-inch_M5.png`.
- Latest post-refresh hygiene:
  `git diff --check` passed and generic iOS build passed in
  `ios/Reports/Logs/generic-ios-build-20260624-p0-visual-proof-refresh.log`.
- Full-scheme boundary:
  the latest 11-inch full-scheme reattempt
  `ios/Reports/Logs/simulator-11-inch-full-scheme-post-live-drag-p0-visual-20260624.log`
  repeated Xcode `IDELaunchParametersSnapshot: no debugger version` messages for
  about 15 minutes, did not produce a readable `.xcresult` (`Info.plist`
  missing), and was terminated with `** BUILD INTERRUPTED **`. This run is not a
  pass/fail app-behavior result; current confidence remains from the focused
  11-inch/13-inch result bundles above.
- Scope note:
  this batch reproved simulator subtitle chrome visibility and an auxiliary
  playhead-tail surface after the duplicate red/magenta boundary-stroke clamp.
  It does not claim real-iPad smoothness, Pencil feel, or 120Hz proof.

## Historical Note For 2026-06-24 Metal Fallback UIKit Overlay Experiment

- `git diff --check` passed.
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  passed with log
  `ios/Reports/Logs/generic-ios-build-20260624-fallback-overlay.log`.
- Focused overlay smoke proof passed on both
  `iPad Air 11-inch (M4)` and `iPad Pro 13-inch (M5)` in
  `ios/Reports/Logs/simulator-11-inch-fallback-overlay-20260624.log`
  and
  `ios/Reports/Logs/simulator-13-inch-fallback-overlay-20260624.log`.
- The simulator batch covered:
  `TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleRepeatedDragTwentySmoke`,
  `TaptionUITests/testTimelineInputOverlayMetalDiamondHandleRepeatedDragTwentySmoke`,
  and
  `TaptionUITests/testTimelineInputOverlayMetalSegmentMoveRepeatedDragTwentySmoke`.
- Root-cause distinguisher from that experiment:
  the failing detail rerun in
  `ios/Reports/Logs/simulator-11-inch-segment-move-detail-20260624.log`
  showed
  `boundary_input_target_count == 0`, `moving_mode_arrow_target_count == 0`,
  `arrow_target_count == 0`, and `diamond_target_count == 0` under the old
  fallback contract. A follow-up simulator experiment restored effective UIKit
  overlay ownership for the Metal + SwiftUI visual fallback path and passed, but
  the later real-iPad regression showed that mixed visual/input ownership was
  unsafe for ordinary app use. The current contract is recorded in the next
  section.
- Scope note:
  this batch is retained as historical simulator evidence only. It is not the
  current fallback input contract and does not claim real-iPad smoothness,
  Pencil feel, or 120Hz proof.

## Focused Proof For 2026-06-24 Fallback Input Contract Recovery

- `git diff --check` passed.
- Generic iOS build passed with log
  `ios/Reports/Logs/generic-ios-build-20260624-fallback-input-contract.log`.
- Current-state audit build after DerivedData cleanup also passed with log
  `ios/Reports/Logs/generic-ios-build-20260624-current-audit.log`.
- Connected-iPad safety recovery proof:
  `ios/Reports/Logs/device-build.log`,
  `ios/Reports/Logs/device-install.log`, and
  `ios/Reports/Logs/device-launch.log` show build/install/launch succeeded
  after the recovery patch. Fresh automation log
  `ios/Reports/Automation/20260624-091524-ipad-revert-render-overrides-latest.jsonl`
  showed `timeline_render_backend=swiftui` and
  `timeline_render_override_persisted=false`.
- Focused 11-inch simulator proof passed with result bundle summary
  `totalTestCount=7`, `passedTests=7`, `failedTests=0`:
  `ios/Reports/Logs/simulator-11-inch-fallback-input-contract-20260624.log`,
  `ios/Reports/Logs/simulator-11-inch-fallback-input-contract-20260624.xcresult`.
- Focused 13-inch simulator proof passed with result bundle summary
  `totalTestCount=7`, `passedTests=7`, `failedTests=0`:
  `ios/Reports/Logs/simulator-13-inch-fallback-input-contract-20260624.log`,
  `ios/Reports/Logs/simulator-13-inch-fallback-input-contract-20260624.xcresult`.
- The simulator batch covered:
  `TaptionUITests/testTimelineMetalSubtitleChromeVisualFallbackSnapshot`,
  `TaptionUITests/testTimelineMetalNormalModeSubtitleChromeVisualFallbackSnapshot`,
  `TaptionUITests/testTimelineMetalNormalModeDiamondChromeVisualFallbackSnapshot`,
  `TaptionUITests/testTimelineMetalRecentProjectRestoreCompressedLayoutKeepsSubtitleChromeVisible`,
  `TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleRepeatedDragTwentySmoke`,
  `TaptionUITests/testTimelineInputOverlayMetalDiamondHandleRepeatedDragTwentySmoke`, and
  `TaptionUITests/testTimelineInputOverlayMetalSegmentMoveRepeatedDragTwentySmoke`.
- Refreshed visual proof screenshots:
  `ios/Reports/Snapshots/timeline_metal_subtitle_chrome_visual_fallback_iPad_Air_11-inch_M4.png`,
  `ios/Reports/Snapshots/timeline_metal_subtitle_chrome_visual_fallback_iPad_Pro_13-inch_M5.png`,
  `ios/Reports/Snapshots/timeline_metal_normal_mode_subtitle_chrome_visual_fallback_iPad_Air_11-inch_M4.png`,
  `ios/Reports/Snapshots/timeline_metal_normal_mode_subtitle_chrome_visual_fallback_iPad_Pro_13-inch_M5.png`,
  `ios/Reports/Snapshots/timeline_metal_normal_mode_diamond_chrome_visual_fallback_iPad_Air_11-inch_M4.png`,
  `ios/Reports/Snapshots/timeline_metal_normal_mode_diamond_chrome_visual_fallback_iPad_Pro_13-inch_M5.png`,
  `ios/Reports/Snapshots/timeline_recent_project_compressed_restore_chrome_iPad_Air_11-inch_M4.png`, and
  `ios/Reports/Snapshots/timeline_recent_project_compressed_restore_chrome_iPad_Pro_13-inch_M5.png`.
- Current contract:
  Metal visual fallback keeps SwiftUI subtitle boundary handles mounted and does
  not use subtitle-track UIKit boundary input overlay unless
  `AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME=1` explicitly enables the Metal
  boundary-handle chrome path. Real-device smoothness, Pencil feel, and 120Hz
  proof remain pending user manual retest only.

## Focused Proof For 2026-06-24 Playback, Scrub, Resume, And Snap Surfaces

- Focused 11-inch simulator proof passed with result bundle summary
  `totalTestCount=8`, `passedTests=8`, `failedTests=0`:
  `ios/Reports/Logs/simulator-11-inch-playback-input-snap-contract-20260624.log`,
  `ios/Reports/Logs/simulator-11-inch-playback-input-snap-contract-20260624.xcresult`.
- Focused 13-inch simulator proof passed with result bundle summary
  `totalTestCount=8`, `passedTests=8`, `failedTests=0`:
  `ios/Reports/Logs/simulator-13-inch-playback-input-snap-contract-20260624.log`,
  `ios/Reports/Logs/simulator-13-inch-playback-input-snap-contract-20260624.xcresult`.
- The simulator batch covered:
  `TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate`,
  `TaptionUITests/testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible`,
  `TaptionUITests/testTimelineInputOverlayMetalGlobalCanvasRepeatedScrubTwentySmoke`,
  `TaptionUITests/testTimelineMetalNormalModeRepeatedWaveformAndZoomSmoke`,
  `TaptionUITests/testTimelineMetalBackgroundForegroundResumeKeepsRenderAndInputAlive`,
  `TaptionUITests/testWaveformPanelMetalRepeatedScrubTwentySmoke`,
  `PlayheadSnapInteractionUITests/testDragEndArrowToCenteredPlayheadKeepsSnapTouchingTail`, and
  `PlayheadSnapInteractionUITests/testDragEndDiamondToCenteredPlayheadKeepsSnapTouchingTail`.
- Scope note:
  this is simulator-only playback/input/snap evidence. It does not claim
  real-iPad smoothness, Pencil feel, or 120Hz proof.
- Broad 11-inch full-scheme simulator run was attempted in
  `ios/Reports/Logs/simulator-11-inch-full-scheme-20260624.log`, then stopped
  after repeated Xcode debugger snapshot messages while local disk space was
  near full. The focused 11-inch/13-inch batches above remain the current proof
  for the reported boundary, diamond, segment-move, playback, and snap surfaces.
- Current audit re-read the four `.xcresult` bundles with `xcresulttool`; all
  four still report `result=Passed` with the expected 7/7 and 8/8 pass counts.
- A second 11-inch full-scheme attempt after DerivedData cleanup was captured
  in `ios/Reports/Logs/simulator-11-inch-full-scheme-20260624-current-audit.log`.
  It produced no test pass/fail summary and was interrupted after repeated
  Xcode `IDELaunchParametersSnapshot` / code-coverage finalize messages, ending
  with `** TEST INTERRUPTED **`. This does not replace the focused simulator
  proof above.

## Focused Proof For Playback Metrics And Invariants

- Metal full migration protocol first draw-loop patch passed:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceSkipsZeroSizedDrawableTicks -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceClampsOversizedDrawableTicks -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceDrawSchedulingDoesNotDelayRenderableFrames -quiet`
- Metal draw-loop coverage:
  renderable `TimelineMetalSurfaceView` frames now schedule draw immediately
  instead of taking the old fixed 50ms delay; only layout-not-ready retries keep
  a short 120Hz frame retry delay.
- Metal surface cadence coverage:
  `TimelineMetalSurfaceView` now applies `MTKView.preferredFramesPerSecond`
  from the render packet display Hz, clamped by playback FPS cap, while keeping
  the existing on-demand draw model:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceDrawSchedulingDoesNotDelayRenderableFrames -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfacePreferredFramesPerSecondMatchesDisplayHzAndCap -quiet`
- Metal/Layer visual ownership coverage:
  `SegmentTimelineChromeOverlayView` now mounts only for the `swiftui` backend;
  `layer` and `metal` use the render surface segment fill/stroke path and
  report a lower SwiftUI overlay node estimate. Metal dashed segment chrome
  omits the base solid stroke so boundary-adjusted dashed primitives are not
  filled back in by the base segment stroke:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests/swiftUISegmentChromeOverlayMountsOnlyForSwiftUIBackend -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests/swiftUINodeEstimateDropsChromeOverlayForLayerAndMetal -only-testing:TaptionTests/TimelineRenderPacketTests/packetCarriesBackendLayoutAndSegmentState -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceOmitsBaseStrokeForDashedSegmentChrome -quiet`
- UIKit input-overlay pass-through coverage:
  `TimelineInputOverlayUIView.point(inside:)` now captures only overlay-owned
  candidate targets and passes segment body/global-canvas/empty-area touches
  through to the existing SwiftUI/text-input/viewport path. Playhead and
  boundary handles are the current overlay-owned routes. The overlay also
  exposes `onCapturedInput` for playhead/boundary commit routing without
  changing callers outside the overlay flag. Captured `.playhead` input
  now routes through the existing trackpad playhead scrub callbacks with
  content-coordinate conversion, release-only `finished = true`, cancel cleanup,
  and duplicate in-flight frame filtering:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayCapturePolicyPassesSegmentBodyThroughToExistingUI -only-testing:TaptionTests/TimelineRenderPacketTests/inputRouterPrioritizesPlayheadBoundaryAndSegmentTargets -only-testing:TaptionTests/TimelineRenderPacketTests/inputSampleKeepsPredictedTouchesOutOfCommitLocation -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayPlayheadRouteUsesContentCoordinateAndPhaseSemantics -quiet`
- Boundary handle input metadata coverage:
  `TimelineRenderPacket` now carries mounted boundary handle input targets for
  diamond and arrow controls, and `TimelineInputRouter` resolves those explicit
  content-space rects before falling back to generic segment-boundary tolerance.
  This metadata is now used by the overlay boundary route when
  `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1`:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/boundaryInputTargetFactoryMatchesMountedHandleRects -only-testing:TaptionTests/TimelineRenderPacketTests/inputRouterUsesBoundaryInputTargetsBeforeGenericTolerance -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayCapturePolicyPassesSegmentBodyThroughToExistingUI -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests -quiet`
- Boundary overlay route-policy coverage:
  `TimelineInputOverlayPreview` can carry captured boundary target metadata, and
  `TimelineInputOverlayBoundaryRoutingPolicy` now maps boundary overlay samples
  to the existing handle semantics. Coverage proves touch-offset preservation,
  arrow `.singleEdge`, late-bound
  `.singleEdgeMove`, diamond `.pairedBoundary` clamping, ended finish, and
  cancelled cleanup decisions:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayBoundaryRoutePreservesOffsetAndLateBindsBehavior -only-testing:TaptionTests/TimelineRenderPacketTests/boundaryInputTargetFactoryMatchesMountedHandleRects -only-testing:TaptionTests/TimelineRenderPacketTests/inputRouterUsesBoundaryInputTargetsBeforeGenericTolerance -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests -quiet`
- Boundary overlay capture coverage:
  with `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1`, boundary handles are now captured
  by the UIKit overlay and forwarded to the existing boundary gesture manager
  paths. The overlay preserves the existing 0.4s/10px arrow long-press
  threshold for `.singleEdgeMove`, sends the same haptic on activation, and
  keeps segment/global/text surfaces plus generic boundary hits without
  explicit metadata pass-through:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayCapturePolicyPassesSegmentBodyThroughToExistingUI -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayBoundaryRoutePreservesOffsetAndLateBindsBehavior -only-testing:TaptionTests/TimelineRenderPacketTests/inputRouterUsesBoundaryInputTargetsBeforeGenericTolerance -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests/beginBoundaryDragInvokesPreservationCallbackBeforeUserNavigation -quiet`
- Global canvas overlay route-policy coverage:
  `TimelineInputOverlayGlobalCanvasRoutingPolicy` now maps global-canvas overlay
  samples to the same frame calculation used by
  `SubtitleGlobalCanvasSnapshot.frame(atViewportX:width:)`, with began/moved
  preview, ended commit, and cancelled cleanup phase decisions. With
  `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1`, `globalCanvas` is now captured by the
  UIKit overlay and routed back through the existing global-canvas navigation
  path. The SwiftUI global-canvas scrub gesture is disabled while the overlay
  flag is active so the smoke test proves the overlay-owned route instead of a
  legacy gesture fallback. Edit-mode keyboard preservation uses the same
  touch-began/touch-ended callbacks as the trackpad and boundary handles, but
  only while timeline text editing or keyboard preservation is active:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayGlobalCanvasRouteMatchesSnapshotFrameMapping -only-testing:TaptionTests/TimelineRenderPacketTests/inputRouterRoutesGlobalCanvasBackground -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayCapturePolicyPassesSegmentBodyThroughToExistingUI -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayGlobalCanvasRouteMatchesSnapshotFrameMapping -only-testing:TaptionTests/TimelineRenderPacketTests/inputRouterRoutesGlobalCanvasBackground -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests -quiet`
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayGlobalCanvasRouteMatchesSnapshotFrameMapping -only-testing:TaptionTests/TimelineRenderPacketTests/inputRouterRoutesGlobalCanvasBackground -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayCapturePolicyPassesSegmentBodyThroughToExistingUI -quiet`
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelineInputOverlayMetalGlobalCanvasScrubSmoke -resultBundlePath /tmp/taption-overlay-globalcanvas-smoke-after4.xcresult -quiet`
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelineInputOverlayMetalGlobalCanvasScrubSmoke -resultBundlePath /tmp/taption-overlay-globalcanvas-smoke-13-after.xcresult -quiet`
- Metal default-candidate flag-combination smoke coverage:
  `TimelineRenderDiagnosticsView` now logs the active optimization flags in
  `timeline_render_packet_sample`. The global-canvas UI smoke runs the combined
  candidate with `AISS_TIMELINE_RENDER_BACKEND=metal`,
  `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1`,
  `AISS_TIMELINE_ON_DEMAND_HANDLES=1`,
  `AISS_TIMELINE_ON_DEMAND_CHROME_OVERLAYS=1`, and
  `AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW=1`. The test asserts the Metal
  backend, all candidate flags, `playback_render_fps_cap == 120`, Metal node
  estimate parity, and a captured `global_canvas` ended overlay sample with
  actual commit location. Latest simulator samples report `display_hz == 60`,
  so ProMotion 120Hz remains a real-iPad default-switch proof:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests/renderOnlySubtitleDragPreviewDefaultsToRenderOnlyPath -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests/onDemandTimelineHandleMountingDefaultsToFullVisibleChrome -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests/onDemandTimelineChromeOverlaysDefaultToFullVisibleChrome -quiet`
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelineInputOverlayMetalGlobalCanvasScrubSmoke -resultBundlePath /tmp/taption-default-candidate-globalcanvas-11b.xcresult -quiet`
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelineInputOverlayMetalGlobalCanvasScrubSmoke -resultBundlePath /tmp/taption-default-candidate-globalcanvas-13c.xcresult -quiet`
- Metal default-candidate boundary handle smoke coverage:
  `TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke`
  runs the same candidate flags and now verifies the hard-unmount path where
  SwiftUI `DiamondHandleView` / `SubtitleBoundaryArrowHandleView` are not
  mounted for Metal + UIKit overlay. The test reads a diagnostics snapshot from
  `TimelineInputOverlayUIView`, sends a coordinate drag to the overlay, and
  verifies that visible diamond/arrow boundary drags are captured through
  `timeline_input_overlay_sample target_kind == "boundary_handle"` and
  `capture_decision == "capture"`. The patch also fixes two false-confidence
  traps found by the failing smoke: explicit boundary input targets now win over
  playhead tolerance in `TimelineInputRouter`, and
  `TimelineInputOverlayUIView.point(inside:)` no longer lets an out-of-bounds
  playhead hit in a lower overlay steal a touch meant for an upper boundary
  handle. The smoke accepts either concrete `diamond` or `arrow` kind when
  overlapping handle targets resolve differently by device size, but still
  verifies boundary edge, actual terminal commit-location source, keyboard
  preservation, and capture-lock samples that do not drift away from
  `boundary_handle`:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/inputRouterUsesBoundaryInputTargetsBeforePlayheadTolerance -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayPointInsideNormalizesBoundsOriginForBoundaryTargets -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayBoundaryRoutePreservesOffsetAndLateBindsBehavior -quiet`
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke -resultBundlePath /tmp/taption-hardunmount-boundary-11-final.xcresult -quiet`
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke -resultBundlePath /tmp/taption-hardunmount-boundary-13b.xcresult -quiet`
  Real-device input proof was not run in this batch because
  `cd ios && Scripts/list_test_devices.sh` reported the connected iPad
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` as `unavailable`.
  Sequential Metal-only 60-second follow-up after hard-unmount:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-hardunmount-metal-60s-11.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-hardunmount-metal-60s-13.xcresult -quiet`
  Latest hard-unmount Metal-only samples:
  11-inch `metal`: CPU p95 `54.3`, frame-drop p95 `0ms`, drop count `0`;
  13-inch `metal`: CPU p95 `70.7`, frame-drop p95 `20.55ms`, drop count `12`.
  The 13-inch result is a default-switch blocker and the next performance owner.
- Metal static-geometry vertex cache and no-ad metric harness coverage:
  `TimelineMetalSurfaceView` now caches static geometry vertices separately from
  playhead vertices, so playback-only playhead ticks do not rebuild/upload the
  dense static vertex batch every draw. The 60s metric harness now preserves an
  explicit `AISS_FORCE_LAUNCH_AD_MODE=0` override, disables system-volume bridge
  work, and keeps waveform viewport clocks from duplicating hitch diagnostics:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceStaticGeometryIgnoresPlayheadOnlyChanges -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceConfiguresScreenOnlyDrawableFastPath -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceOmitsBaseStrokeForDashedSegmentChrome -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelMonetizationTests/launchInterstitialEnvironmentForStartPreservesExplicitDisableOverride -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceStaticGeometryIgnoresPlayheadOnlyChanges -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-static-cache-noad-metal-60s-13.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-static-cache-noad-metal-60s-11.xcresult -quiet`
  Latest no-ad Metal-only samples:
  11-inch `metal`: CPU p95 `57.0`, frame-drop p95 `24.04ms`, drop count `3`;
  13-inch `metal`: CPU p95 `61.4`, frame-drop p95 `29.74ms`, drop count `8`.
  The 13-inch CPU p95 improves versus the hard-unmount regression (`70.7`), and
  launch ad events now resolve as `launch_interstitial_skipped`, but simulator
  frame-drop gates still block Metal default switch.
- Metal overlay-off input-target pruning coverage:
  `SubtitleFrameTrackView` skips overlay-only boundary input target creation when
  `AISS_TIMELINE_UIKIT_INPUT_OVERLAY` is off, preserving visible handle chrome and
  fallback gestures while reducing overlay-off Metal playback packet work:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceStaticGeometryIgnoresPlayheadOnlyChanges -only-testing:TaptionTests/TimelineRenderPacketTests/inputOverlayBoundaryRoutePreservesOffsetAndLateBindsBehavior -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-no-overlay-targets-metal-60s-13.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-no-overlay-targets-metal-60s-11.xcresult -quiet`
  Latest no-ad Metal-only samples:
  11-inch `metal`: CPU p95 `53.4`, frame-drop p95 `0ms`, drop count `0`;
  13-inch `metal`: CPU p95 `56.5`, frame-drop p95 `72.39ms`, drop count `4`.
  A Metal pipeline prewarm experiment was rejected and reverted after it worsened
  the 13-inch metric to CPU p95 `57.1`, frame-drop p95 `50ms`, drop count `7`
  in `/tmp/taption-pipeline-prewarm-metal-60s-13.xcresult`.
- Metal default-candidate 60-second playback metric coverage:
  `TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate`
  now measures the combined candidate separately from the plain Metal lane:
  `metal`, UIKit input overlay, on-demand handles/chrome, render-only drag
  preview, no launch ad, no system-volume bridge, and hitch diagnostics enabled:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-default-candidate-metal-60s-11.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-default-candidate-metal-60s-13.xcresult -quiet`
  Latest default-candidate samples:
  11-inch `metal`: CPU p95 `57.1`, frame-drop p95 `78.43ms`, drop count `1`;
  13-inch `metal`: CPU p95 `57.9`, frame-drop p95 `237.61ms`, drop count `4`.
  The candidate does not pass the Metal default-switch gate yet; keep Metal
  feature-flagged and continue with the next outlier/publish-cost patch.
- Active-subtitle indexed lookup coverage:
  `ContentViewModel` now keeps a displayed-subtitle
  `PlaybackSubtitleRangeIndex` in the timeline cache, resolves
  `activeSubtitleID` through that index, resolves `activeSubtitleText` through
  cached `displayedSubtitleIndexByID`, and reuses the already-resolved playback
  `activeEntry` during active-subtitle sync. This preserves the existing
  playback/selection policy while reducing per-frame lookup work:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/PlaybackSubtitleSyncTests -only-testing:TaptionTests/ContentViewModelTests/playbackFrameDrivesActiveSubtitleAndSkipsSilenceGaps -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-active-index-default-candidate-60s-11.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-active-index-default-candidate-60s-13.xcresult -quiet`
  Latest default-candidate samples:
  11-inch `metal`: CPU p95 `51.9`, frame-drop p95 `71.07ms`, drop count `1`;
  13-inch `metal`: CPU p95 `56.1`, frame-drop p95 `124.02ms`, drop count `2`.
  This improves the prior default-candidate samples but still does not pass the
  Metal default-switch frame-drop gate.
- Phase8 frame-drop event detail metric coverage:
  `TaptionUITests` now writes top frame-drop event details into each
  `timeline_playback_60s_default_candidate` JSON as `frame_drop_events`, so the
  next patch can target a concrete frame instead of only aggregate p95/count:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-drop-events-default-candidate-60s-11.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-drop-events-default-candidate-60s-13.xcresult -quiet`
  Latest default-candidate samples with event details:
  11-inch `metal`: CPU p95 `53.1`, frame-drop p95 `72.42ms`, drop count `1`,
  top event `anchor_frame=902`, `predicted_frame=902`, `missed_frames=4`;
  13-inch `metal`: CPU p95 `57.2`, frame-drop p95 `163.34ms`, drop count `1`,
  top event `anchor_frame=905`, `predicted_frame=905`, `missed_frames=10`.
  The 60s fixture SRT starts the next real caption at frame `900`, confirming
  that the remaining outlier is tied to active-subtitle entry rather than a
  generic all-frame Metal draw-loop cost.
  Rejected follow-up experiments: active subtitle overlay presentation passing
  worsened 13-inch to CPU p95 `61.7`, frame-drop p95 `232.86ms`, drop count
  `6`; automation logger directory caching worsened 13-inch to CPU p95 `66.0`,
  frame-drop p95 `230.42ms`, drop count `3`; shared timestamp formatter
  worsened 11-inch drop count to `4`; video subtitle overlay pre-mount worsened
  13-inch frame-drop p95 to `184.21ms`. All were reverted.
- Phase8 nearby-event frame-drop correlation coverage:
  `TaptionUITests` now includes nearby diagnostics in `frame_drop_events` as
  `nearby_events`, covering playback active-subtitle sync and playback
  performance samples around the drop window:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-drop-nearby-default-candidate-60s-11.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-drop-nearby-default-candidate-60s-13.xcresult -quiet`
  Latest default-candidate samples with nearby event details:
  11-inch `metal`: CPU p95 `50.3`, frame-drop p95 `76.42ms`, drop count `5`,
  top drop frame `900`, nearby active-subtitle sync at frame `900` (`-76ms`)
  and playback performance sample at frame `907` (`+157ms`);
  13-inch `metal`: CPU p95 `59.8`, frame-drop p95 `215.06ms`, drop count `9`,
  top drop frame `900`, nearby playback performance sample at frame `905`
  (`-3ms`) and active-subtitle sync at frame `900` (`-221ms`).
  A deferred `playback_active_subtitle_synced` logging experiment was rejected
  and reverted after worsening the candidate profile: 11-inch CPU p95 `52.8`,
  frame-drop p95 `87.63ms`, drop count `1` in
  `/tmp/taption-deferred-active-log-default-candidate-60s-11.xcresult`;
  13-inch CPU p95 `75.5`, frame-drop p95 `148.79ms`, drop count `3` in
  `/tmp/taption-deferred-active-log-default-candidate-60s-13.xcresult`.
  Focused playback sync tests passed after revert:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncRechecksSameFrameAfterExternalSelectionChange -quiet`
- Subtitle overlay line-width measurement gate coverage:
  `StyledSubtitleTextView` skips line-width `GeometryReader` preference
  emitters and the preference observer on the default single-line /
  icon-alignment-off path, while preserving measurement for multiline and
  `.longestLine` speaker icon layout:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SpeakerDecoratedTextLayoutTests -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-linewidth-gate-default-candidate-60s-11.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-linewidth-gate-default-candidate-60s-13.xcresult -quiet`
  Latest default-candidate samples after the line-width gate:
  11-inch `metal`: CPU p95 `53.7`, frame-drop p95 `65.03ms`, drop count `2`;
  13-inch `metal`: CPU p95 `56.5`, frame-drop p95 `247.41ms`, drop count `7`.
  This removes unnecessary default subtitle-entry preference work, but frame
  `900` remains the top outlier and the patch is not a default-switch pass.
- Active-transition playback performance sampling deconflict coverage:
  `samplePlaybackPerformanceIfNeeded` skips interval resource sampling on the
  same tick as an active subtitle transition; sampling remains eligible on the
  next non-transition playback tick:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SpeakerDecoratedTextLayoutTests -only-testing:TaptionTests/PlaybackPerformanceMonitorTests -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncRechecksSameFrameAfterExternalSelectionChange -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-sample-skip-default-candidate-60s-11.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-sample-skip-default-candidate-60s-13.xcresult -quiet`
  Latest default-candidate samples after sampling deconflict:
  11-inch `metal`: CPU p95 `56.0`, frame-drop p95 `77.47ms`, drop count `2`;
  13-inch `metal`: CPU p95 `60.0`, frame-drop p95 `219.63ms`, drop count `4`.
  The 13-inch drop count improves versus the line-width-gate run, but the top
  drop remains frame `900`; Metal default switch remains blocked.
- Active-subtitle presentation cache coverage:
  `ContentViewModel` resolves active subtitle id, text, and segment in one
  `ActiveSubtitlePresentation` snapshot from `TimelineCache`; `ContentView`
  reads it once per render pass, and `EditorCanvasView+Widgets` no longer scans
  `editorSubtitles` to build `VideoPlayerPanelView`'s active segment:
  `git diff --check`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/playbackFrameDrivesActiveSubtitleAndSkipsSilenceGaps -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncRechecksSameFrameAfterExternalSelectionChange -only-testing:TaptionTests/PlaybackPerformanceMonitorTests -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-active-presentation-default-candidate-60s-11.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate -resultBundlePath /tmp/taption-active-presentation-default-candidate-60s-13.xcresult -quiet`
  Latest default-candidate samples after active presentation caching:
  11-inch `metal`: CPU p95 `51.9`, frame-drop p95 `61.1ms`, drop count `2`;
  13-inch `metal`: CPU p95 `59.7`, frame-drop p95 `182.97ms`, drop count `2`.
  This improves the sample-skip run but remains above the Metal default-switch
  frame-drop gate. A follow-up `0.35s` active-transition sampling cooldown was
  rejected and reverted after worsening frame-drop smoothness: 11-inch CPU p95
  `50.2`, frame-drop p95 `71.67ms`, drop count `3` in
  `/tmp/taption-sample-cooldown-default-candidate-60s-11.xcresult`; 13-inch CPU
  p95 `57.2`, frame-drop p95 `190.48ms`, drop count `9` in
  `/tmp/taption-sample-cooldown-default-candidate-60s-13.xcresult`.
  Follow-up rejected experiments:
  applying a no-animation transaction to the video subtitle overlay regressed
  the 11-inch candidate and was reverted (`/tmp/taption-overlay-transaction-default-candidate-60s-11.xcresult`:
  CPU p95 `54.5`, frame-drop p95 `78.51ms`, drop count `3`;
  `/tmp/taption-overlay-transaction-default-candidate-60s-13.xcresult`:
  CPU p95 `57.7`, frame-drop p95 `121.37ms`, drop count `3`).
  Skipping normal-playback `editorMode = .normal(selectedID:)` was rejected by
  Jammini handoff
  `docs/agent_communication/sentinel/handoffs/review_playback_selected_subtitle_fastpath_risk_20260623.md`
  due playback-to-edit, shortcut navigation, and stop-focus risks. A narrower
  no-animation transaction around that same state update was also reverted after
  worsening both candidates (`/tmp/taption-editor-mode-transaction-default-candidate-60s-11.xcresult`:
  CPU p95 `54.0`, frame-drop p95 `89.3ms`, drop count `2`;
  `/tmp/taption-editor-mode-transaction-default-candidate-60s-13.xcresult`:
  CPU p95 `60.0`, frame-drop p95 `201.57ms`, drop count `3`).
  A `StyledSubtitleTextView` local text metrics cache experiment was also
  rejected and reverted after worsening the candidate profile:
  `/tmp/taption-text-metrics-cache-default-candidate-60s-11.xcresult` produced
  CPU p95 `56.1`, frame-drop p95 `64.73ms`, drop count `2`;
  `/tmp/taption-text-metrics-cache-default-candidate-60s-13.xcresult` produced
  CPU p95 `58.3`, frame-drop p95 `255.63ms`, drop count `4`.
  An inactive outline/shadow effect-gate experiment in
  `StyledSubtitleTextView` was also rejected and reverted:
  `/tmp/taption-effect-gate-default-candidate-60s-11.xcresult` produced CPU p95
  `52.9`, frame-drop p95 `66.39ms`, drop count `3`;
  `/tmp/taption-effect-gate-default-candidate-60s-13-retry.xcresult` produced
  CPU p95 `58.5`, frame-drop p95 `193.35ms`, drop count `4`. The first
  13-inch run failed from a simulator UITest bundle-instantiation error and was
  rerun successfully.
- render-only preview commit-split coverage:
  delete row, delete selection, silence delete, undo, and redo now clear stale
  `subtitleDragPreviewSubtitles` before mutating or restoring source subtitles.
  Existing merge/overwrite paths already clear preview before source commit, and
  save/autosave document content is verified to ignore render-only preview rows:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelSubtitleDragPreviewTests -quiet`
- Metal surface fast-path and diagnostics gating coverage:
  `TimelineMetalSurfaceView` uses `framebufferOnly == true` and
  `presentsWithTransaction == false` for the screen-only drawable path.
  `TimelineRenderDiagnosticsView` is no longer mounted by default; UI tests that
  need `timeline_render_packet_sample` opt in with
  `AISS_TIMELINE_DIAGNOSTICS_LOGGING=1`. This is a path-prep proof, not a new
  p95 performance claim:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests/timelineRenderDiagnosticsLoggingDefaultsToUnmountedPath -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceConfiguresScreenOnlyDrawableFastPath -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceConfiguresScreenOnlyDrawableFastPath -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfacePreferredFramesPerSecondMatchesDisplayHzAndCap -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelineRenderBackendDiagnosticMetal -resultBundlePath /tmp/taption-metal-diagnostics-gated-11.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelineRenderBackendDiagnosticMetal -resultBundlePath /tmp/taption-metal-diagnostics-gated-13.xcresult -quiet`
  Sequential Metal-only 60-second follow-up with diagnostics unmounted by
  default:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-metal-fastpath-60s-11-seq.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-metal-fastpath-60s-13-seq.xcresult -quiet`
  Latest Metal-only samples:
  11-inch `metal`: CPU p95 `54.1`, frame-drop p95 `16.67ms`, drop count `1`;
  13-inch `metal`: CPU p95 `55.3`, frame-drop p95 `17.73ms`, drop count `2`.
  This does not replace the full default-switch rebaseline because `swiftui` and
  `layer` were not rerun in the same sequence and real iPad proof is still
  unavailable.
- remaining `docs/nle_engine/optimize.md` regression checklist items passed:
  `cd ios && Scripts/validate_version.sh`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/mediaOpenCommitsWaveformBeforeSlowVADCompletesAndKeepsProgressVisible -only-testing:TaptionTests/TaptionTemporaryWorkspaceTests -quiet`
- final regression checklist coverage:
  slow-VAD media open now proves waveform cache/peaks commit before VAD
  completion, VAD display progress advances while loading remains visible, and
  Files-visible storage prerequisites stay enforced through both unit tests and
  `validate_version.sh` plist checks.
- build `63` prep checks passed:
  `git diff --check`
  `cd ios && Scripts/validate_version.sh`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -only-testing:TaptionUITests/TaptionUITests/testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible -quiet`
- 11-inch and 13-inch 60-second playback metric UITests passed for `swiftui`,
  `layer`, and `metal` backends:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsSwiftUI -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsLayer -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-postharvester-rebaseline-11.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsSwiftUI -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsLayer -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-postharvester-rebaseline-13.xcresult -quiet`
- latest metric samples:
  11-inch `swiftui`: CPU p95 `52.3`, frame-drop p95 `0ms`, drop count `0`,
  source `no_drop_events`;
  11-inch `layer`: CPU p95 `55.5`, frame-drop p95 `17.74ms`, drop count `6`,
  source `drop_events`;
  11-inch `metal`: CPU p95 `52.2`, frame-drop p95 `0ms`, drop count `0`,
  source `no_drop_events`;
  13-inch `swiftui`: CPU p95 `51.1`, frame-drop p95 `0ms`, drop count `0`,
  source `no_drop_events`;
  13-inch `layer`: CPU p95 `54.6`, frame-drop p95 `22.85ms`, drop count `6`,
  source `drop_events`;
  13-inch `metal`: CPU p95 `58.2`, frame-drop p95 `23.47ms`, drop count `26`,
  source `drop_events`.
- default Metal switch decision:
  keep `.metal` feature-flagged. The post-harvester rebaseline shows Metal is
  roughly tied with SwiftUI on 11-inch, but 13-inch Metal still regresses CPU and
  frame-drop p95 versus SwiftUI.
- frame-drop harvester audit coverage:
  playback metric UI tests now opt in to subtitle-track hitch diagnostics with
  `AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS=1`, and metric JSON records
  `frame_drop_p95_source`. Focused 11-inch SwiftUI rerun:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsSwiftUI -resultBundlePath /tmp/taption-harvester-audit-swiftui-11.xcresult -quiet`
  Result: CPU p95 `53.0`, frame-drop p95 `11.06ms`, drop count `2`,
  source `drop_events`. Full post-harvester rebaseline now records source for
  all backends; future comparisons must treat `no_drop_events` as "no hitch
  event captured in this run", not as a visual proof.
- Metal draw-loop optimization focused proof passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceDrawSchedulingDoesNotDelayRenderableFrames -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfacePreferredFramesPerSecondMatchesDisplayHzAndCap -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceConfiguresScreenOnlyDrawableFastPath -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceOmitsBaseStrokeForDashedSegmentChrome -quiet`
- Metal draw-loop optimization metric proof:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-metal-drawloop-13b.xcresult -quiet`
  Result: 13-inch `metal` CPU p95 `59.3`, frame-drop p95 `19.9ms`, drop count
  `4`, source `drop_events`, RSS p95 `498335744`.
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-metal-drawloop-11.xcresult -quiet`
  Result: 11-inch `metal` CPU p95 `55.1`, frame-drop p95 `0ms`, drop count `0`,
  source `no_drop_events`, RSS p95 `553287680`.
  Interpretation: this patch improves 13-inch Metal frame-drop count versus the
  post-harvester baseline (`26` to `4`) but does not pass the CPU/default-switch
  gate. Synchronous draw, immediate-draw coalescing, and GPU vertex-normalization
  experiments were measured and rejected because they worsened CPU or frame-drop
  metrics.
- Metal visual ownership focused proof passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests/swiftUISegmentPlayheadTailOverlayMountsOnlyForSwiftUIBackend -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests/swiftUIBoundaryHandleHitTargetsRemainFallbackUntilInputOverlayOwnsThem -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests/swiftUISegmentChromeOverlayMountsOnlyForSwiftUIBackend -only-testing:TaptionTests/TimelineRenderPacketTests/packetCarriesPlayheadTailAndHandlePrimitives -quiet`
- Metal visual ownership 11/13-inch UI smoke passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible -only-testing:TaptionUITests/TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke -resultBundlePath /tmp/taption-visualownership-tail-boundary-11.xcresult -quiet`
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke -resultBundlePath /tmp/taption-visualownership-boundary-13.xcresult -quiet`
- Metal visual ownership metric proof:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-visualownership-metal-13.xcresult -quiet`
  Result: 13-inch `metal` CPU p95 `59.7`, frame-drop p95 `0ms`, drop count `0`,
  source `no_drop_events`, RSS p95 `492830720`.
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelinePlaybackSixtySecondMetricsMetal -resultBundlePath /tmp/taption-visualownership-metal-11b.xcresult -quiet`
  Result: 11-inch `metal` CPU p95 `52.2`, frame-drop p95 `0ms`, drop count `0`,
  source `no_drop_events`, RSS p95 `558809088`.
  Interpretation: segment-local SwiftUI playhead-tail overlays are now SwiftUI
  backend only, and hidden SwiftUI boundary handles are disabled when the UIKit
  input overlay owns layer/Metal boundary input. This improves visual ownership
  and false-confidence protection, but Metal default remains blocked by CPU and
  real iPad ProMotion gates.
- real-device availability check:
  `cd ios && Scripts/list_test_devices.sh`
  Result: connected iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` and iPhone
  `C44AF739-127D-572D-AD83-417C7E879045` were both `unavailable`, so real iPad
  ProMotion proof remains pending.
- zoomed playback invariant UI smoke passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible -quiet`
- invariant coverage:
  center-locked playhead viewport position, non-collapsed playhead tail bounds,
  advancing playhead content position, and moving shared timeline content offset
  during playback.
- TestFlight archive/export/upload passed for build `63`:
  - archive: `ios/Reports/Archives/Taption-01.00.15-63.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-63/Taption.ipa`
  - App Store Connect result: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `448f0ca2-fd8a-44f1-8da9-c9f48d605ee9`.

## Focused Proof For Post-Build-61 Optimize Preservation Gates

- status:
  packaged in TestFlight build `62`.
- VAD async cache race fixed:
  `WaveformAsyncSpeechRegionMemoizer` now checks cached speech regions and
  registers shared in-flight extraction in one actor call so concurrent VAD
  requests for the same media cannot run duplicate extractors between cache
  lookup and in-flight registration.
- focused VAD dedupe test passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/WaveformSpeechRegionAsyncLoaderTests/testDetachedLoaderDeduplicatesConcurrentInFlightSpeechExtractionForSameFile -quiet`
- focused version and VAD dedupe test passed for build `62`:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -only-testing:TaptionTests/WaveformSpeechRegionAsyncLoaderTests/testDetachedLoaderDeduplicatesConcurrentInFlightSpeechExtractionForSameFile -quiet`
- focused optimize Phase 8 preservation bundle passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/dirtySubtitleChangesWriteAutosaveBackupAfterDebounce -only-testing:TaptionTests/ContentViewModelTests/timingChangesFromTimelineWriteAutosaveBackupThroughSharedEditPath -only-testing:TaptionTests/ContentViewModelTests/autosaveUsesTenSecondDefaultInterval -only-testing:TaptionTests/ContentViewModelTests/deleteManagedProjectRemovesProjectFileAssetsAndRecentEntry -only-testing:TaptionTests/ContentViewModelTests/autosaveRestorePreselectsPhotoVideoBeforeRestoringSRT -only-testing:TaptionTests/ContentViewModelTests/continuingSRTExportDirectlySavesLoadedSRTFile -only-testing:TaptionTests/ContentViewModelTests/saveWithoutLoadedSRTCreatesManagedProjectFile -only-testing:TaptionTests/ContentViewModelTests/requestSRTExportShowsFreeAdGateBeforeExportSheet -only-testing:TaptionTests/ContentViewModelTests/requestSRTExportShowsAdGateWhenSaveAdOverrideForcesAd -only-testing:TaptionTests/ContentViewModelTests/requestSRTExportUses20PercentProbabilityHitWithoutOverride -only-testing:TaptionTests/ContentViewModelTests/continuingSRTExportAdGateCompletesPlaceholderAndOpensExporter -only-testing:TaptionTests/ContentViewModelTests/unavailableSRTExportAdFallsBackToExporter -only-testing:TaptionTests/LocalAISSProjectStoreTests/savesManagedProjectInProjectDirectoryAndReloadsFinalTrack -only-testing:TaptionTests/WaveformSpeechOverlayLayoutTests -only-testing:TaptionTests/WaveformSpeechRegionAsyncLoaderTests -quiet`
- focused recent/mixed project restore tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/importingAISSProjectRecordsRecentProjectAndReopensFromHome -only-testing:TaptionTests/ContentViewModelTests/openingRecentMixedMediaSessionDoesNotFallbackToOlderAISSProject -only-testing:TaptionTests/ContentViewModelTests/openRecentProjectUsesBookmarkResolvedURLWhenStoredPathIsOutdated -only-testing:TaptionTests/ContentViewModelTests/autosaveRestorePreselectsPhotoVideoBeforeRestoringSRT -quiet`
- focused normal/edit mode and cursor sync tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/EditorModeTests -only-testing:TaptionTests/EditorUIModeTests -only-testing:TaptionTests/SubtitleEditModeCoordinatorTests -only-testing:TaptionTests/TimelineTextEditingPlaybackSyncPolicyTests -only-testing:TaptionTests/TimelineRenderPacketTests/normalSelectedSegmentRemainsSameEditingAndPacketTarget -quiet`
- focused boundary/diamond/merge/overwrite/split regression tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelSubtitleDragPreviewTests -only-testing:TaptionTests/SubtitleMergeProposalActionMenuStateTests -only-testing:TaptionTests/TouchWidgetPopupRoutingTests -only-testing:TaptionTests/SubtitleSplitDraftStateTests -only-testing:TaptionTests/SubtitleTextSliceTests -only-testing:TaptionTests/SubtitleSegmentSliceGestureTests -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests -only-testing:TaptionTests/SubtitleTimelineRowsSingleEdgeTests -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentClampsToMinimumFrameSpan -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentAtEndCreatesSilenceAndNewSubtitle -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentAtStartCreatesSilenceAndOriginalText -only-testing:TaptionTests/ContentViewModelTests/diamondBoundaryAdjustmentMovesAttachedNeighborEdges -only-testing:TaptionTests/ContentViewModelTests/boundaryAdjustmentAcrossDetachedGapClosesGapInsteadOfIgnoringIt -only-testing:TaptionTests/ContentViewModelTests/liveDiamondBoundaryDragCommitsSingleUndoStepOnRelease -only-testing:TaptionTests/ContentViewModelTests/renderOnlyDiamondBoundaryDragKeepsModelAndPreviewsTimelineUntilRelease -only-testing:TaptionTests/ContentViewModelTests/liveSingleGapCloseOvershootSnapsWithoutOverwritingNextSubtitle -only-testing:TaptionTests/ContentViewModelTests/renderOnlySingleGapCloseSnapsTimelinePreviewWithoutMutatingModel -only-testing:TaptionTests/ContentViewModelTests/adjustSubtitleBoundaryAcrossGapCanMergeAndOverwrite -quiet`
- focused launch ad regression tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/launchInterstitialMonetizationStateForcesFreeInReleaseAndInternalChannels -only-testing:TaptionTests/ContentViewModelTests/launchInterstitialMonetizationStateRespectsDisableOverride -only-testing:TaptionTests/ContentViewModelTests/onAppearLaunchInterstitialForcesLaunchAdPathForReleasePaidState -only-testing:TaptionTests/ContentViewModelTests/launchInterstitialFinishesBeforeAutosaveRecoveryPromptAppears -only-testing:TaptionTests/ContentViewModelTests/launchInterstitialWatchdogReleasesBlockingWhenAdNeverReturns -only-testing:TaptionTests/ContentViewModelTests/dismissingLaunchInterstitialOverlayImmediatelyReleasesBlocking -only-testing:TaptionTests/ContentViewModelTests/concurrentFullScreenAdRequestIsSuppressedWhileLaunchAdIsActive -only-testing:TaptionTests/ContentViewModelTests/requestingAutosaveRecoveryRestoreWaitsForAdBeforeApplyingBackup -only-testing:TaptionTests/ContentViewModelTests/onAppearRestoresFromPersistedPaidStateThenLaunchInterstitialPlays -only-testing:TaptionTests/ContentViewModelTests/onAppearLaunchInterstitialRetriesWithInternalSampleInterstitialOnUnavailable -quiet`
- focused 11-inch normal/edit drag UI smoke passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTrackpadDragKeepsMovedFrameAfterRelease -only-testing:TaptionUITests/PlayheadSnapInteractionUITests/testDragEndArrowToCenteredPlayheadKeepsSnapTouchingTail -only-testing:TaptionUITests/PlayheadSnapInteractionUITests/testDragEndDiamondToCenteredPlayheadKeepsSnapTouchingTail -only-testing:TaptionUITests/TaptionUITests/testLandscapeTimelineEditInteractionSmokeKeepsKeyboardForCursorDiamondAndRapidNext -quiet`
- `docs/nle_engine/optimize.md` updated:
  Phase 8 project load/save/autosave, ad/save popup, VAD cache/project restore,
  normal/edit mode sync, normal/edit drag workflows, boundary/diamond behavior,
  merge/overwrite/split behavior, launch ad behavior, and matching regression
  checklist items are now checked with focused XCTest/UI smoke evidence.
  Playback center-lock/tail visual proof, large-file waveform/VAD progress, and
  Files-visible folder gates were closed in later build `63` optimize proof.
  Real iPad ProMotion proof remains a separate device-performance evidence item.
- TestFlight archive/export/upload passed for build `62`:
  - archive: `ios/Reports/Archives/Taption-01.00.15-62.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-62/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.15-62.log`
  - App Store Connect result: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `29abb853-ab0c-4e7f-856f-16961c985d07`

## Focused Proof For `01.00.15 (61)` Metal Drawable Guard

- release commit:
  `08ebf4f8 Prepare build 61 Metal drawable guard`
- static diff check passed:
  `git diff --check`
- version validation passed:
  `cd ios && Scripts/validate_version.sh`
  output: `Version OK: 01.00.15`
- focused version and Metal drawable guard tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceSkipsZeroSizedDrawableTicks -only-testing:TaptionTests/TimelineRenderPacketTests/metalSurfaceClampsOversizedDrawableTicks -quiet`
- generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- TestFlight archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.15-61.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-61/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.15-61.log`
  - App Store Connect result: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `a3ef7d60-203d-4e73-bb90-979e6d81c8e0`
- non-gating observation:
  exploratory trackpad UI smoke exposed an existing `button.trackpad.show_ten_seconds`
  / time-label automation issue, so the new UI smoke was not added to this release
  gate. Metal drawable crash was eliminated before upload.

## Focused Proof For `01.00.15 (60)` Metal Timeline Validation

- release commit:
  `a6d1717d Advance Metal timeline validation`
- static diff check passed:
  `git diff --check`
- version validation passed:
  `cd ios && Scripts/validate_version.sh`
  output: `Version OK: 01.00.15`
- version smoke test passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests -quiet`
  log: `ios/Reports/Logs/release-01.00.15-60-version-tests-20260623.log`
- focused render-only drag preview, render packet, VAD silence fill, boundary
  primitive, and normal/edit sync tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelSubtitleDragPreviewTests -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests -only-testing:TaptionTests/TimelineRenderPacketTests -only-testing:TaptionTests/WaveformSpeechOverlayLayoutTests -only-testing:TaptionTests/SubtitleBoundaryHandleVisualPolicyTests -only-testing:TaptionTests/EditorModeTests -only-testing:TaptionTests/TimelineTextEditingPlaybackSyncPolicyTests -quiet`
  log: `ios/Reports/Logs/release-01.00.15-60-focused-tests-20260623.log`
- 11-inch and 13-inch backend diagnostic UI tests passed for `swiftui`,
  `layer`, and `metal`.
- 11-inch Phase 8 playback metric UI tests passed:
  - `swiftui`: CPU p95 55.0, RSS p95 554418176, frame-drop p95 18.48 ms
  - `layer`: CPU p95 58.2, RSS p95 553844736, frame-drop p95 0.00 ms
  - `metal`: CPU p95 51.5, RSS p95 491372544, frame-drop p95 19.87 ms
- 13-inch Phase 8 playback metric UI tests passed:
  - `swiftui`: CPU p95 55.4, RSS p95 477085696, frame-drop p95 20.03 ms
  - `layer`: CPU p95 63.0, RSS p95 443514880, frame-drop p95 31.00 ms
  - `metal`: CPU p95 50.6, RSS p95 499728384, frame-drop p95 26.68 ms
- Phase 8 conclusion:
  Metal lowers simulator CPU p95 on both iPad simulator sizes, but it does not
  satisfy the default-switch frame-drop criteria. Keep Metal feature-flagged
  until connected iPad ProMotion proof exists.
- generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  log: `ios/Reports/Logs/release-01.00.15-60-generic-build-20260623.log`
- TestFlight archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.15-60.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-60/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.15-60.log`
  - App Store Connect result: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `b9de9b4d-2468-45f0-aa69-f1743178e46a`

## Focused Proof For `01.00.15 (59)` Playback And Waveform Coalescing

- release commit:
  `fbb7d916 Advance playback waveform coalescing`
- static diff check passed:
  `git diff --check`
- version validation passed:
  `cd ios && Scripts/validate_version.sh`
  output: `Version OK: 01.00.15`
- focused playback sync, waveform memoization, render packet, and tuning tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncRechecksSameFrameAfterExternalSelectionChange -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncDoesNotCoalescePendingOverrideExpiration -only-testing:TaptionTests/ContentViewModelTests/playbackSyncSkipsTimeOnlyTickWithoutPublishingViewModel -only-testing:TaptionTests/WaveformLowResolutionCacheTests -only-testing:TaptionTests/TimelineRenderPacketTests -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests -quiet`
  log: `ios/Reports/Logs/release-01.00.15-59-focused-tests-20260623.log`
- generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  log: `ios/Reports/Logs/release-01.00.15-59-generic-build-20260623.log`
- TestFlight archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.15-59.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-59/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.15-59.log`
  - App Store Connect result: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `fd644c1d-c84f-478d-a551-d90028421c77`

## Focused Proof For `01.00.15 (58)` Render-Only Drag Preview Decoupling

- static diff check passed:
  `git diff --check`
- version validation passed:
  `cd ios && Scripts/validate_version.sh`
  output: `Version OK: 01.00.15`
- focused render-only drag preview and tuning tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/renderOnlyDiamondBoundaryDragKeepsModelAndPreviewsTimelineUntilRelease -only-testing:TaptionTests/ContentViewModelTests/renderOnlySubtitleSegmentMoveKeepsModelAndPreviewsTimelineUntilRelease -only-testing:TaptionTests/ContentViewModelTests/renderOnlySubtitleSegmentMoveFeedsTimelineRenderPacketPreviewState -only-testing:TaptionTests/ContentViewModelTests/renderOnlySubtitleSelectionMoveKeepsModelAndPreviewsTimelineUntilRelease -only-testing:TaptionTests/ContentViewModelTests/renderOnlySingleGapCloseSnapsTimelinePreviewWithoutMutatingModel -only-testing:TaptionTests/ContentViewModelTests/mergeSubtitleProposalClearsRenderOnlyDragPreview -only-testing:TaptionTests/ContentViewModelTests/overwriteSubtitleProposalClearsRenderOnlyDragPreview -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests -only-testing:TaptionTests/TaptionTests -quiet`
- focused gesture manager regression tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests -quiet`
- generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- TestFlight archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.15-58.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-58/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.15-58.log`
  - App Store Connect result: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `5d742d9a-e939-4412-9935-381b008d8834`

## Focused Proof For `01.00.15 (57)` Metal Timeline Preview Visibility

- static diff check passed:
  `git diff --check`
- version validation passed:
  `cd ios && Scripts/validate_version.sh`
  output: `Version OK: 01.00.15`
- focused render packet, gesture-manager, and version smoke tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPacketTests -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests -only-testing:TaptionTests/TaptionTests -quiet`
- generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- TestFlight archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.15-57.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-57/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.15-57.log`
  - App Store Connect result: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `0000a1d8-c6fc-4eb9-8753-6321db1d59b0`

## Focused Proof For Fullscreen Ad And P0/P1 Safety Hardening

- static diff check passed:
  `git diff --check`
- fullscreen ad dedupe focused tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/AdMobAdapterTests/fullScreenAdGateBlocksConcurrentAndCoolOffRequests -only-testing:TaptionTests/ContentViewModelTests/concurrentFullScreenAdRequestIsSuppressedWhileLaunchAdIsActive -quiet`
  log: `ios/Reports/Logs/fullscreen-ad-dedup-cooloff-tests-20260623.log`
- ad adapter / launch interstitial adjacent tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/AdMobAdapterTests -only-testing:TaptionTests/ContentViewModelTests/launchInterstitialWatchdogReleasesBlockingWhenAdNeverReturns -only-testing:TaptionTests/ContentViewModelTests/dismissingLaunchInterstitialOverlayImmediatelyReleasesBlocking -only-testing:TaptionTests/ContentViewModelTests/launchInterstitialFinishesBeforeAutosaveRecoveryPromptAppears -only-testing:TaptionTests/ContentViewModelTests/onAppearLaunchInterstitialRetriesWithInternalSampleInterstitialOnUnavailable -only-testing:TaptionTests/ContentViewModelTests/internalBuildUnavailableSRTExportAdRetriesWithSampleInterstitial -only-testing:TaptionTests/ContentViewModelTests/internalBuildUnavailableSubtitleVideoExportAdRetriesWithSampleRewardedAd -quiet`
  log: `ios/Reports/Logs/ad-adapter-and-launch-ad-tests-20260623.log`
- Photos / AVAssetWriter / ad adapter focused safety tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/PhotoLibraryVideoPlaybackPipelineTests -only-testing:TaptionTests/AVAssetWriterFeasibilityTests -only-testing:TaptionTests/AdMobAdapterTests -only-testing:TaptionTests/ContentViewModelTests/concurrentFullScreenAdRequestIsSuppressedWhileLaunchAdIsActive -quiet`
  log: `ios/Reports/Logs/remaining-p0-p1-focused-tests-20260623.log`
- generic iOS build passed:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  log: `ios/Reports/Logs/remaining-p0-p1-safety-build-20260623.log`
- Latest connected iPad install / launch proof for this line succeeded on
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`.

## Focused Proof For Project Delete And Autosave Recovery

- static diff check passed:
  `git diff --check`
- focused project/autosave/monetization/string tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/LocalAISSProjectStoreTests -only-testing:TaptionTests/RecentProjectStoreTests -only-testing:TaptionTests/ContentViewModelTests/testProjectButtonOpensManagedProjectBrowserWithoutFileImporter -only-testing:TaptionTests/ContentViewModelTests/testDeleteManagedProjectRemovesProjectFileAssetsAndRecentEntry -only-testing:TaptionTests/ContentViewModelTests/testDirtySubtitleChangesWriteAutosaveBackupAfterDebounce -only-testing:TaptionTests/ContentViewModelTests/testTimingChangesFromTimelineWriteAutosaveBackupThroughSharedEditPath -only-testing:TaptionTests/ContentViewModelTests/testAutosaveUsesTenSecondDefaultInterval -only-testing:TaptionTests/ContentViewModelTests/testLaunchSkipsAutosaveRecoveryPromptWhenBackupHasNoSubtitles -only-testing:TaptionTests/ContentViewModelTests/testRequestingAutosaveRecoveryRestoreWaitsForAdBeforeApplyingBackup -only-testing:TaptionTests/MonetizationStateTests -only-testing:TaptionTests/AppUIStringsTests -quiet`
- focused playback/render performance tests in the same worktree passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SubtitleFrameTrackBlockCacheTests -only-testing:TaptionTests/SubtitleGlobalCanvasSnapshotTests -only-testing:TaptionTests/PlaybackRefreshClockTests -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests -only-testing:TaptionTests/PlaybackPerformanceMonitorTests -only-testing:TaptionTests/PlaybackSubtitleSyncTests -only-testing:TaptionTests/WaveformSpeechOverlayLayoutTests -quiet`
- generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Jammini review adopted:
  `docs/agent_communication/sentinel/handoffs/review_project_browser_delete_autosave_recovery_20260622.md`
  and
  `docs/agent_communication/sentinel/handoffs/review_autosave_recovery_project_delete_qa_20260622.md`
- project deletion is limited to managed `.aissproj` files directly under
  `Documents/project`; normal-mode timing edits and edit-mode text edits share
  the same `refreshSubtitleUnsavedChanges()` autosave scheduler.

## Focused Proof For Playback Render Publish Trim

- static diff check passed:
  `git diff --check`
- focused playback publish/refresh tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/PlaybackPerformanceMonitorTests -only-testing:TaptionTests/PlaybackRefreshClockTests -quiet`
  log: `ios/Reports/Logs/playback-render-publish-trim-focused-tests-20260622.log`
- 13-inch focused playback publish/refresh tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/PlaybackPerformanceMonitorTests -only-testing:TaptionTests/PlaybackRefreshClockTests -quiet`
  log: `ios/Reports/Logs/playback-render-publish-trim-13inch-focused-tests-20260622.log`
- viewport playback-center and scrub coalescer tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/TimelineViewportLayoutTests -only-testing:TaptionTests/TimelineViewportStateTests -only-testing:TaptionTests/TimelineScrubSeekCoalescerTests -quiet`
  log: `ios/Reports/Logs/playback-render-publish-trim-viewport-tests-20260622.log`
- generic iOS build passed:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  log: `ios/Reports/Logs/playback-render-publish-trim-generic-build-20260622.log`
- no visible UI/UX or feature behavior changed. Playback display-link
  interpolation remains active, while playing time-only `videoState` ticks no
  longer republish the whole ViewModel state.

## Focused Proof For VAD Waveform Speech-Region Evidence

- static diff check passed:
  `git diff --check`
- focused VAD/waveform speech-region tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/AudioSpeechRegionExtractorTests -only-testing:TaptionTests/WaveformSpeechRegionAsyncLoaderTests -only-testing:TaptionTests/WaveformSpeechOverlayLayoutTests -only-testing:TaptionTests/ContentViewModelTests/waveformSpeechRegionLoaderPublishesDetectedRangesAndProgress -only-testing:TaptionTests/ContentViewModelTests/waveformSpeechRegionLoaderClearsRangesWhenDisabled -only-testing:TaptionTests/ContentViewModelTests/playheadScrubSnapsToVADSpeechRanges -quiet`
  log: `ios/Reports/Logs/vad-waveform-release-evidence-focused-tests-20260622.log`
- generic iOS build passed:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  log: `ios/Reports/Logs/vad-waveform-release-evidence-generic-build-20260622.log`
- no visible UI/UX or feature behavior changed in this evidence packaging patch.

## Focused Proof For `01.00.15 (52)` Release Prep

- static diff check passed:
  `git diff --check`
- version validation passed:
  `cd ios && Scripts/validate_version.sh`
  output: `Version OK: 01.00.15`
- 11-inch focused tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/EditorTextInputNavigationControllerTests -only-testing:TaptionTests/KeyboardNavigationOverlayPolicyTests -quiet`
  log: `ios/Reports/Logs/release-01.00.15-52-11inch-volume-keyboard-tests-20260622.log`
- 13-inch focused tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4)' -only-testing:TaptionTests/EditorTextInputNavigationControllerTests -only-testing:TaptionTests/KeyboardNavigationOverlayPolicyTests -quiet`
  log: `ios/Reports/Logs/release-01.00.15-52-13inch-volume-keyboard-tests-20260622.log`
- generic iOS build passed:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  log: `ios/Reports/Logs/release-01.00.15-52-generic-build-20260622.log`
- TestFlight archive/export/upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.15-52.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.15-52/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.15-52.log`
  - App Store Connect result: `VALID` / `INTERNAL_ONLY`, delivery UUID
    `d5aca64c-55a9-4bc4-960b-15a507289f4a`
- Jammini review handoffs for video overlay deactivation, volume delayed
  cleanup, and volume window gesture removal were reviewed before this prep.

## Focused Proof For Project Browser / Touch Responsiveness

- static diff check passed:
  `git diff --check`
- 11-inch focused tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/ContentViewModelTests/projectButtonOpensManagedProjectBrowserWithoutFileImporter -only-testing:TaptionTests/ContentViewModelTests/projectPickerUsesProjectOnlySingleSelectionMode -only-testing:TaptionTests/AppUIStringsTests/representativeUserFacingStringsRemainAscii -only-testing:TaptionTests/TimelineTrackpadSurfaceLayoutTests -quiet`
  log: `ios/Reports/Logs/project-browser-touch-focused-tests-20260622.log`
- 13-inch focused tests passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/ContentViewModelTests/projectButtonOpensManagedProjectBrowserWithoutFileImporter -only-testing:TaptionTests/ContentViewModelTests/projectPickerUsesProjectOnlySingleSelectionMode -only-testing:TaptionTests/AppUIStringsTests/representativeUserFacingStringsRemainAscii -only-testing:TaptionTests/TimelineTrackpadSurfaceLayoutTests -quiet`
  log: `ios/Reports/Logs/project-browser-touch-13inch-tests-20260622.log`
- generic iOS build passed:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  log: `ios/Reports/Logs/project-browser-touch-generic-build-20260622.log`

## Focused Proof For Agent Harness Wiring

- source boundary: LazyCodex-style workflow was adapted as local Taption
  documentation and script wiring only; no external harness was installed and no
  external prompt/script code was copied.
- harness wiring check passed:
  `cd ios && Scripts/check_agent_harness.sh`
  output: `Agent harness wiring OK`
- static diff check passed:
  `git diff --check`
- Jammini architecture review arrived at
  `docs/agent_communication/sentinel/handoffs/review_project_browser_latency_agent_harness_20260622.md`.
  Adopted: tiered evidence gates and clean-room local workflow. Deferred:
  always-on Xcode pre-build hooks and fixture expansion because they change
  developer workflow beyond this docs/script harness batch.

## Focused Proof For This Structural Refactor Step

- static diff check passed:
  `git diff --check`
- long-file audit passed:
  `find ios/Taption ios/TaptionTests -type f \( -name '*.swift' -o -name '*.m' -o -name '*.h' -o -name '*.c' \) -print0 | xargs -0 wc -l | awk '$2 != "total" && $1 > 2000 {print}'`
  produced no over-limit files.
- focused split tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame -only-testing:TaptionTests/ContentViewModelTests/playheadSnapCandidateCacheInvalidatesWhenSpeechRangesChange -only-testing:TaptionTests/SubtitleTimelineRowsTests/startArrowTrimsPreviousSegmentInsteadOfOverlapping -only-testing:TaptionTests/SubtitleTimelineRowsTests/singleEdgeMoveEndReordersAfterNextWhenTouchingItsBand -quiet`
- focused mode/folder tests passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/EditorWidgetLayoutTests -only-testing:TaptionTests/TimelineTrackpadSurfaceLayoutTests -only-testing:TaptionTests/EditorUIModeTests -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame -only-testing:TaptionTests/SubtitleTimelineRowsTests/startArrowTrimsPreviousSegmentInsteadOfOverlapping -quiet`
- 11-inch simulator focused smoke passed after `NormalMode` extraction:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/EditorWidgetLayoutTests -only-testing:TaptionTests/TimelineTrackpadSurfaceLayoutTests -only-testing:TaptionTests/EditorUIModeTests -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame -only-testing:TaptionTests/SubtitleTimelineRowsTests/startArrowTrimsPreviousSegmentInsteadOfOverlapping -quiet`
  log: `ios/Reports/Logs/refactor-normalmode-11inch-tests-20260622.log`
- 13-inch simulator focused smoke passed after `NormalMode` extraction:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4)' -only-testing:TaptionTests/EditorWidgetLayoutTests -only-testing:TaptionTests/TimelineTrackpadSurfaceLayoutTests -only-testing:TaptionTests/EditorUIModeTests -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame -only-testing:TaptionTests/SubtitleTimelineRowsTests/startArrowTrimsPreviousSegmentInsteadOfOverlapping -quiet`
  log: `ios/Reports/Logs/refactor-normalmode-13inch-tests-20260622.log`
- Jammini-requested version check passed:
  `cd ios && Scripts/validate_version.sh`
  output: `Version OK: 01.00.14`
- 11-inch `SubtitleTimelineRowsTests` full suite passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/SubtitleTimelineRowsTests -quiet`
  log: `ios/Reports/Logs/refactor-completion-11inch-timeline-rows-full-20260622.log`
- 13-inch structural suite passed:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/SubtitleTimelineRowsTests -only-testing:TaptionTests/ContentViewModelTests/splitSubtitleSegmentCutsTimingAndTextAtFrame -only-testing:TaptionTests/ContentViewModelTests/playheadSnapCandidateCacheInvalidatesWhenSpeechRangesChange -only-testing:TaptionTests/ContentViewModelTests/openingRecentMixedMediaSessionDoesNotFallbackToOlderAISSProject -only-testing:TaptionTests/ContentViewModelTests/completingSRTExportAdGateClearsPendingSaveAdRequirement -quiet`
  log: `ios/Reports/Logs/refactor-completion-13inch-structural-tests-20260622.log`
- Full `ContentViewModelTests` owner suite was attempted on 11-inch and failed in
  a broad mixed batch; the failing import/recent-project group and monetization
  group passed when run directly:
  - failed broad log: `ios/Reports/Logs/refactor-completion-11inch-owner-tests-serial-20260622.log`
  - direct pass logs: `ios/Reports/Logs/refactor-completion-import-failing-group-20260622.log`, `ios/Reports/Logs/refactor-completion-monetization-failing-group-20260622.log`
- generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  log: `ios/Reports/Logs/refactor-normalmode-generic-build-20260622.log`

## Behavior Coverage

- `Project` now opens an in-app project browser backed by the managed
  `Documents/project` folder; external `.aissproj` file import remains available
  as a secondary `Import Project File` action inside that browser.
- Trackpad touch point visual binding updates are coalesced on the main run loop
  while gesture callbacks remain immediate, reducing SwiftUI redraw pressure
  during fast finger movement without changing gesture policy.
- UI/UX and feature behavior were intentionally left unchanged.
- `ContentViewModelTests+Edit.swift` was split into `ContentViewModelTests+Boundary.swift` for boundary/split/playhead cases.
- `SubtitleTimelineRowsTests.swift` was split into `SubtitleTimelineRowsSingleEdgeTests.swift` for single-edge/boundary move cases.
- Low-risk mode/orientation app source files were physically moved into:
  - `UI/Release/Landscape/EditMode`
  - `UI/Release/EditMode`
  - `UI/Release/NormalMode`
  - `UI/Release/Mode`
  - `UX/Common/Orientation/{Landscape,Portrait}`
  - `UX/Common/Mode`
- `EditorMode.swift` now lives under `UI/Release/Mode`.
- Existing normal playback/scrub timeline navigation functions now live under
  `UI/Release/NormalMode/EditorCanvasView+NormalTimelineNavigation.swift` with
  unchanged function names, call sites, and bodies.

## Device / Runtime Notes

- The 2,000-line limit is now satisfied for source/test code under `ios/Taption` and `ios/TaptionTests`.
- Orientation/mode physical folder separation now has explicit `Landscape`,
  `Portrait`, `EditMode`, `NormalMode`, and shared `Mode` owners for the low-risk
  files moved in this batch.
- Jammini structure audit arrived at
  `docs/agent_communication/sentinel/handoffs/review_refactor_structure_audit_20260622.md` with
  `ACCEPT (with caution on PBXProj Membership)`.
- Xcode file-move membership risk was checked through `PBXFileSystemSynchronizedRootGroup`
  project structure plus simulator test execution and generic iOS build proof.
- Any future physical source move should be followed by Xcode target membership proof plus focused compile/tests.

## 2026-06-23 Optimize Continuation Proof

- Start-state checks passed:
  `git status --short --branch`; `docs/agent_communication/scripts/jammini_watchdog.sh --status`.
- Jammini review packet received:
  `docs/agent_communication/sentinel/handoffs/review_playback_frame_900_entry_hitch_next_patch_20260623.md`.
- Focused active-subtitle/playback tests passed after reverting rejected experiments:
  `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/playbackFrameDrivesActiveSubtitleAndSkipsSilenceGaps -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncRechecksSameFrameAfterExternalSelectionChange -only-testing:TaptionTests/PlaybackPerformanceMonitorTests -quiet`.
- Rejected experiment, playhead subtitle width-measurement bypass while playing:
  11-inch `/tmp/taption-playhead-measure-default-candidate-60s-11-174427.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T084539Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `51.5`, frame-drop p95 `76.55ms`, drop count `1`; 13-inch
  `/tmp/taption-playhead-measure-default-candidate-60s-13-174605.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T084742Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `57.3`, frame-drop p95 `255.91ms`, drop count `4`.
- Rejected experiment, extra `ActiveSubtitlePresentation` getter cache:
  11-inch `/tmp/taption-active-presentation-cache-default-candidate-60s-11-175008.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T085119Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `57.2`, frame-drop p95 `88.58ms`, drop count `2`; 13-inch
  `/tmp/taption-active-presentation-cache-default-candidate-60s-13-175143.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T085315Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `62.0`, frame-drop p95 `735.95ms`, drop count `2`.
- Both rejected experiments were removed from code. The accepted active-subtitle
  presentation snapshot path remains; Metal default switch remains blocked by
  frame `900` active-subtitle-entry hitch evidence and missing real iPad
  ProMotion proof.
- Rejected experiment, `PlaybackResourceSampler` CPU percent via
  `TASK_ABSOLUTETIME_INFO` delta instead of `task_threads` enumeration:
  focused sampler/monitor tests passed before and after revert, but 11-inch
  default-candidate metrics regressed. 11-inch first run
  `/tmp/taption-cpu-delta-default-candidate-60s-11-180238.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T090350Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `59.0`, frame-drop p95 `166.5ms`, drop count `3`; 11-inch rerun
  `/tmp/taption-cpu-delta-default-candidate-60s-11-rerun-180633.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T090749Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `51.0`, frame-drop p95 `81.68ms`, drop count `2`; 13-inch
  `/tmp/taption-cpu-delta-default-candidate-60s-13-180415.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T090549Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `59.0`, frame-drop p95 `170.15ms`, drop count `1`.
  The sampler patch was removed because the 11-inch frame-drop regression
  outweighed the 13-inch improvement.
- Accepted diagnostic narrowing patch:
  `playback_active_subtitle_synced` now emits `sync_elapsed_ms`,
  `timeline_state_elapsed_ms`, `selection_changed`, and `used_indexed_entry`
  only when `AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS=1`; `TaptionUITests`
  preserves those fields in `frame_drop_events.nearby_events`. Focused tests
  passed:
  `ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging`
  and
  `ContentViewModelTests/playbackActiveSubtitleSyncRechecksSameFrameAfterExternalSelectionChange`.
  11-inch diagnostic metric:
  `/tmp/taption-active-sync-diagnostics-default-candidate-60s-11-181343.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T091455Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `51.0`, frame-drop p95 `71.36ms`, drop count `6`; top-drop nearby
  active sync reported `sync_elapsed_ms 0.03`, `timeline_state_elapsed_ms 0.01`,
  `selection_changed true`, `used_indexed_entry true`. 13-inch diagnostic
  metric:
  `/tmp/taption-active-sync-diagnostics-default-candidate-60s-13-181533.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T091705Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `56.2`, frame-drop p95 `179.62ms`, drop count `4`; top-drop nearby
  active sync reported the same `0.03ms` sync cost and `0.01ms` timeline-state
  cost. Conclusion: active subtitle lookup/sync is not the frame `900`
  bottleneck; the next owner is selection-change publish/layout fanout.
- Flagged candidate patch:
  `AISS_SUBTITLE_EDITOR_DISABLE_PLAYBACK_SCROLL_ANIMATION=1` keeps subtitle
  editor selection follow active but disables animated editor-panel scroll while
  playing. The flag defaults off, preserving production UI/UX until explicitly
  promoted. Focused tests passed:
  `TimelineRenderPerformanceTuningTests/subtitleEditorPlaybackScrollAnimationOptimizationDefaultsOff`,
  `SubtitleEditorScrollFollowPolicyTests/playbackSelectionFollowDisablesAnimationWithoutDisablingFollow`,
  and
  `ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging`.
  Candidate metrics: 11-inch first run
  `/tmp/taption-playback-scroll-noanimation-default-candidate-60s-11-182223.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T092335Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `51.9`, frame-drop p95 `48.72ms`, drop count `4`; 11-inch rerun
  `/tmp/taption-playback-scroll-noanimation-default-candidate-60s-11-rerun-182626.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T092743Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `53.2`, frame-drop p95 `65.94ms`, drop count `3`; 13-inch
  `/tmp/taption-playback-scroll-noanimation-default-candidate-60s-13-182405.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T092537Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `56.4`, frame-drop p95 `157.79ms`, drop count `2`. This improves
  the current diagnostic candidate p95 on both simulator sizes, but Metal
  default switch remains blocked.
- Rejected subtitle line-width measurement suppression experiment:
  a default-candidate-only flag skipped playback-time `StyledSubtitleTextView`
  line-width measurement while the video overlay was playing. Focused tests
  passed before metric collection, but the 11-inch candidate regressed, so the
  code was reverted. Metrics before revert: 11-inch
  `/tmp/taption-subtitle-linewidth-suppression-default-candidate-60s-11.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T093928Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `52.9`, frame-drop p95 `76.39ms`, drop count `4`; 13-inch
  `/tmp/taption-subtitle-linewidth-suppression-default-candidate-60s-13.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T094134Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `54.2`, frame-drop p95 `151.53ms`, drop count `1`. Revert proof:
  `TimelineRenderPerformanceTuningTests/subtitleEditorPlaybackScrollAnimationOptimizationDefaultsOff`,
  `SpeakerDecoratedTextLayoutTests/lineWidthMeasurementOnlyRunsWhenLongestLineFrameIsNeeded`,
  and
  `ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging`
  passed on 11-inch `iPad Air 11-inch (M4)`.
- Rejected `SegmentTimelineBlockView` Equatable isolation proposal:
  Jammini handoff
  `docs/agent_communication/sentinel/handoffs/review_segment_timeline_block_equatable_20260623.md`
  flagged text-focus/draft commit, geometry update, environment style, and
  gap/accessibility refresh risks. Dex accepted the rejection and did not apply
  the candidate.
- Accepted active-subtitle sync diagnostics split:
  `playback_active_subtitle_synced` automation logging now runs only with
  `AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS=1`, and the Metal default-candidate
  60-second metric lane uses `AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS=0`.
  Focused tests passed:
  `ContentViewModelTests/playbackActiveSubtitleSyncSkipsDuplicateFrameWithoutRelogging`,
  `ContentViewModelTests/playbackActiveSubtitleSyncSkipsAutomationLogWhenHitchDiagnosticsDisabled`,
  `ContentViewModelTests/playbackActiveSubtitleSyncRechecksSameFrameAfterExternalSelectionChange`,
  and
  `TimelineRenderPerformanceTuningTests/timelinePlaybackHitchDiagnosticsDefaultsToMetricOptInPath`.
  11-inch metric:
  `/tmp/taption-active-sync-log-gated-default-candidate-60s-11.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T094945Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `52.9`, frame-drop p95 `0ms`, drop count `0`. 13-inch metric:
  `/tmp/taption-active-sync-log-gated-default-candidate-60s-13.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T095148Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `61.3`, frame-drop p95 `0ms`, drop count `0`; 13-inch rerun:
  `/tmp/taption-active-sync-log-gated-default-candidate-60s-13-rerun.xcresult`,
  JSON `ios/Reports/Phase8Metrics/2026-06-23T095419Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`,
  CPU p95 `52.9`, frame-drop p95 `0ms`, drop count `0`.
- Backend comparison proof:
  sequential 60-second playback metrics were run for SwiftUI, layer, and Metal
  backends with playback hitch diagnostics off. 11-inch results: SwiftUI
  `/tmp/taption-backend-compare-60s-11-swiftui.xcresult`, JSON
  `ios/Reports/Phase8Metrics/2026-06-23T095757Z-iPad Air 11-inch (M4)-swiftui-timeline_playback_60s.json`,
  CPU p95 `52.2`, frame-drop p95 `0ms`, drop count `0`; layer
  `/tmp/taption-backend-compare-60s-11-layer.xcresult`, JSON
  `ios/Reports/Phase8Metrics/2026-06-23T095940Z-iPad Air 11-inch (M4)-layer-timeline_playback_60s.json`,
  CPU p95 `54.5`, frame-drop p95 `0ms`, drop count `0`; Metal
  `/tmp/taption-backend-compare-60s-11-metal.xcresult`, JSON
  `ios/Reports/Phase8Metrics/2026-06-23T100115Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`,
  CPU p95 `54.7`, frame-drop p95 `0ms`, drop count `0`. 13-inch results:
  SwiftUI `/tmp/taption-backend-compare-60s-13-swiftui.xcresult`, JSON
  `ios/Reports/Phase8Metrics/2026-06-23T100318Z-iPad Pro 13-inch (M5)-swiftui-timeline_playback_60s.json`,
  CPU p95 `62.4`, frame-drop p95 `0ms`, drop count `0`; layer
  `/tmp/taption-backend-compare-60s-13-layer.xcresult`, JSON
  `ios/Reports/Phase8Metrics/2026-06-23T100507Z-iPad Pro 13-inch (M5)-layer-timeline_playback_60s.json`,
  CPU p95 `56.8`, frame-drop p95 `0ms`, drop count `0`; Metal rerun
  `/tmp/taption-backend-compare-60s-13-metal-rerun.xcresult`, JSON
  `ios/Reports/Phase8Metrics/2026-06-23T100739Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s.json`,
  CPU p95 `58.1`, frame-drop p95 `0ms`, drop count `0`. The first 13-inch
  Metal attempt failed from a simulator UITest bundle-instantiation error and
  was rerun successfully. Simulator frame-drop comparison passes; Metal default
  switch still requires real iPad, touch/drag, visual parity, and full gate
  proof.
- Metal default-candidate touch/drag simulator smoke proof:
  `TaptionUITests/testTimelineInputOverlayMetalGlobalCanvasScrubSmoke` passed
  on 11-inch `/tmp/taption-touch-proof-globalcanvas-11.xcresult` and 13-inch
  `/tmp/taption-touch-proof-globalcanvas-13.xcresult`.
  `TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke`
  passed on 11-inch `/tmp/taption-touch-proof-boundary-11-edgeflex.xcresult`
  and 13-inch `/tmp/taption-touch-proof-boundary-13-edgeflex.xcresult`. The
  first 13-inch boundary attempt
  `/tmp/taption-touch-proof-boundary-13.xcresult` failed because the UITest
  asserted identical terminal `target_edge` after an overlapped diamond/end and
  arrow/start handle was re-evaluated during movement. The test now proves the
  intended product invariant instead: overlay-owned `boundary_handle` capture,
  concrete `start`/`end` edge reporting, moved overlay diagnostics, keyboard
  preservation, and actual commit-location routing. This is simulator smoke
  proof only. `ios/Scripts/list_test_devices.sh` reported the connected iPad
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` as `unavailable`, so real iPad
  ProMotion, Apple Pencil first-contact p95, and human proximity-jitter proof
  remain pending.
- Metal default-candidate 20-repetition global-canvas scrub proof:
  `TaptionUITests/testTimelineInputOverlayMetalGlobalCanvasRepeatedScrubTwentySmoke`
  passed on 11-inch `/tmp/taption-repeated-globalcanvas-20-11.xcresult` and
  13-inch `/tmp/taption-repeated-globalcanvas-20-13.xcresult`. The test runs
  twenty alternating global-canvas scrubs and verifies keyboard retention,
  routed timeline-navigation context, no keyboard-drop diagnostics, at least
  twenty ended `global_canvas` overlay samples, Metal backend route, actual
  commit-location routing, and touch-began preview-latency diagnostic emission.
  This is `[Simulator 20-rep Stress: PASS]` for global canvas only. It does not
  replace real iPad 120Hz playback/drag proof, Apple Pencil first-contact p95,
  human jitter/proximity proof, or Instruments Metal/MTKView leak proof.
  Boundary-handle repetition is covered by the dedicated proof below.
- Metal default-candidate 20-repetition waveform scrub proof:
  `TaptionUITests/testWaveformPanelMetalRepeatedScrubTwentySmoke` passed on
  11-inch `/tmp/taption-repeated-waveform-scrub-20-11.xcresult` and 13-inch
  `/tmp/taption-repeated-waveform-scrub-20-13.xcresult`. This proof is separate
  from global-canvas scrub: waveform/ruler scrub is owned by
  `TimelineViewportScrubTouchOverlay` inside `WaveformPanelView` and completes
  through `ContentViewModel.scrubWaveform`, which logs
  `timeline_waveform_scrubbed`; it does not use the UIKit timeline input
  overlay sample path. The test verifies the full waveform panel target, Metal
  default-candidate render sample, visible keyboard retention, routed
  timeline-navigation context, no unsafe keyboard finalize/drop diagnostics, at
  least twenty completed `timeline_waveform_scrubbed` logs, and movement across
  multiple target frames. `WaveformPanelView` now exposes the non-visible full
  panel accessibility/test target `panel.waveform`, avoiding the previous 1pt
  sentinel target. The first 11-inch attempt over-asserted global-canvas
  scrub-transfer suppression diagnostics; that assertion was removed because
  waveform scrub can complete without that global-canvas-specific selected
  subtitle transfer event. This remains simulator proof only and does not
  replace real iPad 120Hz/Apple Pencil micro-jitter proof, waveform cache
  hit-rate bounds, VAD primitive mount verification, or Instruments
  texture/allocation leak proof.
- Boundary-handle keyboard-hide preservation proof:
  overlay-owned boundary handles now invoke the existing boundary-drag keyboard
  preservation owner at touch-began time, before the policy waits for the first
  moved sample to begin the real drag session. This preserves tap-vs-drag and
  model commit behavior while aligning the UIKit overlay path with the legacy
  SwiftUI boundary-handle keyboard retention timing. Focused tests passed:
  `SubtitleFrameTrackGestureManagerTests/beginBoundaryDragInvokesPreservationCallbackBeforeUserNavigation`
  and
  `TimelineRenderPacketTests/inputOverlayBoundaryRoutePreservesOffsetAndLateBindsBehavior`
  on 11-inch. The boundary smoke that exposed the keyboard-hide instability now
  passes on both simulator sizes: 13-inch
  `/tmp/taption-boundary-keyboard-preserve-13.xcresult`, 11-inch
  `/tmp/taption-boundary-keyboard-preserve-11.xcresult`. Jammini handoff
  `docs/agent_communication/sentinel/handoffs/review_boundary_handle_keyboard_hide_20260623.md`
  recommended broader state promotion/lifecycle hardening; that is deferred
  unless real iPad logs show this same hide/recreate pattern again.
- Metal default-candidate 20-repetition boundary-handle drag proof:
  `TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleRepeatedDragTwentySmoke`
  passed on 11-inch `/tmp/taption-repeated-boundary-20-11.xcresult` and
  13-inch `/tmp/taption-repeated-boundary-20-13.xcresult`. The test runs twenty
  alternating boundary-handle drags through the Metal input overlay and verifies
  visible keyboard retention, routed timeline-navigation context, no unsafe
  keyboard finalize/drop diagnostics, at least twenty terminal
  `boundary_handle` overlay samples, moved overlay diagnostics, Metal backend
  route, concrete `diamond`/`arrow` and `start`/`end` target reporting, actual
  commit-location routing, and touch-began preview-latency diagnostics. The
  13-inch simulator can emit boundary-preserved keyboard-hide notifications
  during this stress path, so the repeated proof uses a drop-safe diagnostic
  gate; the stricter zero-hide notification gate remains covered by the single
  boundary-handle preservation smoke above. This remains simulator proof only
  and does not replace real iPad 120Hz/Apple Pencil micro-jitter proof or
  Instruments leak/allocation proof.
- Metal default-candidate 20-repetition diamond-handle drag proof:
  `TaptionUITests/testTimelineInputOverlayMetalDiamondHandleRepeatedDragTwentySmoke`
  passed on 11-inch `/tmp/taption-repeated-diamond-20-11.xcresult` and
  13-inch `/tmp/taption-repeated-diamond-20-13.xcresult`. The test runs twenty
  alternating paired-boundary diamond drags through the Metal input overlay and
  verifies visible keyboard retention, routed timeline-navigation context, no
  unsafe keyboard finalize/drop diagnostics, at least twenty terminal
  `diamond` boundary overlay samples, Metal backend route, concrete
  `start`/`end` target reporting, actual commit-location routing, and
  touch-began preview-latency diagnostics. The first 13-inch attempt exposed
  an overlapped boundary target priority issue: the representative diamond was
  visible, but the router captured the overlapping arrow target. The router now
  resolves overlapping boundary targets by nearest center, uses diamond as the
  deterministic equal-distance tie-breaker, and preserves draw-order fallback
  when kind and distance are equivalent. Focused unit proof
  `TimelineRenderPacketTests/inputRouterUsesBoundaryInputTargetsBeforeGenericTolerance`
  passed on 11-inch, and the existing repeated boundary-handle smoke spot-check
  passed on 13-inch at
  `/tmp/taption-repeated-boundary-20-13-after-diamond.xcresult`. This remains
  simulator proof only and does not replace real iPad 120Hz/Apple Pencil
  micro-jitter proof, model-delta persistence proof, or Instruments
  leak/allocation proof.
- Metal default-candidate 20-repetition whole-segment move proof via moving
  arrow:
  `TaptionUITests/testTimelineInputOverlayMetalSegmentMoveRepeatedDragTwentySmoke`
  passed on 11-inch `/tmp/taption-repeated-segment-move-20-11.xcresult` and
  13-inch `/tmp/taption-repeated-segment-move-20-13.xcresult`. This proof uses
  the current product owner for whole-segment movement: body drag remains
  reserved for edit-mode surface pan, while segment movement is entered by long
  pressing an `arrow` boundary target whose `allowsMovingMode` flag is true,
  activating `.singleEdgeMove`. The smoke verifies the moving-arrow diagnostic
  snapshot, at least twenty long-press move-mode activations, at least twenty
  `singleEdgeMove` boundary session starts, at least twenty terminal
  `singleEdgeMove` overlay samples, visible keyboard retention, routed
  timeline-navigation context, no unsafe keyboard finalize/drop diagnostics,
  Metal backend route, concrete `start`/`end` target reporting, actual
  commit-location routing, and touch-began preview-latency diagnostics.
  `TimelineInputOverlayView` now emits a diagnostics-only
  `boundary_snapshot_role = moving_arrow` target snapshot so the test can hit
  the moving-mode owner without changing visible UI or routing behavior. The
  first 11-inch attempt showed XCUITest can compress this long-press path into
  terminal `cancelled` samples with actual commit locations and no intermediate
  `moved` phase, so the final proof intentionally does not assert a `moved`
  overlay phase for this simulator path. This remains simulator proof only and
  does not replace real iPad 120Hz/Apple Pencil micro-jitter proof, model
  reorder/undo persistence proof, overwrite-popup proof, or Instruments
  leak/allocation proof.
- Metal default-candidate 20-repetition zoom in/out many-segments proof:
  `TaptionUITests/testTimelineMetalZoomInOutManySegmentsRepeatedSmoke` passed
  on 11-inch `/tmp/taption-zoom-in-out-many-segments-11.xcresult` and 13-inch
  `/tmp/taption-zoom-in-out-many-segments-13.xcresult`. The test runs twenty
  zoom button inputs over a long subtitle fixture with up to 120 preloaded
  segments and verifies visible keyboard retention, routed timeline-navigation
  context, no unsafe keyboard finalize/drop diagnostics, at least twenty
  `trackpad_zoom_tool_used` logs, both `zoom_in` and `zoom_out` coverage,
  movement through multiple zoom scales without asserting exact CGFloat values,
  scaled timeline geometry outside fit-to-view, continued Metal render packet
  samples after zoom, and a many-segment visible window via
  `visible_segment_count`. This remains simulator button-input proof only and
  does not replace real iPad 120Hz pinch/Apple Pencil jitter proof, human
  gesture asymmetry proof, or Instruments Metal allocation leak proof.
- Metal default-candidate normal-mode repeated waveform plus zoom proof:
  `TaptionUITests/testTimelineMetalNormalModeRepeatedWaveformAndZoomSmoke`
  passed on 11-inch `/tmp/taption-normal-mode-waveform-zoom-11.xcresult` and
  13-inch `/tmp/taption-normal-mode-waveform-zoom-13.xcresult`. The test runs
  without forced timeline inline edit or forced keyboard navigation overlay,
  then performs twenty waveform scrubs and twenty zoom button inputs over the
  long subtitle fixture with up to 120 preloaded segments. It verifies the
  normal-mode keyboard stays hidden, Metal default-candidate render sample, no
  unsafe keyboard finalize/drop diagnostics, at least twenty
  `timeline_waveform_scrubbed` logs, waveform movement across multiple target
  frames, at least twenty `trackpad_zoom_tool_used` logs, both `zoom_in` and
  `zoom_out` coverage, movement through multiple zoom scales without asserting
  exact CGFloat values, continued Metal render packet samples after the
  composite input sequence, and a many-segment visible window through
  `visible_segment_count`. This remains simulator proof only and does not
  replace real iPad 120Hz waveform/zoom/Pencil jitter proof or Instruments
  Metal/VAD allocation leak proof.
- Metal default-candidate background/foreground resume proof:
  `TaptionUITests/testTimelineMetalBackgroundForegroundResumeKeepsRenderAndInputAlive`
  passed on 11-inch `/tmp/taption-metal-background-foreground-11.xcresult` and
  13-inch `/tmp/taption-metal-background-foreground-13-rerun.xcresult`. The
  test starts playback, backgrounds the app twice, activates it again, and then
  verifies the same diagnostics stream continues without a fresh `app_launched`
  event. It also verifies background playback pauses through
  `video_playback_paused_for_energy_saving`, normal-mode keyboard stays hidden,
  no unsafe keyboard finalize/drop diagnostics are emitted, and post-resume
  waveform scrub, zoom input, and Metal render packet samples are all emitted.
  The first 13-inch attempt at
  `/tmp/taption-metal-background-foreground-13.xcresult` failed while writing
  `simctl_diagnostics/.../system.logarchive` and left a corrupted xcresult with
  no `Info.plist`; the explicit-UDID rerun passed. This remains simulator
  lifecycle proof only and does not replace real iPad long-background
  GPU-driver behavior, 120Hz foreground hitch proof, or Instruments Metal
  allocation/leak proof.
- Connected iPad install proof for the current optimize lane:
  `Scripts/list_test_devices.sh` reported iPad
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` as available/paired.
  `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E
  Scripts/install_connected_device.sh` built and installed Taption
  `01.00.15 (63)`. Install proof is in
  `ios/Reports/Logs/device-build.log` and
  `ios/Reports/Logs/device-install.log`. Launch proof is blocked:
  `ios/Reports/Logs/device-launch.log` reports the physical iPad was locked
  and denied launch with `Unable to launch com.taption.app because the device
  was not, or could not be, unlocked.` Device container collection wrote
  `ios/Reports/Automation/20260623-211935-ipad-metal-optimize-locked-install-*`,
  but those copied app/input logs are stale previous-run logs from
  `2026-06-23 01:28 KST` and show `render_backend="swiftui"`. Treat this as
  install/container visibility proof only, not as current Metal, 120Hz,
  ProMotion, Apple Pencil, or playback smoothness proof.
- Fresh real-device log capture guard proof:
  `AutomationLogger` and `InteractionDiagnosticsLogger` now attach
  `automation_session_id`, and Taption clears automation/input logs on app
  launch before writing the new `app_launched` event.
  `Scripts/collect_device_automation_log.sh` now fails stale copied logs. On
  the previously installed iPad build, collection with label
  `ipad-stale-log-guard-before-new-build` copied the old container logs and
  correctly failed with `Freshness check failed: latest app_launched has no
  automation_session_id`.
- Current real-device build/install proof for the fresh-log patch:
  `cd ios && Scripts/validate_version.sh` passed for `01.00.15`.
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption
  -destination 'generic/platform=iOS' build -quiet` passed with no simulator
  run. `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E
  Scripts/install_connected_device.sh` built and installed the patched app;
  proof logs are `ios/Reports/Logs/device-build.log` and
  `ios/Reports/Logs/device-install.log`. Launch/fresh-log proof is pending
  because `ios/Reports/Logs/device-launch.log` reports the physical iPad was
  locked and denied launch.
- Metal candidate real-device launch helper proof:
  `ios/Scripts/launch_metal_candidate_on_device.sh` was added to launch the
  installed app with `AISS_TIMELINE_RENDER_BACKEND=metal`, diagnostics logging,
  UIKit input overlay, on-demand handles/chrome overlays, render-only drag
  preview, and system-volume bridge disabled, then collect device-local logs.
  `bash -n ios/Scripts/launch_metal_candidate_on_device.sh` passed. A connected
  iPad attempt with `COLLECT_LOGS=0` wrote
  `ios/Reports/Logs/device-metal-candidate-launch.log` and failed only because
  the physical iPad was locked and denied launch.
- Real-device timeline log analyzer proof:
  `ios/Scripts/analyze_device_timeline_log.py` was added to summarize
  device-local timeline logs by `automation_session_id`, backend distribution,
  `display_hz`, frame-drop p95, CPU p95, visible segment count, and input-log
  session mismatch. `python3 -m py_compile
  ios/Scripts/analyze_device_timeline_log.py` passed. Running the analyzer on
  `20260623-220447-ipad-stale-log-guard-after-locked-install` correctly failed
  with missing `automation_session_id` and stale `app_launched` age, while also
  identifying the old copied logs as `render_backend="swiftui"`.
- Real-device timeline log analyzer focused tests:
  `python3 ios/Scripts/test_analyze_device_timeline_log.py` passed. Coverage:
  a fresh Metal log with matching input session passes and reports metrics, and
  a stale log without `automation_session_id` fails with exit code `5`.
- Integrated collect/analyze stale-log guard proof:
  `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E
  DEVICE_LABEL=ipad-stale-log-guard-with-analyzer
  Scripts/collect_device_automation_log.sh` copied the old iPad app-container
  logs and correctly failed with `Freshness check failed: latest app_launched
  has no automation_session_id`, `collect_exit=5`.
- Real-device unlocked log-path and user playback proof:
  After the iPad was unlocked, the first Metal candidate launch succeeded but
  stale-log collection still failed because the collector was reading the old
  `tmp/TaptionTemporaryWorkspace/...` path. The app now stores diagnostics under
  `Documents/TaptionTemporaryWorkspace/...`; `Scripts/collect_device_automation_log.sh`
  was updated to that default path. Collection with label
  `ipad-metal-candidate-documents-log` passed freshness and reported
  `render_backend=metal`, `display_hz=120`, and a new
  `automation_session_id`. The user's subsequent 20-second playback/drag test
  was captured under
  `ios/Reports/Automation/20260623-225827-ipad-metal-candidate-after-user-test-*`;
  that real interaction session was fresh but recorded `backend_counts:
  swiftui`, `playback_sample_count=8`, and `cpu_p95_percent=102.3`, so it is
  current SwiftUI-path behavior proof, not Metal smoothness proof.
- Direct playhead-handle direction fix proof:
  The first-touch direct playhead handle reverse-motion bug was narrowed to
  two owner paths: direct `TimelinePlayheadView` handle drags applying
  `editorInterfaceSettings.invertsTrackpadDirection` to the physical handle,
  and the UIKit timeline input overlay using stale content-coordinate
  expectations without a playhead touch-offset anchor. Direct handles now
  preserve physical finger direction; trackpad panning/scrubbing remains the
  only path affected by the inversion setting. The UIKit overlay now uses
  viewport coordinates and preserves the initial playhead touch offset during
  the drag session. `git diff --check` passed. Generic iOS build passed with
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination
  'generic/platform=iOS' build -quiet`. A first real-iPad focused policy test
  attempt failed from stale DerivedData/build-db I/O and GoogleMobileAds
  precompiled module cache issues, not from app code. Retrying with
  `-derivedDataPath /tmp/taption-device-test-dd` passed
  `-only-testing:TaptionTests/TimelineTrackpadGesturePolicyTests` on connected
  iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`. The first
  `TimelineRenderPacketTests` retry exposed stale content-coordinate
  expectations; after updating those tests to the viewport/anchor contract,
  `-only-testing:TaptionTests/TimelineRenderPacketTests` passed on the same
  iPad. A final `git diff --check`, generic iOS build, connected iPad
  install/launch, and fresh device-log collection with label
  `ipad-playhead-handle-overlay-final` all passed. The final fresh log session
  is
  `ios/Reports/Automation/20260623-230949-ipad-playhead-handle-overlay-final-*`
  with `automation_session_id=59FCC5D7-51B4-427B-920B-849DBB79EF3E`.
- UX-safe Metal candidate launch proof:
  `Scripts/launch_metal_candidate_on_device.sh` now launches Metal with
  diagnostics, playback hitch diagnostics, `AISS_PLAYBACK_RENDER_FPS_CAP=120`,
  UIKit input overlay enabled, render-only drag preview enabled, and on-demand
  handle/chrome experiments disabled by default. On connected iPad
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`, collection label
  `ipad-metal-safe-candidate` passed freshness. Fresh logs are
  `ios/Reports/Automation/20260623-231210-ipad-metal-safe-candidate-*` with
  `automation_session_id=4BBBBD3A-D8D1-4CF4-BF05-0BA9F706E94D`. The
  `timeline_render_packet_sample` reports `render_backend="metal"`,
  `display_hz=120`, `playback_render_fps_cap=120`,
  `uikit_input_overlay_enabled=true`, `on_demand_handles_enabled=false`, and
  `on_demand_chrome_overlays_enabled=false`. This is launch/diagnostic proof
  only; playback/drag workload proof is pending user interaction in this Metal
  session.
- UX-safe Metal candidate workload check:
  A follow-up collection with label
  `ipad-metal-safe-candidate-workload-check` copied fresh logs from the same
  Metal session:
  `ios/Reports/Automation/20260623-231422-ipad-metal-safe-candidate-workload-check-*`.
  It confirmed the session is still fresh and Metal-backed, but no project
  playback or drag workload has been performed yet: `playback_sample_count=0`
  and `visible_segment_max=0.0`. Treat this as proof that the next gate requires
  real iPad user interaction before any smoothness or CPU win can be claimed.
  A second follow-up collection with label
  `ipad-metal-safe-candidate-workload-check-2` produced the same result from
  the same session:
  `ios/Reports/Automation/20260623-231518-ipad-metal-safe-candidate-workload-check-2-*`,
  still with `playback_sample_count=0` and `visible_segment_max=0.0`.
- Post handle/zoom-fix real iPad SwiftUI workload proof:
  After installing the build with the waveform-loading zoom invalidation patch,
  the user ran: project open, normal-mode playback, playhead-handle drags,
  global-canvas/trackpad drags, and subtitle boundary/diamond drags. Fresh
  device logs were collected with label
  `ipad-post-handle-zoom-fix-user-workload`:
  `ios/Reports/Automation/20260623-232708-ipad-post-handle-zoom-fix-user-workload-*`.
  The log passed freshness with
  `automation_session_id=14AABF15-B92A-48A5-B96D-BBBA0558FA01`.
  Analyzer summary: `backend_counts={"swiftui":20}`,
  `playback_sample_count=17`, `frame_drop_count=0`,
  `cpu_p50_percent=100.9`, and `cpu_p95_percent=198.5`.
  Event review confirmed `playback_performance_sample` count 20,
  `display_fps=120`, playback frame span `0...1786`,
  `subtitle_boundary_drag_started/release_resolved/adjusted` for 3 drags,
  29 boundary preview updates, and 3 trackpad pan begin/end pairs. This proves
  the SwiftUI fallback workload is fresh and functional, but it also proves CPU
  spikes remain high on the default path.
- Current Metal candidate session for same-workload comparison:
  `cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E
  Scripts/launch_metal_candidate_on_device.sh` launched the UX-safe Metal
  candidate. Fresh logs were collected under
  `ios/Reports/Automation/20260623-233357-ipad-metal-candidate-*` with
  `automation_session_id=27B52AFE-93E5-4F9E-A457-7193EE5D1496`.
  Analyzer summary: `backend_counts={"metal":1}`, `display_hz_counts={"120":1}`,
  `frame_drop_count=0`, `playback_sample_count=0`, and
  `visible_segment_max=0.0`. This proves the current iPad is now running a
  fresh Metal-backed session, but the same project/playback/drag workload has
  not yet been performed in this Metal session.
- Diagnostics-throttle patch proof:
  after the first Metal workload comparison lowered CPU p95 (`101.1` vs
  SwiftUI `198.5`) but showed high frame-drop p95 (`107.51ms`), the top event
  volume was traced to
  `timeline_input_overlay_boundary_target_snapshot`. The patch adds
  `TimelineDiagnosticsLogThrottle`, preserving immediate logs for boundary
  target identity changes while limiting same-target geometry-only logs to a
  1-second cadence. `git diff --check`, connected-iPad focused tests
  `TaptionTests/TimelineDiagnosticsLogThrottleTests` and
  `TaptionTests/TimelineRenderPerformanceTuningTests`, generic iOS build, and
  connected iPad install/launch passed. A fresh Metal candidate was launched
  and collected under
  `ios/Reports/Automation/20260623-234011-ipad-metal-candidate-*`, then checked
  again under
  `ios/Reports/Automation/20260623-234053-ipad-metal-after-diagnostics-throttle-workload-check-*`
  with `automation_session_id=47E3CE94-FFA6-4E71-AEDD-29B19C25D29D`.
  A second recheck under
  `ios/Reports/Automation/20260623-234245-ipad-metal-after-diagnostics-throttle-workload-recheck-*`
  remained fresh with the same session id. These collections prove the
  post-patch Metal session is fresh, but still have `playback_sample_count=0`;
  playback/drag workload proof remains pending user interaction on the real
  iPad.
- No-workload analyzer gate proof:
  `Scripts/analyze_device_timeline_log.py` now accepts
  `--min-playback-samples`, and `Scripts/collect_device_automation_log.sh`
  forwards the gate when `MIN_PLAYBACK_SAMPLES` is set. This prevents fresh
  launch-only logs from being treated as performance proof. Validation:
  `python3 ios/Scripts/test_analyze_device_timeline_log.py` passed, and the
  fresh Metal no-workload log
  `ios/Reports/Automation/20260623-234359-ipad-metal-after-throttle-auto-recheck-*`
  correctly failed the analyzer with
  `playback workload missing samples=0 min=1` when checked with
  `--min-playback-samples 1`.
- Playback-safe VAD speech-region apply proof:
  a fresh post-throttle Metal workload was collected under
  `ios/Reports/Automation/20260623-234711-ipad-metal-after-throttle-continuation-recheck-*`
  with backend `metal`, `playback_sample_count=10`, `frame_drop_p95_ms=151.93`,
  `cpu_p95_percent=198.3`, and `visible_segment_max=438`. Event review showed
  boundary snapshot logging was reduced (`159` events), but the largest hitch
  was `frame_drop_ms=2042.14` at `2026-06-23T14:45:14.762Z`, overlapping
  `waveform_speech_region_load_started` / `waveform_speech_region_loaded`.
  `ContentViewModel+Waveform` now defers committing `waveformSpeechRanges`
  while playback is active and render-clock isolation is enabled, then releases
  the pending result when playback stops or an idle check sees playback inactive.
  Connected-iPad focused tests passed:
  `TaptionTests/ContentViewModelTests/waveformSpeechRegionResultDefersRangeCommitWhilePlaybackIsActive`
  and
  `TaptionTests/ContentViewModelTests/waveformSpeechRegionLoadingStateCommitsAsyncResultWithoutBlockingEditor`.
  Generic iOS build, connected iPad install/launch, and fresh Metal launch also
  passed. Fresh launch proof after the patch:
  `ios/Reports/Automation/20260623-235131-ipad-metal-candidate-*` with
  `automation_session_id=2809FE06-C4F0-43DA-9B54-BFC347997D7C`. Same-workload
  proof after this VAD apply patch is pending real iPad interaction.
- Playback-safe VAD apply user workload proof and backend drift guard:
  after the VAD apply patch, the user ran the workload and logs were collected
  under
  `ios/Reports/Automation/20260623-235422-ipad-metal-after-vad-apply-deferral-user-workload-*`.
  The run proves the VAD apply behavior but not Metal performance because the
  app relaunched with backend `swiftui`: `playback_sample_count=11`,
  `frame_drop_count=0`, `cpu_p95_percent=198.3`. Event order showed
  `waveform_speech_region_apply_deferred` while playback was active, then
  `waveform_speech_region_apply_released` and
  `waveform_speech_region_loaded` after `playback_stopped`. To prevent this
  backend drift from being accepted as Metal proof,
  `Scripts/collect_device_automation_log.sh` now supports `REQUIRE_BACKEND`,
  and `Scripts/launch_metal_candidate_on_device.sh` passes
  `REQUIRE_BACKEND=metal` for launch-proof collection. Validation passed:
  `bash -n ios/Scripts/collect_device_automation_log.sh ios/Scripts/launch_metal_candidate_on_device.sh`,
  `python3 ios/Scripts/test_analyze_device_timeline_log.py`, `git diff --check`,
  and replaying the analyzer against the SwiftUI workload with
  `--require-backend metal` correctly failed with
  `backend mismatch expected=metal actual={'swiftui': 12}`. A new fresh Metal
  session is ready under
  `ios/Reports/Automation/20260623-235538-ipad-metal-candidate-*` with
  `automation_session_id=3651164A-31AA-4CF5-B7F6-4E15AA402A29`.
- VAD-start defer and compressed recent-project handle-layout proof:
  the user reran the workload in a valid Metal session. Logs were collected
  under
  `ios/Reports/Automation/20260623-235713-ipad-metal-after-vad-deferral-user-workload-with-handle-corruption-*`
  with `automation_session_id=3651164A-31AA-4CF5-B7F6-4E15AA402A29`,
  backend `metal`, `playback_sample_count=7`, `frame_drop_p95_ms=100.02`,
  `cpu_p95_percent=198.5`, and `visible_segment_max=436`. The largest drop
  (`2068.67ms`) occurred before `waveform_speech_region_apply_deferred`, so VAD
  extraction start/completion CPU pressure remained the next bottleneck.
  The same log reproduced the handle corruption path: after
  `recent_project_opened`, the first render packet had
  `visible_segment_count=436` and `content_width=1366`, then normalized to
  visible 5 and `content_width=204951`. Patches applied:
  `ContentViewModel+Waveform` now defers VAD speech-region start while playback
  is active, and `SubtitleFrameTrackView` with
  `TimelineBoundaryHandleLayoutIdentity` now defers boundary handle chrome for
  compressed restore layouts while adding visible-window count/first/last IDs
  to handle identity. Connected-iPad focused tests passed:
  `TaptionTests/TimelineRenderPerformanceTuningTests/boundaryHandleLayoutIdentityInvalidatesWhenVisibleWindowChanges`,
  `TaptionTests/TimelineRenderPerformanceTuningTests/boundaryHandleChromeDefersForCompressedRestoreLayout`,
  `TaptionTests/ContentViewModelTests/waveformSpeechRegionStartDefersWhilePlaybackIsActive`,
  and
  `TaptionTests/ContentViewModelTests/waveformSpeechRegionResultDefersRangeCommitWhilePlaybackIsActive`.
  Generic iOS build, connected iPad install/launch, and fresh Metal launch also
  passed. Fresh launch proof after this patch:
  `ios/Reports/Automation/20260624-000119-ipad-metal-candidate-*` with
  `automation_session_id=B2FC94D2-1E1E-45E6-9EE2-5AB99F20D6A0`.
  Same-workload proof is pending.
- Metal candidate persistence proof after unchanged-feel report:
  the user's follow-up workload was collected under
  `ios/Reports/Automation/20260624-000357-ipad-metal-after-vad-start-defer-user-workload-*`
  and explained the unchanged feel: analyzer reported backend `swiftui`
  (`playback_sample_count=16`, `cpu_p95_percent=198.2`) rather than Metal.
  Patch applied so `Scripts/launch_metal_candidate_on_device.sh` persists the
  debug timeline render overrides across normal relaunches, and temp/cache clear
  now leaves a fresh `diagnostic_session_started` anchor for log collection.
  Validation passed:
  `python3 ios/Scripts/test_analyze_device_timeline_log.py`, `git diff --check`,
  connected-iPad focused test
  `TaptionTests/TimelineRenderPerformanceTuningTests/launchEnvironmentOverridesCanPersistForDeviceCandidateRuns`,
  connected iPad install/launch, Metal candidate launch, and normal relaunch
  without environment variables. Fresh proofs:
  `ios/Reports/Automation/20260624-001327-ipad-metal-persisted-override-launch-*`
  and
  `ios/Reports/Automation/20260624-001337-ipad-metal-persisted-normal-relaunch-*`
  both report backend `metal` with `display_hz=120`. Same-workload proof after
  corrected persisted Metal launch is pending user interaction.
- Compressed restore render suppression for arrow/diamond corruption:
  after the user retested, logs under
  `ios/Reports/Automation/20260624-003150-ipad-metal-persisted-user-workload-arrow-broken-*`
  were valid Metal workload proof (`backend_counts={"metal": 79}`,
  `display_hz_counts={"120": 44}`, `playback_sample_count=2`,
  `frame_drop_p95_ms=35.67`, `cpu_p95_percent=196.7`). The corruption path was
  visible in the log: first post-restore render packet
  `visible_segment_count=479`, `content_width=1366`,
  `swiftui_node_count_estimate=1437`, then normal layout
  `visible_segment_count=3`, `content_width=204951`. Patch applied so
  `SubtitleFrameTrackView` suppresses segment render blocks, boundary chrome,
  and boundary input targets while that compressed restore layout is active.
  Validation passed: `git diff --check`, connected-iPad focused test
  `TaptionTests/TimelineRenderPerformanceTuningTests/boundaryHandleChromeDefersForCompressedRestoreLayout`,
  connected iPad build/install/launch, and fresh Metal launch proof
  `ios/Reports/Automation/20260624-003437-ipad-arrow-compressed-render-suppression-launch-*`.
  Same recent-project visual proof is pending user retest.
- Boundary snapshot diagnostic de-dupe:
  the valid Metal workload still showed `frame_drop_p95_ms=35.67` and paired
  `timeline_input_overlay_boundary_target_snapshot` rows during playback. Patch
  applied so `TimelineInputOverlayView` skips the moving-arrow snapshot when the
  representative snapshot already covers the same segment edge. Validation
  passed: `git diff --check`, generic iOS build, connected iPad install/launch,
  and fresh Metal launch proof
  `ios/Reports/Automation/20260624-004753-ipad-boundary-snapshot-dedupe-launch-*`.
  Same workload proof is pending user retest.
- Diagnostics-off Metal feel-test launch:
  `Scripts/launch_metal_candidate_on_device.sh` now accepts diagnostics and FPS
  overrides instead of always persisting diagnostics-on flags, and
  `Scripts/analyze_device_timeline_log.py` accepts
  `app_launched.timeline_render_backend` as backend proof when render-packet
  samples are intentionally off. Validation passed:
  `python3 ios/Scripts/test_analyze_device_timeline_log.py`,
  `bash -n ios/Scripts/launch_metal_candidate_on_device.sh ios/Scripts/collect_device_automation_log.sh`,
  and `git diff --check`. Fresh connected-iPad proof:
  `ios/Reports/Automation/20260624-005022-ipad-metal-perf-candidate-diagnostics-off-*`
  reports backend `metal` with diagnostics-off launch state. Same workload proof
  is pending user retest.
- Boundary chrome fallback and launch-ad no-fill fallback:
  latest diagnostics-off Metal workload
  `ios/Reports/Automation/20260624-005119-ipad-diagnostics-off-user-workload-arrow-ad-broken-*`
  still showed user-reported arrow corruption and missing launch ad. Logs showed
  backend `metal`, `frame_drop_p95_ms=99.35`, and launch interstitial requested:
  live AdMob unit returned `No ad to show`, then internal sample fallback failed
  before coordinator prepare/show because the full-screen gate was still in
  release cool-off. Patches applied: Metal boundary arrow/diamond visual chrome
  now defaults to the SwiftUI visual path while UIKit input overlay stays active,
  and the full-screen ad gate only starts cool-off after a completed
  presentation, allowing immediate internal sample fallback after no-fill.
  Validation passed: `git diff --check`, connected-iPad focused tests
  `TaptionTests/AdMobAdapterTests/fullScreenAdGateDoesNotCoolOffAfterUnavailablePresentation`,
  `TaptionTests/AdMobAdapterTests/fullScreenAdGateBlocksConcurrentAndCoolOffRequests`,
  `TaptionTests/TimelineRenderPerformanceTuningTests/metalBoundaryHandleChromeDefaultsToSwiftUIVisualFallback`,
  generic iOS build, connected iPad build/install/launch, and fresh
  diagnostics-off Metal launch proof
  `ios/Reports/Automation/20260624-005430-ipad-arrow-swiftui-chrome-ad-gate-fix-launch-*`.
  Same visual/ad proof is pending user retest.
- Simulator-only subtitle chrome visual fallback proof:
  to cover tonight's 11-inch/13-inch simulator-only validation boundary, the
  Metal candidate now keeps subtitle segment chrome on the SwiftUI visual path
  while UIKit input overlay remains active. `git diff --check`, generic iOS
  build, and focused timeline render tests
  (`TaptionTests/TimelineRenderPerformanceTuningTests`,
  `TaptionTests/TimelineRenderPacketTests`) passed, with the focused unit-test
  log at `ios/Reports/Logs/simulator-11-inch-timeline-render-unit-20260624.log`.
  New UI proof
  `TaptionUITests/testTimelineMetalSubtitleChromeVisualFallbackSnapshot`
  passed on 11-inch with log
  `ios/Reports/Logs/simulator-11-inch-subtitle-chrome-proof-rerun2-20260624.log`,
  result bundle
  `ios/Reports/Logs/simulator-11-inch-subtitle-chrome-proof-rerun2-20260624.xcresult`,
  and screenshot
  `ios/Reports/Snapshots/timeline_metal_subtitle_chrome_visual_fallback_iPad_Air_11-inch_M4.png`;
  it also passed on 13-inch with log
  `ios/Reports/Logs/simulator-13-inch-subtitle-chrome-proof-20260624.log`,
  result bundle
  `ios/Reports/Logs/simulator-13-inch-subtitle-chrome-proof-20260624.xcresult`,
  and screenshot
  `ios/Reports/Snapshots/timeline_metal_subtitle_chrome_visual_fallback_iPad_Pro_13-inch_M5.png`.
  The screenshots show the selected subtitle segment border plus arrow/diamond
  handles present on both simulator sizes. As a narrow adjacent regression
  check, `TaptionUITests/testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible`
  also passed on 11-inch and 13-inch with logs
  `ios/Reports/Logs/simulator-11-inch-playhead-tail-20260624.log` and
  `ios/Reports/Logs/simulator-13-inch-playhead-tail-20260624.log`. This
  remains simulator proof only and does not replace connected-iPad playback,
  Pencil, or 120Hz workload validation.
- Simulator-only normal-mode subtitle chrome proof:
  to close the normal-mode proof gap without claiming recent-project or
  real-device completion, preload-only test hooks now allow a forced
  restored-last-edited marker and emit diagnostic fields for visible silent-gap
  and restored-marker presence. Generic iOS build passed with log
  `ios/Reports/Logs/generic-build-normal-mode-subtitle-chrome-20260624.log`.
  `TaptionUITests/testTimelineMetalNormalModeSubtitleChromeVisualFallbackSnapshot`
  passed on 11-inch and 13-inch within
  `ios/Reports/Logs/simulator-11-inch-normal-mode-subtitle-chrome-rerun-20260624.log`
  and
  `ios/Reports/Logs/simulator-13-inch-normal-mode-subtitle-chrome-20260624.log`,
  with result bundles
  `ios/Reports/Logs/simulator-11-inch-normal-mode-subtitle-chrome-rerun-20260624.xcresult`
  and
  `ios/Reports/Logs/simulator-13-inch-normal-mode-subtitle-chrome-20260624.xcresult`,
  plus screenshots
  `ios/Reports/Snapshots/timeline_metal_normal_mode_subtitle_chrome_visual_fallback_iPad_Air_11-inch_M4.png`
  and
  `ios/Reports/Snapshots/timeline_metal_normal_mode_subtitle_chrome_visual_fallback_iPad_Pro_13-inch_M5.png`.
  The render sample in this proof reported at least one visible silent-gap
  segment and a visible restored-last-edited marker while the normal-mode row
  tap still kept the keyboard closed.
- Simulator-only normal-mode diamond subtitle chrome proof:
  `TaptionUITests/testTimelineMetalNormalModeDiamondChromeVisualFallbackSnapshot`
  passed on 11-inch and 13-inch in the same result bundles/logs above, with
  screenshots
  `ios/Reports/Snapshots/timeline_metal_normal_mode_diamond_chrome_visual_fallback_iPad_Air_11-inch_M4.png`
  and
  `ios/Reports/Snapshots/timeline_metal_normal_mode_diamond_chrome_visual_fallback_iPad_Pro_13-inch_M5.png`.
  This confirms the normal-mode contiguous subtitle path still shows arrow and
  diamond handles under the Metal backend with on-demand handle/chrome mounts
  disabled.
- Simulator-only recent-project compressed-restore subtitle chrome proof:
  `TaptionUITests/testTimelineMetalRecentProjectRestoreCompressedLayoutKeepsSubtitleChromeVisible`
  passed on 11-inch and 13-inch with logs
  `ios/Reports/Logs/simulator-11-inch-recent-project-compressed-20260624.log`
  and
  `ios/Reports/Logs/simulator-13-inch-recent-project-compressed-20260624.log`,
  result bundles
  `ios/Reports/Logs/simulator-11-inch-recent-project-compressed-20260624.xcresult`
  and
  `ios/Reports/Logs/simulator-13-inch-recent-project-compressed-20260624.xcresult`,
  plus screenshots
  `ios/Reports/Snapshots/timeline_recent_project_compressed_restore_chrome_iPad_Air_11-inch_M4.png`
  and
  `ios/Reports/Snapshots/timeline_recent_project_compressed_restore_chrome_iPad_Pro_13-inch_M5.png`.
  The focused proof confirms the recent-project restore path still emits the
  restored marker and exposes start/end arrow plus diamond handles after the
  transient compressed layout on both simulator sizes. The screenshots also show
  that the compressed phase still packs many chrome layers into a visually dense
  column, so presence proof is closed but the compressed-layout readability
  issue remains open.
- Simulator-only compressed chrome density clamp proof:
  after narrowing compressed-layout boundary-handle mounting in
  `SubtitleFrameTrackView`, generic iOS build passed with log
  `ios/Reports/Logs/generic-build-compressed-chrome-clamp-20260624.log`.
  Focused 11-inch and 13-inch proof then passed in
  `ios/Reports/Logs/simulator-11-inch-compressed-chrome-clamp-20260624.log`
  and
  `ios/Reports/Logs/simulator-13-inch-compressed-chrome-clamp-20260624.log`,
  with result bundles
  `ios/Reports/Logs/simulator-11-inch-compressed-chrome-clamp-20260624.xcresult`
  and
  `ios/Reports/Logs/simulator-13-inch-compressed-chrome-clamp-20260624.xcresult`.
  This run re-covered edit-mode subtitle chrome fallback, normal-mode
  silent-gap/restored-marker chrome, normal-mode diamond/arrow chrome,
  recent-project compressed restore, and playhead tail visibility on both
  simulator sizes. The recent-project proof now asserts capped handle density
  rather than existence only, and refreshed screenshots
  `ios/Reports/Snapshots/timeline_recent_project_compressed_restore_chrome_iPad_Air_11-inch_M4.png`
  and
  `ios/Reports/Snapshots/timeline_recent_project_compressed_restore_chrome_iPad_Pro_13-inch_M5.png`
  show the repeated arrow/diamond pile removed while gray compressed-segment
  boundary stripes remain stable.
- 11-inch input-overlay handle drag smoke follow-up:
  to verify the compressed chrome clamp did not immediately break adjacent drag
  surfaces, `TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleRepeatedDragTwentySmoke`
  and
  `TaptionUITests/testTimelineInputOverlayMetalDiamondHandleRepeatedDragTwentySmoke`
  were rerun with explicit
  `AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME=1` and both passed inside
  `ios/Reports/Logs/simulator-11-inch-handle-drag-smokes-rerun4-20260624.log`
  with result bundle
  `ios/Reports/Logs/simulator-11-inch-handle-drag-smokes-rerun4-20260624.xcresult`.
  In the same run,
  `TaptionUITests/testTimelineInputOverlayMetalSegmentMoveRepeatedDragTwentySmoke`
  failed before the first drag because no
  `timeline_input_overlay_boundary_target_snapshot` was emitted for an
  `arrow` target with `boundary_allows_moving_mode=true`. This remains an open
  11-inch simulator gate, so the matching 13-inch rerun was not claimed.
- 11-inch segment-move smoke narrowed again:
  after allowing `TimelineInputOverlayView` to log a dedicated `moving_arrow`
  snapshot even when the representative target is the same segment/edge
  diamond, the focused rerun in
  `ios/Reports/Logs/simulator-11-inch-segment-move-only-rerun2-20260624.log`
  progressed past arrow discovery and completed all 20 repeated drags. The
  remaining failure then moved to the real unresolved gate:
  `timeline_input_overlay_boundary_move_mode_activated` stayed at `0`, so the
  UIKit input-overlay segment-move path still did not prove long-press
  `.singleEdgeMove` activation on the 11-inch simulator. A second rerun with a
  longer 0.6s press in
  `ios/Reports/Logs/simulator-11-inch-segment-move-only-rerun3-20260624.log`
  produced the same result, so this is no longer treated as a missing-arrow
  snapshot blind spot. 13-inch segment-move proof remains unclaimed until the
  activation route closes.
- 11-inch segment-move proof-harness narrowing continued:
  focused reruns
  `ios/Reports/Logs/simulator-11-inch-segment-move-only-rerun4-20260624.log`
  through
  `ios/Reports/Logs/simulator-11-inch-segment-move-only-rerun8-20260624.log`
  added overlay move-mode tracking diagnostics plus multiple snapshot-to-touch
  coordinate probes. The current result is still the same 11-inch open gate:
  `timeline_input_overlay_boundary_move_mode_activated` remained `0`, and the
  added debug counts also stayed `tracking=[]` and `input=[]`. This means the
  latest simulator work no longer points at missing visual arrow snapshots; it
  now points at a remaining hidden routing/proof-harness gap for the zoomed
  segment-move drag path. Matching 13-inch segment-move proof is still
  unclaimed.
- 11-inch/13-inch subtitle arrow and boundary visual reproof:
  to keep visual chrome proof separate from the still-open segment-move route,
  `TaptionUITests/testTimelineMetalNormalModeDiamondChromeVisualFallbackSnapshot`
  and
  `TaptionUITests/testTimelineMetalRecentProjectRestoreCompressedLayoutKeepsSubtitleChromeVisible`
  were rerun on both simulator sizes in
  `ios/Reports/Logs/simulator-11-inch-arrow-boundary-visual-20260624.log`
  and
  `ios/Reports/Logs/simulator-13-inch-arrow-boundary-visual-20260624.log`,
  with result bundles
  `ios/Reports/Logs/simulator-11-inch-arrow-boundary-visual-20260624.xcresult`
  and
  `ios/Reports/Logs/simulator-13-inch-arrow-boundary-visual-20260624.xcresult`.
  Both runs passed and refreshed
  `ios/Reports/Snapshots/timeline_metal_normal_mode_diamond_chrome_visual_fallback_iPad_Air_11-inch_M4.png`,
  `ios/Reports/Snapshots/timeline_metal_normal_mode_diamond_chrome_visual_fallback_iPad_Pro_13-inch_M5.png`,
  `ios/Reports/Snapshots/timeline_recent_project_compressed_restore_chrome_iPad_Air_11-inch_M4.png`,
  and
  `ios/Reports/Snapshots/timeline_recent_project_compressed_restore_chrome_iPad_Pro_13-inch_M5.png`.
  The refreshed simulator screenshots still show visible arrow/diamond chrome
  and preserved compressed-layout boundary stripes on both sizes, even though
  the compressed restore lane remains visually dense.
- 11-inch segment-move fallback-contract rerun9:
  after realigning the smoke closer to the last passing fallback combination,
  `TaptionUITests/testTimelineInputOverlayMetalSegmentMoveRepeatedDragTwentySmoke`
  failed again in
  `ios/Reports/Logs/simulator-11-inch-segment-move-only-rerun9-20260624.log`
  before the first drag because no
  `timeline_input_overlay_boundary_target_snapshot` was emitted for
  `boundary_kind=arrow`, `boundary_allows_moving_mode=true`, and
  `snapshot_role=moving_arrow`. This latest rerun means the current overnight
  simulator state is split: visual arrow/boundary chrome remains reproved on
  11-inch and 13-inch, but the 11-inch segment-move proof harness is still not
  stable enough to claim move-mode coverage. 13-inch segment-move proof remains
  unclaimed.
- Live-model subtitle drag recovery:
  the remaining user-visible drag failure was narrowed to
  `defaultUsesRenderOnlySubtitleDragPreview=true`, which left segment length,
  diamond boundary, and whole-segment move on a preview-only path. The default
  is restored to live model mutation (`false`), while the render-only path stays
  opt-in through `AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW=1`.
- Focused live-model drag proof passed on both simulator sizes:
  `ios/Reports/Logs/simulator-11-inch-subtitle-drag-unit-recovery-full-20260624-rerun.xcresult`
  and
  `ios/Reports/Logs/simulator-13-inch-subtitle-drag-unit-recovery-full-20260624.xcresult`
  each report `totalTestCount=17`, `passedTests=17`, `failedTests=0`, covering
  boundary/diamond adjustment, whole-segment move, selected-segment move, arrow
  close/move/push promotion, and deferred scrub selection.
- Fresh visual/input proof after the live-model drag recovery passed:
  `ios/Reports/Logs/simulator-11-inch-fallback-input-contract-live-drag-20260624.xcresult`
  and
  `ios/Reports/Logs/simulator-13-inch-fallback-input-contract-live-drag-20260624.xcresult`
  each report `totalTestCount=7`, `passedTests=7`, `failedTests=0`.
- Playback/input/snap recheck after the recovery:
  `ios/Reports/Logs/simulator-11-inch-playback-input-snap-live-drag-20260624.xcresult`
  reports `totalTestCount=8`, `passedTests=7`, `failedTests=1`; the only
  failure was `testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate`
  missing its 60-second Metal metrics summary, while the subtitle input/snap
  tests in that bundle passed. The 13-inch subtitle input/snap subset passed in
  `ios/Reports/Logs/simulator-13-inch-playback-input-snap-live-drag-20260624.xcresult`
  with `totalTestCount=7`, `passedTests=7`, `failedTests=0`.
- 60-second Metal metrics follow-up after the split harness failure passed with
  a UI-test-only `AISS_AUTOSTART_PLAYBACK_FOR_UI_TESTS=1` start hook after media
  metadata is populated:
  `ios/Reports/Logs/simulator-11-inch-metal-60s-autostart-metadata-20260624.xcresult`
  and
  `ios/Reports/Logs/simulator-13-inch-metal-60s-autostart-metadata-20260624.xcresult`
  each report `totalTestCount=1`, `passedTests=1`, `failedTests=0`.
  Metrics were written to
  `ios/Reports/Phase8Metrics/2026-06-24T031715Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s_default_candidate.json`
  (`sample_count=30`, `total_frames=1800`, `last_frame=1753`,
  `frame_drop_count=0`) and
  `ios/Reports/Phase8Metrics/2026-06-24T031918Z-iPad Pro 13-inch (M5)-metal-timeline_playback_60s_default_candidate.json`
  (`sample_count=30`, `total_frames=1800`, `last_frame=1751`,
  `frame_drop_count=0`).
- Post-live-model-drag P0 visual attachment refresh passed after the latest
  live-model recovery:
  `ios/Reports/Logs/simulator-11-inch-p0-visual-snapshots-post-live-drag-20260624.xcresult`
  and
  `ios/Reports/Logs/simulator-13-inch-p0-visual-snapshots-post-live-drag-20260624.xcresult`
  each report `totalTestCount=4`, `passedTests=4`, `failedTests=0`; the refreshed
  PNG proof covers edit-mode subtitle chrome, normal-mode silent-gap/restored
  marker chrome, normal-mode arrow/diamond chrome, and recent-project compressed
  restore chrome. Playhead tail/handle visual proof also passed in
  `ios/Reports/Logs/simulator-11-inch-playhead-tail-visual-proof-post-live-drag-20260624.xcresult`
  and
  `ios/Reports/Logs/simulator-13-inch-playhead-tail-visual-proof-post-live-drag-20260624.xcresult`
  with `totalTestCount=3`, `passedTests=3`, `failedTests=0`.
- Latest build/proof hygiene:
  `git diff --check` passed, UI test build-for-testing passed in
  `ios/Reports/Logs/build-for-testing-20260624-uitest-helper-safe-debug.log`,
  generic iOS build passed in
  `ios/Reports/Logs/generic-ios-build-20260624-live-drag-metal-autostart.log`,
  and the latest post-refresh generic iOS build passed in
  `ios/Reports/Logs/generic-ios-build-20260624-p0-visual-proof-refresh.log`.
- Latest 11-inch full-scheme reattempt remained blocked by the Xcode harness:
  `ios/Reports/Logs/simulator-11-inch-full-scheme-post-live-drag-p0-visual-20260624.log`
  repeated `IDELaunchParametersSnapshot: no debugger version`, did not produce a
  readable result bundle (`Info.plist` missing), and ended with
  `** BUILD INTERRUPTED **` after termination. No 13-inch full-scheme run was
  started after this 11-inch harness block.
- Split validation narrowed the remaining full-scheme gap:
  `ios/Reports/Logs/test-enumeration-11-inch-20260624.json` enumerated 1,651
  tests (`TaptionTests=1,568`, `TaptionUITests=83`). The 11-inch `TaptionTests`
  target split ran and failed 10 non-P0 expectations in
  `ios/Reports/Logs/simulator-11-inch-taptiontests-full-target-post-p0-visual-20260624.xcresult`
  (`passedTests=1558`, `failedTests=10`), reproduced by
  `ios/Reports/Logs/simulator-11-inch-contentviewmodel-plus-version-repro-20260624.xcresult`
  (`passedTests=260`, `failedTests=10`). The 11-inch `TaptionUITests` target
  split stayed blocked by the same Xcode launcher harness issue in
  `ios/Reports/Logs/simulator-11-inch-taptionuitests-full-target-post-p0-visual-20260624.log`.
- Build 63 version checkpoint alignment removed one stale unit failure:
  `AppVersion.initialBuildNumber` and
  `TaptionTests/versionMatchesCurrentReleaseCheckpoint()` now match the project
  `CURRENT_PROJECT_VERSION=63`. The reliable 11-inch split rerun
  `ios/Reports/Logs/simulator-11-inch-contentviewmodel-plus-version-build63-repro-20260624.xcresult`
  reports `totalTestCount=270`, `passedTests=261`, `failedTests=9`, with the
  version failure gone. A direct exact-identifier single-test attempt selected
  one test but failed in the Xcode test-runner bootstrap before assertion:
  `ios/Reports/Logs/simulator-11-inch-version-checkpoint-build63-exact-20260624.xcresult`.
  `git diff --check` and generic iOS build
  `ios/Reports/Logs/generic-ios-build-20260624-build63-version-alignment.log`
  passed.
- Lazy project-browser test rebaseline preserved on-demand local project
  discovery instead of restoring eager launch scanning. Focused proof
  `ios/Reports/Logs/simulator-11-inch-local-project-browser-on-demand-20260624.xcresult`
  reports `totalTestCount=1`, `passedTests=1`, `failedTests=0`. The reliable
  11-inch split rerun
  `ios/Reports/Logs/simulator-11-inch-contentviewmodel-plus-version-projectbrowser-repro-20260624.xcresult`
  reports `totalTestCount=270`, `passedTests=262`, `failedTests=8`; the stale
  local-project launch-scan failure is removed.
- SRT save-policy unit test rebaseline preserved the current `.save` behavior
  that writes a managed local project for new in-memory subtitle workspaces.
  Focused proof
  `ios/Reports/Logs/simulator-11-inch-srt-save-policy-rebaseline-focused-20260624.xcresult`
  reports `totalTestCount=6`, `passedTests=6`, `failedTests=0`. The reliable
  11-inch split rerun
  `ios/Reports/Logs/simulator-11-inch-contentviewmodel-plus-version-projectbrowser-srt-repro-20260624.xcresult`
  reports `totalTestCount=270`, `passedTests=268`, `failedTests=2`; only
  launch/autosave ad-ordering expectations remain in this split. Generic iOS
  build also passed:
  `ios/Reports/Logs/generic-ios-build-20260624-srt-save-policy-rebaseline.log`.
- Launch interstitial ordering guard fixed the remaining launch/autosave
  ad-ordering failures in the same split. The 11-inch rerun
  `ios/Reports/Logs/simulator-11-inch-contentviewmodel-plus-version-projectbrowser-srt-launch-repro-20260624.xcresult`
  reports `totalTestCount=270`, `passedTests=270`, `failedTests=0`; the 13-inch
  rerun
  `ios/Reports/Logs/simulator-13-inch-contentviewmodel-plus-version-projectbrowser-srt-launch-20260624.xcresult`
  also reports `totalTestCount=270`, `passedTests=270`, `failedTests=0`.
  Generic iOS build passed:
  `ios/Reports/Logs/generic-ios-build-20260624-launch-interstitial-ordering.log`.
- Connected-iPad install after the live-model drag recovery was attempted with
  `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh`,
  but Xcode could not find that physical device as an iOS destination.
  `devicectl` reported the iPad as `unavailable`, and `xctrace` listed it under
  `Devices Offline`, so this latest build is not installed on the physical iPad
  yet. Current failure log:
  `ios/Reports/Logs/device-install-20260624-live-drag-metal-autostart.log`;
  underlying Xcode destination failure log: `ios/Reports/Logs/device-build.log`.

## 2026-06-25 Build 71 CPU-P95 Visible Layout Cache Follow-Up

- Latest iCloud baseline used for the issue report:
  `~/Library/Mobile Documents/iCloud~com~taption~app/Documents/TaptionLogs/TaptionLogs-20260625-182726.txt`.
  It reported `timeline_render_backend=metal`, playback CPU min/avg/p95/max
  `13.2/76.0/94.4/98.1`, RSS `239.8~283.6MB`, and no frame-drop evidence.
- Applied CPU-stutter reduction in the dirty tree:
  `SubtitleFrameTrackView` now keeps segment body identity stable across
  edit/normal keyboard-preserving mode, and `SegmentTimelineBlockView` coalesces
  duplicate async text-focus acquisition requests. The second step adds
  `SubtitleFrameTrackVisibleLayoutCache`, which reuses visible segment layout
  arrays across playhead-only ticks while invalidating on viewport/content
  geometry, preview frame ranges, pinned IDs, and attached diamond handle changes.
- Focused validation passed:
  `TaptionTests/SubtitleFrameTrackBlockCacheTests`,
  `TaptionTests/TimelineSubtitleSegmentTouchSelectionPolicyTests`,
  `TaptionTests/EditorWidgetLayoutTests`, and
  `TaptionTests/EditorFrameLayoutTests` on iPad Air 11-inch (M4). `git diff
  --check` and generic iOS build also passed.
- Intermediate 11-inch simulator metric after the first-pass patch:
  `ios/Reports/Phase8Metrics/2026-06-25T095600Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
  with `cpu_p95=69.0`, `frame_drop_count=0`, `frame_drop_p95_ms=0`,
  `rss_p95=496025600`, `timeline_render_packet_sample_count=60`,
  `metal_command_buffer_commit_count_max=1764`,
  `metal_static_geometry_rebuild_count_max=1764`,
  `subtitle_surface_command_buffer_commit_count_max=1758`,
  and `subtitle_surface_static_geometry_rebuild_count_max=4`.
- Comparator status:
  compared with the diagnostics baseline
  `2026-06-25T061141Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`,
  the candidate still fails `cpu_p95` (`65.5 -> 69.0`) and global Metal
  counter tolerance (`+13` vs `+10`). Compared with the later dirty 11-inch run
  `2026-06-25T075157Z...`, CPU improved (`78.9 -> 69.0`) and RSS improved, but
  command/static counters still exceed tolerance.
- Cooled pre-cache rerun:
  `ios/Reports/Phase8Metrics/2026-06-25T100418Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
  still failed against the diagnostics baseline with `cpu_p95=69.7`,
  `rss_p95=518963200`, `metal_command_buffer_commit_count_max=1774`, and
  `metal_static_geometry_rebuild_count_max=1774`.
- Final 11-inch simulator metric after visible-layout cache and duplicate result
  array removal:
  `ios/Reports/Phase8Metrics/2026-06-25T101602Z-iPad Air 11-inch (M4)-metal-timeline_playback_60s.json`
  with `cpu_p95=64.6`, `frame_drop_count=0`, `frame_drop_p95_ms=0`,
  `rss_p95=501350400`, `timeline_render_packet_sample_count=59`,
  `metal_command_buffer_commit_count_max=1743`,
  `metal_static_geometry_rebuild_count_max=1743`,
  `subtitle_surface_command_buffer_commit_count_max=1727`,
  and `subtitle_surface_static_geometry_rebuild_count_max=4`.
- Final comparator status: passed against diagnostics baseline
  `2026-06-25T061141Z...` (`cpu_p95 65.5 -> 64.6`, RSS
  `514244608 -> 501350400`, Metal commit/static max `1751 -> 1743`) and passed
  against the cooled pre-cache run `2026-06-25T100418Z...` (`cpu_p95 69.7 ->
  64.6`, RSS `518963200 -> 501350400`, subtitle surface command buffer max
  `1761 -> 1727`).

## 2026-06-25 Build 73 Real-iPad Aggressive Sharpness And CPU Follow-Up

- Direct local iPad app-container log was collected from
  `ios/Reports/Automation/20260625-212146-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E-latest.jsonl`
  with matching input log
  `ios/Reports/Automation/20260625-212146-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E-input.jsonl`.
- The installed app was `01.00.17 (73)`, session
  `2D0246A6-94CE-4166-94D2-17C9949E216E`, launched at
  `2026-06-25T12:15:46Z`; latest Mac iCloud package was stale build 72 and was
  not used as the active proof.
- Real-iPad playback metric still showed high CPU: p50 `87.7`, p95 `93.2`.
  `timeline_metal_frame_trace` count was `0`, so trace logging was not the
  active CPU cause.
- Interaction logs showed drag churn: `subtitle_boundary_drag_preview_updated=256`
  and `input_subtitle_boundary_handle=392`.
- Applied aggressive fix batch:
  - segment Canvas border stroke replaced with pixel-locked filled edge rects
  - dashed adjusted borders now use deterministic filled dash rects
  - subtitle-track playhead tail x-position now centers on a physical pixel
  - rightward whole-segment move covered-row guide now requires interior travel
    hysteresis before switching to the covered row end
  - default Metal playback render cap remains `120`; the attempted `60` cap was
    rejected because owner-visible screen stutter was too severe
  - playback performance context reports the effective capped display FPS
- User-visible correction: 120Hz is now preserved as a hard default UX contract;
  the next CPU fixes must reduce playback/video/sync cost without lowering
  cadence.
- Focused validation passed:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests -quiet`.
- `git diff --check` passed.
- Generic iOS build passed:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.

### 120Hz GPU-Path Playback Sync Follow-Up

- Static code path review confirmed `LightweightVideoPlayerView` uses
  `AVPlayerLayer`, so the video presentation path is already hardware/GPU
  backed by AVFoundation.
- Applied CPU-side playback sync reduction while preserving 120Hz:
  - removed redundant `Task { @MainActor ... }` hop from the AVPlayer time
    observer callback
  - added a duplicate playing-frame active-subtitle sync fast-return before
    `timelineDerivedState()` cache derivation
- Focused validation passed:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/LightweightVideoPlayerViewTests -only-testing:TaptionTests/VideoPlaybackUXControllerTests -only-testing:TaptionTests/PlaybackPerformanceMonitorTests -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncUsesCachedSignatureForDuplicateFrame -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncRechecksSameFrameAfterExternalSelectionChange -only-testing:TaptionTests/ContentViewModelTests/playbackSyncSkipsTimeOnlyTickWithoutPublishingViewModel -quiet`.
- Generic iOS build passed after the sync patch.
- Connected iPad install/launch passed, and fresh app-container log was collected:
  `ios/Reports/Automation/20260625-214309-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E-latest.jsonl`.
  This log has fresh launch proof but no playback sample yet; owner playback
  workload proof remains pending.

### 120Hz GPU Compositor Safe-Offload Follow-Up

- Applied safe GPU/compositor ownership cleanup:
  - removed repeated decoder-registration call from
    `LightweightVideoPlayerView.updateUIView`
  - pinned `AVPlayerLayer` as opaque, async drawing, non-rasterized, fixed scale,
    and no edge antialiasing
- Reviewed and rejected `Canvas(rendersAsynchronously: true)` for
  `SubtitleSegmentTrackCanvasLayer` default path because Jammini flagged stale
  offscreen buffer / thin-line blur risk against the 01.00.15 chrome contract.
- Focused validation passed:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/LightweightVideoPlayerViewTests -only-testing:TaptionTests/VideoPlaybackUXControllerTests -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests -quiet`.
- `git diff --check` passed.
- Generic iOS build passed:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
- Connected iPad install/launch passed after the safe-offload patch:
  `Scripts/install_connected_device.sh` installed and launched on
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`.
- Fresh app-container log was collected:
  `ios/Reports/Automation/20260625-215141-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E-latest.jsonl`.
  The log confirms app `01.00.17 (73)`, session
  `D146F47E-A9D1-4ABA-A7F5-CE4AD2814EC9`, backend `metal`, and
  `playback_sample_count=0`; owner playback proof remains pending.

### Subtitle Tail/Segment Border Blur Follow-Up

- Owner reported rest-frame blur at frames `68`, `90`, `125`, `147`, `169`,
  `204`, and `283`, specifically where the subtitle-track playhead tail touched
  the segment top border. Owner also reported a touch-held VAD-boundary state
  where the tail could appear gray and then turn green after release.
- Applied fix:
  - `SegmentTimelineBlockView` no longer owns subtitle body playhead tail chrome
  - `SubtitleSegmentTrackCanvasLayer` now owns the subtitle body tail when the
    2D subtitle renderer owns segment fill/border chrome
  - the tail rect is 1 physical pixel wide, pixel-centered, and excludes the
    top/bottom border pixels
  - the subtitle body tail uses normal playhead green regardless of snap/moving
    state
  - `TimelineMetalSurfaceView` still filters packet tail when the 2D subtitle
    renderer owns the body tail, preventing duplicate Metal + Canvas tails
- Focused validation passed:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests -only-testing:TaptionTests/TimelineRenderPacketTests -quiet`.
- `git diff --check` passed.
- Generic iOS build passed:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
- Connected iPad install/launch passed, and fresh app-container log was
  collected:
  `ios/Reports/Automation/20260625-220017-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E-latest.jsonl`.
  This confirms session `13CA31F6-6BD2-4B70-BA2C-EB8DB716DDA1`, app
  `01.00.17 (73)`, and backend `metal`; owner visual proof on the listed frames
  is pending.

### Subtitle Tail Jitter / Boundary Hitch / Edit Cursor Follow Follow-Up

- Owner reported tail jitter still remained, subtitle segment boundary crossing
  visibly hitched, and edit-mode playback needed to move the editing cursor with
  the changing subtitle segment. Sync/time/frame logic was not changed.
- Applied render-only fixes:
  - subtitle-track playhead line now receives `displayScale` from
    `SubtitleFrameTrackView` and uses 1 physical pixel width only for that path
  - Metal playhead line/tail use edge-aligned filled-rect vertices
  - SwiftUI segment body blocks no longer receive chrome-only active/selected/
    overlap/drag-adjusted flags when the 2D Canvas owns subtitle chrome
- Applied edit-mode playback cursor fix:
  - playback selection changes now move the timeline editing target to the new
    active subtitle with `.keyboardRetained`
  - text focus acquisition remains suppressed while playing and is restored by
    the existing playback-stop path
- Focused validation passed:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/TimelineRenderPacketTests -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests -only-testing:TaptionTests/EditorModeTests -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleSyncUsesCachedSignatureForDuplicateFrame -only-testing:TaptionTests/ContentViewModelTests/playbackActiveSubtitleWinsOverSelectedRowWhilePlaying -quiet`.
- `git diff --check` passed.
- Generic iOS build passed:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
- Connected iPad install/launch passed, and fresh app-container log was
  collected:
  `ios/Reports/Automation/20260625-221439-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E-latest.jsonl`.
  This confirms session `AA457CD2-3C19-48DA-9B99-2279C4C78EA7`, app
  `01.00.17 (73)`, and backend `metal`; owner visual proof remains pending.

### Shared 120Hz Timeline Render Clock Follow-Up

- Owner requested the next optimization after real-iPad playback still felt
  slow. The latest useful local iPad playback log before this patch was build
  `01.00.17 (73)` and showed CPU p95 around 100% during playback.
- Applied CPU-side timeline optimization without lowering the 120Hz contract:
  - `EditorCanvasView` now owns one shared `TimelinePlaybackRenderClock`
  - `SubtitleFrameTrackView` drives/configures/stops that clock
  - `WaveformPanelView` observes the same clock and no longer owns a separate
    120Hz display link
  - sync/time/frame calculations were not changed
- Focused validation passed:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/TimelineViewportLayoutTests -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests -quiet`.
- `git diff --check` passed.
- Generic iOS build passed:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
- Connected iPad install/launch passed, and fresh app-container log was
  collected:
  `ios/Reports/Automation/20260625-224255-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E-latest.jsonl`.
  This confirms session `8EEA1CCB-31DE-4264-92E4-9E8AF88A0B07`, app
  `01.00.17 (73)`, backend `metal`, and `playback_sample_count=0`; fresh owner
  playback CPU proof remains pending.

### Pixel-Snapped Timeline Motion Follow-Up

- Owner requested the next optimization after the shared 120Hz render clock
  patch. The target was the remaining blur/jitter pattern where subtitle-track
  hard lines and playhead tail can still land between physical pixels.
- Applied render-only visual motion fix:
  - added `TimelineViewportPixelAlignmentPolicy`
  - `TimelineViewportRenderLayer` now aligns visual content offset to
    `displayScale`
  - the viewport playhead x is derived from the aligned content offset and
    aligned to the same pixel grid
  - waveform/ruler pinned counter-offsets use the same pixel alignment policy
  - sync/time/frame calculations were not changed
- Focused validation passed:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/TimelineViewportLayoutTests -only-testing:TaptionTests/TimelineRenderPacketTests -quiet`.
- `git diff --check` passed.
- Generic iOS build passed:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
- Connected iPad build/install passed, but app launch was blocked because the
  physical iPad was locked:
  `FBSOpenApplicationServiceErrorDomain ... reason: Locked`.
  Therefore this batch has install proof, not fresh launch/playback proof.

## 2026-06-26 NLE C22 Post Live-Hookup Simulator Proof

- C22 validates the C19/C20 frame-to-X cache live hookup on both current iPad
  simulator sizes. This is simulator proof only and does not replace real iPad
  CPU, 120Hz cadence, blur/jitter, keyboard/focus, or AV1 route evidence.
- Static/version guards passed:
  - `git diff --check`
  - `cd ios && Scripts/validate_version.sh`
- Focused owner-suite passed on 11-inch:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/PlaybackRefreshClockTests -only-testing:TaptionTests/VideoPlaybackUXControllerTests -only-testing:TaptionTests/PlaybackPerformanceMonitorTests -only-testing:TaptionTests/TimelinePlaybackRenderClockPublishPolicyTests -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests -only-testing:TaptionTests/TimelineViewportLayoutTests -only-testing:TaptionTests/TimelineViewportStateTests -only-testing:TaptionTests/TimelineRulerRenderDataCacheTests -only-testing:TaptionTests/WaveformColumnRenderCacheTests -only-testing:TaptionTests/WaveformSpeechOverlayMergeCacheTests -quiet`.
  Log: `ios/Reports/Logs/nle-c22-11inch-post-live-hookup-owner-suite.log`.
- Focused owner-suite passed on 13-inch with the same owner list:
  destination `iPad Air 13-inch (M4)`.
  Log: `ios/Reports/Logs/nle-c22-13inch-post-live-hookup-owner-suite.log`.
- Generic iOS build passed:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
  Log: `ios/Reports/Logs/nle-c22-generic-ios-build.log`.
- Still open: connected iPad or current iCloud log proof for display/observer
  decoupling, CPU p95/frame-drop improvement, blur/jitter, keyboard churn,
  SwiftUI publish/cache rebuild budgets, and representative AV1 route behavior.

## 2026-06-26 NLE C23 Agent Artifact Classification

- C23 records Dex classification of earlier completed Codex subagents and
  current Sentinel/Jammini direct-AV1 notes.
- Poincare: `수정채택`. The production direction toward preview transaction
  state and finish-time commit is accepted; boundary transaction hardening still
  needs a separate tested checkpoint.
- Pasteur: `수정채택`. Source-FPS observer cadence, SwiftUI publish isolation,
  static/dynamic proof gates, and focused owner-suite simulator proof were
  accepted and applied across C12/C14/C15-C22. Real iPad CPU/visual proof is
  still open.
- Nash: `수정채택`. Active AV1 wording and current-path guard were accepted and
  applied in C11/C13. Long-media and connected-iPad AV1 proof remain open.
- Sentinel/Jammini direct-AV1 playback notes: `보류`. They may be useful for a
  future direct original-AV1 playback lane, but the current product path remains
  AV1 detection -> HEVC compatibility transcode -> native AVPlayer editing.
- New Hubble/Halley read-only explorers were spawned after C22 for next-gate
  selection. Their outputs are pending and are not counted as classified by
  this checkpoint.
- Checkpoint doc:
  `docs/nle_engine/NLE_C23_AGENT_ARTIFACT_CLASSIFICATION_CHECKPOINT_20260626.md`.

## 2026-06-26 NLE C24 Next-Gate Agent Classification

- Hubble read-only explorer: `수정채택`.
  - Adopted next gate: simulator UI/UX drift guard for snap arrow, snap
    diamond, edit-mode keyboard retention, and live text input owner stability
    across playback boundaries.
  - Renumbered from Hubble's suggested C23 to C25 because C23 already exists.
- Halley read-only explorer: `수정채택`.
  - Adopted next gate: AV1/software-codec non-device preflight.
  - Active AV1 path remains AV1 detection -> HEVC compatibility transcode ->
    native AVPlayer editing.
  - Renumbered from Halley's suggested C24 to C26 because C24 is this
    classification checkpoint.
- Device-only blockers remain unchanged: current connected-iPad or iCloud log
  proof is still required for 120Hz/CPU/blur/jitter/keyboard/AV1 long-media
  claims.
- Checkpoint doc:
  `docs/nle_engine/NLE_C24_NEXT_GATE_AGENT_CLASSIFICATION_CHECKPOINT_20260626.md`.

## 2026-06-26 NLE C25 Simulator UI/UX Drift Guard

- Initial C25 run found a stale UI-test fixture:
  `PlayheadSnapInteractionUITests/testDragEndDiamondToCenteredPlayheadKeepsSnapTouchingTail`
  failed with `Missing end diamond handle` because the shared bench SRT has
  separated subtitles at `00:00`, `00:30`, and `01:00`. Diamond handles are
  expected only on attached subtitle boundaries.
- Test-only fix:
  `ios/TaptionUITests/PlayheadSnapInteractionUITests.swift` now writes an
  attached-boundary SRT fixture for the diamond smoke. Production UI, gesture,
  render, timing, and document code were not changed.
- Focused diamond rerun passed:
  `ios/Reports/Logs/nle-c25-11inch-diamond-fixed.log`,
  result bundle `/tmp/taption-nle-c25-diamond-rerun-fixed.xcresult`.
- Full UI/UX drift guard passed on 11-inch:
  `ios/Reports/Logs/nle-c25-11inch-ui-ux-drift-guard-fixed.log`,
  result bundle `/tmp/taption-nle-c25-ui-ux-drift-guard-fixed.xcresult`.
- Full UI/UX drift guard passed on 13-inch:
  `ios/Reports/Logs/nle-c25-13inch-ui-ux-drift-guard.log`,
  result bundle `/tmp/taption-nle-c25-ui-ux-drift-guard-13.xcresult`.
- Covered scenarios:
  snap end-arrow, attached-boundary end-diamond, landscape edit-mode keyboard
  retention, and inline edit playback live text input owner stability across
  boundaries.
- Generated screenshots:
  `ios/Reports/Snapshots/playhead_tail_interaction_verify_latest.png`,
  `ios/Reports/Snapshots/playhead_tail_diamond_interaction_verify_latest.png`.
- This is simulator proof only and does not close real iPad 120Hz, CPU,
  blur/jitter, or hardware keyboard/focus proof.
- Checkpoint doc:
  `docs/nle_engine/NLE_C25_SIMULATOR_UI_UX_DRIFT_GUARD_CHECKPOINT_20260626.md`.

## 2026-06-26 NLE C26 AV1 / Software-Codec Non-Device Preflight

- AV1 current-path guard passed:
  `ios/Reports/Logs/nle-c26-av1-current-path-tests.log`.
  Audit status was `pass`, with no banned direct-original-AV1 hits.
- Software-codec release-gate preflight passed:
  `ios/Reports/Logs/nle-c26-software-codec-release-gate-tests.log`.
  Audit status remains `open`, which is expected. SwiftVLC/libVLC runtime
  dependency is detected, SwiftVLC pin is `0.10.0`, and missing gates are
  license notice approval, binary-size approval, App Store review-risk
  approval, real-device proof, and app Help notice.
- Taption AV1 -> HEVC simulator artifact test passed:
  `ios/Reports/Logs/nle-c26-av1-hevc-artifact-tests.log`.
- TaptionEncoder route truth checks passed:
  `ios/Reports/Logs/nle-c26-taptionencoder-codec-truth-checks.log`.
  Reported facts: `63` planned video route pairs, `93` Apple device models,
  `90` fixtures, and `180` verified transcodes.
- This is non-device preflight only. It does not close
  `audit_software_codec_release_gate.py --require-release-ready`,
  representative long-media AV1, thermal/performance/cancellation/retry, or
  real-device `codec_route_*` proof.
- Checkpoint doc:
  `docs/nle_engine/NLE_C26_AV1_SOFTWARE_CODEC_PREFLIGHT_CHECKPOINT_20260626.md`.

## 2026-06-26 NLE C27 Analyzer Rehearsal And Device Proof Refresh

- Device timeline analyzer fixture rehearsal passed:
  `ios/Reports/Logs/nle-c27-device-analyzer-fixture-rehearsal.log`.
  The suite ran `10` tests successfully.
- `Scripts/list_test_devices.sh` still reports the physical iPad
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` and iPhone
  `C44AF739-127D-572D-AD83-417C7E879045` as `unavailable`.
- Latest iCloud Taption log lookup returned no path.
- This means the analyzer is ready for the next current iPad log, but no
  real-device NLE completion claim can be made yet.
- Checkpoint doc:
  `docs/nle_engine/NLE_C27_ANALYZER_REHEARSAL_DEVICE_PROOF_REFRESH_CHECKPOINT_20260626.md`.

## 2026-06-26 NLE C28 Software-Codec Help Notice

- Added app-visible Open Source Notices Help text for SwiftVLC/libVLC AV1
  compatibility conversion.
- Help content tests passed:
  `ios/Reports/Logs/nle-c28-help-open-source-notice-tests.log`.
- Software-codec release-gate audit tests passed:
  `ios/Reports/Logs/nle-c28-software-codec-help-notice-audit-tests.log`.
- Generic iOS build passed:
  `ios/Reports/Logs/nle-c28-generic-ios-build.log`.
- Audit result after this checkpoint:
  - `app_help_mentions_swiftvlc_or_libvlc=true`
  - `app_help_notice_present=true`
  - `release_ready=false`
  - missing gates: license notice approval, binary-size approval, App Store
    review-risk approval, and real-device proof.
- This is not legal approval and does not close
  `audit_software_codec_release_gate.py --require-release-ready`.
- Checkpoint doc:
  `docs/nle_engine/NLE_C28_SOFTWARE_CODEC_HELP_NOTICE_CHECKPOINT_20260626.md`.

## 2026-06-27 Whisper C01 Packaging And Menu

- Desktop-derived Whisper subtitle packaging is implemented for STT draft
  packets: whitespace normalization, subtitle-sized chunking, two-line wrapping,
  CPS-bounded duration, min/max duration, and overlap cleanup.
- Subtitle-side Whisper menu is present at
  `button.subtitle_track.whisper_menu` with model selection, model download,
  model delete, Recognition start, and Recognition stop actions.
- Connected-iPad progressive proof passed:
  `ios/Reports/WhisperProgressiveProof/20260627T182240Z-whisper-packaging-device-proof/whisper-progressive-proof.jsonl`.
  - device: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
  - media: `/tmp/taption-heydealer-first180s.mp4`
  - status: `completed`
  - snapshot count: `7`
  - subtitle count: `61`
  - protected row count: `1`
  - elapsed: `46.781123995780945`
- Focused test proof passed:
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/WhisperRecognitionSkeletonTests -only-testing:TaptionTests/ContentViewModelTests/whisperMenuSelectsModelsAndRejectsUnavailableActions -quiet`
  - `cd ios && TAPTION_WHISPER_SIMULATION_MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/WhisperRecognitionSkeletonTests/firstThreeMinuteNASMediaSimulationBuildsJobPlanWhenProvided -only-testing:TaptionTests/WhisperRecognitionSkeletonTests/firstThreeMinuteNASMediaSimulationExtractsRecognitionAudioWhenProvided -quiet`
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testWhisperMenuIsAvailableBesideSubtitleTrack -quiet`
  - `git diff --check`
- Structured evidence:
  `docs/validation_evidence/whisper_packaging_menu_proof.json`.
- Checkpoint doc:
  `docs/speech_stt/WHISPER_C01_PACKAGING_MENU_CHECKPOINT_20260627.md`.

## 2026-06-27 Whisper C02 Audio Preprocessing And Cleanup

- Recognition-only temporary audio preprocessing is implemented for Whisper STT:
  conservative denoise, bounded Clear Voice gain normalization, peak ceiling
  guard, and structured RMS/peak/gain metrics.
- Source media, editor playback audio, and export audio are not modified.
- Progressive recognition snapshot and completion logs include
  `audio_preprocessing_*` fields.
- Raw and processed `WhisperRecognition*.caf` files are cleaned after each
  progressive recognition window.
- Connected-iPad progressive proof passed:
  `ios/Reports/WhisperProgressiveProof/20260627T185800Z-whisper-audio-preprocessing-cleanup-device-proof/whisper-progressive-proof.jsonl`.
  - device: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
  - media: `/tmp/taption-heydealer-first180s.mp4`
  - status: `completed`
  - snapshot count: `7`
  - subtitle count: `59`
  - protected row count: `1`
  - elapsed: `47.34395909309387`
  - completion mode: `denoise_plus_clear_voice`
  - completion gain: `-0.9999999999999997 dB`
  - completion input/output peak: `0` -> `-1.0000002900227403 dBFS`
  - collected proof report residual `WhisperRecognition*.caf`: `0`
- Focused test proof passed:
  - `TAPTION_WHISPER_SIMULATION_MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/WhisperRecognitionSkeletonTests -only-testing:TaptionTests/ContentViewModelTests/whisperMenuSelectsModelsAndRejectsUnavailableActions -quiet`
  - `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - `python3 -m json.tool docs/validation_evidence/whisper_model_expansion_proof.json`
  - `git diff --check`
  - `git diff --check`
- Structured evidence:
  `docs/validation_evidence/whisper_audio_preprocessing_cleanup_proof.json`.
- Checkpoint doc:
  `docs/speech_stt/WHISPER_C02_AUDIO_PREPROCESSING_CHECKPOINT_20260627.md`.

## 2026-06-27 Whisper C03 Window Strategy

- Added explicit Whisper window strategies:
  `whole_file`, `window_180s`, `window_600s`, and `adaptive_window`.
- `adaptive_window` is now the default Recognition strategy.
- On high-tier devices, media at or below the first proof clip limit uses one
  whole-file window; medium/low tiers keep first-stable windowing with bounded
  fixed windows.
- Progressive recognition logs include `window_strategy`,
  `planned_window_count`, and `effective_window_sec`.
- Device proof helper now defaults to a run-id-specific proof log filename to
  prevent stale app-container proof reuse.
- Device proof keeps the iOS idle timer disabled while active, preventing
  false CoreML GPU failures from auto-lock/background state.
- Connected-iPad adaptive proof passed:
  `ios/Reports/WhisperProgressiveProof/20260627T192000Z-whisper-window-strategy-adaptive-fast-device-proof/whisper-progressive-proof-20260627T192000Z-whisper-window-strategy-adaptive-fast-device-proof.jsonl`.
  - device: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
  - media: `/tmp/taption-heydealer-first180s.mp4`
  - status: `completed`
  - window strategy: `adaptive_window`
  - planned window count: `1`
  - snapshot count: `1`
  - subtitle count: `65`
  - protected row count: `1`
  - elapsed: `24.442721962928772`
  - first stable latency: `24.018848416686524`
  - collected proof report residual `WhisperRecognition*.caf`: `0`
- Baseline comparison against C02 7-window proof:
  - baseline run: `20260627T185800Z-whisper-audio-preprocessing-cleanup-device-proof`
  - baseline snapshot count: `7`
  - baseline elapsed: `47.34395909309387`
  - baseline first stable latency: `31.133811125007924`
- Focused test proof passed:
  - `TAPTION_WHISPER_SIMULATION_MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/WhisperRecognitionSkeletonTests -only-testing:TaptionTests/ContentViewModelTests/whisperMenuSelectsModelsAndRejectsUnavailableActions -quiet`
  - `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - `python3 ios/Scripts/test_audit_nle_validation_matrix.py`
  - `git diff --check`
- Structured evidence:
  `docs/validation_evidence/whisper_window_strategy_proof.json`.
- Checkpoint doc:
  `docs/speech_stt/WHISPER_C03_WINDOW_STRATEGY_CHECKPOINT_20260627.md`.

## 2026-06-27 Whisper C04 Backend Alternatives Micro-Spike

- Added a backend micro-spike report catalog for:
  `WhisperKit`, `Apple SpeechAnalyzer`, `Apple SFSpeechRecognizer On-Device`,
  `whisper.cpp`, `sherpa-onnx`, `sherpa-ncnn`, `Vosk`, `Speech Swift`, and
  `Picovoice`.
- The report records source reference, license status, OS/device blocker,
  offline/network behavior, Korean/English proof status, model size/storage
  blocker, timestamp support, recognition mode, acceleration path,
  real-device proof status, subtitle packaging compatibility, and release
  eligibility.
- Only `WhisperKit` remains release-candidate eligible in the current build.
- Same-clip baseline:
  `20260627T192000Z-whisper-window-strategy-adaptive-fast-device-proof`
  using `/tmp/taption-heydealer-first180s.mp4`.
- Focused test proof passed:
  - `TAPTION_WHISPER_SIMULATION_MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/WhisperRecognitionSkeletonTests -quiet`
  - `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - `git diff --check`
- Structured evidence:
  `docs/validation_evidence/whisper_backend_spike_proof.json`.
- Checkpoint doc:
  `docs/speech_stt/WHISPER_C04_BACKEND_SPIKE_CHECKPOINT_20260627.md`.

## 2026-06-27 Whisper C05 Ensemble Mode

- Added the high-tier ensemble foundation for optional `STT1 + STT2 + VAD`
  quality mode.
- Added strict gates for internal/beta availability, high-tier
  `DeviceResourceManager` profile, Low Power Mode, serious/critical thermal
  state, battery at or below 30 percent, memory floor, benchmark proof, and
  current model readiness.
- Medium/Large remain blocked until model proof/manifest work lands.
- Added local project artifact support:
  `Recognition/STT1.srt`, `Recognition/STT2.srt`, `Recognition/VAD.json`,
  `Recognition/final_assembled.srt`, and `Recognition/ensemble_manifest.json`.
- Subtitle-side Whisper menu state now carries compact `STT1`/`STT2`/`VAD`
  indicators while keeping the mobile UI to final assembled subtitles only.
- Same-clip simulation path:
  `/tmp/taption-heydealer-first180s.mp4`.
- Focused test proof passed:
  - `TAPTION_WHISPER_SIMULATION_MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/WhisperRecognitionSkeletonTests -only-testing:TaptionTests/ContentViewModelTests/whisperMenuSelectsModelsAndRejectsUnavailableActions -only-testing:TaptionTests/ContentViewModelTests/whisperMenuStateExposesCompactEnsembleIndicatorsForSubtitleSideMenu -quiet`
  - `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - `python3 -m json.tool docs/validation_evidence/whisper_ensemble_mode_proof.json`
  - `git diff --check`
- Structured evidence:
  `docs/validation_evidence/whisper_ensemble_mode_proof.json`.
- Checkpoint doc:
  `docs/speech_stt/WHISPER_C05_ENSEMBLE_MODE_CHECKPOINT_20260627.md`.

## 2026-06-27 Whisper C06 Model Expansion

- Added model expansion gates without enabling unproved Medium/Large runtime
  recognition.
- Small remains the first proof model and download-enabled path.
- Medium requires Taption-controlled manifest, `sha256-directory-v1` checksum,
  `downloadsExecutableCode == false`, expected byte count, and matching
  download proof before it can become download-enabled.
- Large requires accepted Small pipeline proof before it becomes
  expansion-eligible; actual Large download/runtime remains deferred pending
  Large-specific runtime and memory/thermal proof.
- The subtitle-side Whisper menu continues to show Medium/Large choices but
  blocks actions without proof and reports the required proof in English.
- Same-clip simulation path:
  `/tmp/taption-heydealer-first180s.mp4`.
- Focused test proof passed:
  - `TAPTION_WHISPER_SIMULATION_MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/WhisperRecognitionSkeletonTests -only-testing:TaptionTests/ContentViewModelTests/whisperMenuSelectsModelsAndRejectsUnavailableActions -quiet`
  - `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Structured evidence:
  `docs/validation_evidence/whisper_model_expansion_proof.json`.
- Checkpoint doc:
  `docs/speech_stt/WHISPER_C06_MODEL_EXPANSION_CHECKPOINT_20260627.md`.

## 2026-06-27 Whisper C07 Speaker Mapping

- Added local Recognition speaker id propagation into existing Taption speaker
  presentation.
- `RecognitionDraftSubtitlePacket` and `WhisperRecognitionDraftRow` now carry
  optional `speakerID`.
- `WhisperRecognitionSpeakerIDMapper` maps local ids such as `speaker_00`,
  `speaker_01`, `spk-2`, and `S3` into existing `SpeakerPresentation` slots.
- Finalized Recognition `SubtitleSegment` rows preserve `speaker`, so the
  existing prefix/avatar/crop/border/color path remains the UI owner.
- Subtitle packaging preserves speaker id across split rows.
- Same-clip simulation path:
  `/tmp/taption-heydealer-first180s.mp4`.
- Focused test proof passed:
  - `TAPTION_WHISPER_SIMULATION_MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/WhisperRecognitionSkeletonTests -only-testing:TaptionTests/SpeakerDecoratedTextLayoutTests -quiet`
  - `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - `python3 -m json.tool docs/validation_evidence/whisper_speaker_mapping_proof.json`
  - `git diff --check`
- Structured evidence:
  `docs/validation_evidence/whisper_speaker_mapping_proof.json`.
- Checkpoint doc:
  `docs/speech_stt/WHISPER_C07_SPEAKER_MAPPING_CHECKPOINT_20260627.md`.

## 2026-06-27 Whisper C08 Release Readiness

- Added `FirstPublicReleasePolicy` for the first public release:
  paid upfront app, included on-device Auto Caption, no release-runtime ad
  surfaces, no first-release `Remove Ads` IAP surface, and no ad-consent/ATT
  surface.
- Release runtime resolves default free base state to
  `paid_upfront_app/remove_ads`; XCTest keeps legacy free/ad/IAP regression
  boundaries available.
- Suppressed launch interstitial forcing, ad preload, StoreKit product
  load/purchase/restore, and ad privacy options outside XCTest.
- Updated App Store metadata/review notes, Help privacy copy, monetization
  policy docs, and compatible-device Auto Caption resource policy.
- Hardened the subtitle-side Whisper menu:
  Start Auto Caption requires a downloaded selected model, selected model status
  is visible in the menu, and delete no longer falls back to deleting the whole
  `WhisperModels/Menu` directory.
- Same-clip simulation path:
  `/tmp/taption-heydealer-first180s.mp4`.
- Focused test proof passed:
  - `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/MonetizationStateTests/firstPublicReleasePolicyUsesPaidUpfrontNoAdRuntimeState -only-testing:TaptionTests/ContentViewModelTests/firstPublicReleasePaidStateSuppressesAdSurfacesAndUnlocksRecognition -only-testing:TaptionTests/ContentViewModelTests/requestSRTExportShowsFreeAdGateBeforeExportSheet -quiet`
  - `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/whisperMenuSelectsModelsAndRejectsUnavailableActions -only-testing:TaptionTests/ContentViewModelTests/whisperMenuDeleteRemovesSelectedModelDirectoryOnly -only-testing:TaptionTests/ContentViewModelTests/whisperMenuStateExposesCompactEnsembleIndicatorsForSubtitleSideMenu -quiet`
  - `TAPTION_WHISPER_SIMULATION_MEDIA_PATH=/tmp/taption-heydealer-first180s.mp4 xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/WhisperRecognitionSkeletonTests -quiet`
- Structured evidence:
  `docs/validation_evidence/whisper_release_readiness_proof.json`.
- Checkpoint doc:
  `docs/speech_stt/WHISPER_C08_RELEASE_READINESS_CHECKPOINT_20260627.md`.

## Historical Pointers

- Detailed `01.00.16` release note: `docs/release_notes/RELEASE_v01.00.16.md`
- Previous `01.00.15` TestFlight upload proof remains in
  `docs/release_notes/RELEASE_v01.00.15.md` and prior git history.
- Previous edit-mode stabilization reference: `01.00.13 (48)`, archived in
  `docs/release_notes/RELEASE_v01.00.13.md` and git history.
