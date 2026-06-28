# Taption NLE Migration Plan

Live queue status: archived/reference only.

This file is no longer a live action-item queue. All remaining NLE, playback,
touch, and UI-breakage work must be tracked in
`docs/planning_queue/ACTION_ITEMS.md` under `P0. Complete NLE / Playback Speed`.
Keep this file as historical design/proof context because repo scripts and
checkpoint ledgers still reference it.

이 파일은 기존 루트 `optimize.md`와 `implementation_plan.md`를 통합한 NLE
마이그레이션 설계/증거 컨텍스트다. 새 live action item을 여기에 추가하지 않는다.

## Goal

- 기준 UI/UX: `v01.00.15` 자막 편집 시나리오.
- 목표 구조: Final Cut Pro, LumaFusion, CapCut, VLLO 같은 NLE-class 내부
  구조. 단, visible UI/UX는 바꾸지 않는다.
- 핵심 방향: SwiftUI 전체 트리 invalidation을 줄이고, media / playback
  clock / timeline render surface / drag preview / document commit / text
  focus / codec route / diagnostics owner를 분리한다.
- 화면 계약: iPad Pro는 최대 120Hz visual cadence를 유지한다. AVPlayer
  observer는 소스 영상 FPS까지만 책임진다.

## Current Runtime Proof

최신 실기기 app-container playback workload는 strict analyzer 기준으로
통과했다. 기준 source는 C71 checkpoint이며, 현재 dense playback hot-path
refresh는 C101 AV-only CPU split checkpoint다. C90은 local/focused proof와
connected-iPad basic + dense NLE snap on/off proof까지 통과했고, C91은
connected-iPad editor workflow에서 boundary recomputation summary gate를
통과했다. C97은 dense playback snap on/off에서 active subtitle projection
reuse와 기존 cadence/cache/publish gates를 통과했다. C99 local slice는
duplicate same-frame playback position fan-out and touch viewport write
coalescing을 적용했지만 dense CPU p95를 닫지 못했다. C101은 AV/baseline
playback CPU가 root owner가 아님을 증명했으므로, C102는 UI fan-out /
active-subtitle / timeline publish proof-first slice로 유지한다.

- source:
  - `docs/nle_engine/NLE_C97_PLAYBACK_PROJECTION_REUSE_CHECKPOINT_20260628.md`
  - C97 dense NLE snap-on proof:
    `ios/Reports/BetaDeviceTest/c97-projection-reuse-snap-on/nle-device-timeline-analysis.txt`
  - C97 dense NLE snap-off proof:
    `ios/Reports/BetaDeviceTest/c97-projection-reuse-snap-off/nle-device-timeline-analysis.txt`
  - `docs/nle_engine/NLE_C91_BOUNDARY_RECOMPUTATION_SUMMARY_CHECKPOINT_20260628.md`
  - C91 editor workflow proof:
    `ios/Reports/BetaDeviceTest/20260628T-c91-boundary-recomputation-editor/nle-device-timeline-analysis.txt`
  - `docs/nle_engine/NLE_C90_SNAP_CANDIDATE_CACHE_CHECKPOINT_20260628.md`
  - C90 basic proof:
    `ios/Reports/BetaDeviceTest/20260628T-c90-snap-cache-basic/`
  - C90 dense NLE snap-on proof:
    `ios/Reports/BetaDeviceTest/20260628T-c90-snap-cache-nle-snap-on/nle-device-timeline-analysis.txt`
  - C90 dense NLE snap-off proof:
    `ios/Reports/BetaDeviceTest/20260628T-c90-snap-cache-nle-snap-off/nle-device-timeline-analysis.txt`
  - `docs/nle_engine/NLE_C89_PLAYHEAD_SUBTITLE_MEASUREMENT_BYPASS_CHECKPOINT_20260628.md`
  - C89 strict proof:
    `ios/Reports/BetaDeviceTest/playhead-measurement-bypass-strict-nle/nle-device-timeline-analysis.txt`
  - C89 changed-feature proof:
    `ios/Reports/BetaDeviceTest/playhead-measurement-bypass-device/changed-feature-device-validation-manifest.json`
  - `docs/nle_engine/NLE_C71_RUNTIME_HOT_PATH_FINAL_GATE_CHECKPOINT_20260627.md`
  - post-evidence refresh:
    `ios/Reports/BetaDeviceTest/20260627T-postevidence-nle-playback/beta-device-test.jsonl`
  - post-evidence analyzer:
    `ios/Reports/BetaDeviceTest/20260627T-postevidence-nle-playback/nle-device-timeline-analysis.txt`
  - post-evidence real-device gate:
    `ios/Reports/Logs/nle-postevidence-real-device-proof-manifest.json`
  - `ios/Reports/BetaDeviceTest/20260627T054537Z/beta-device-test.jsonl`
  - `ios/Reports/Automation/20260627-144701-ipad-beta-device-test-c71-latest.jsonl`
  - `ios/Reports/Automation/20260627-144701-ipad-beta-device-test-c71-input.jsonl`
  - `ios/Reports/Automation/20260627-144701-ipad-beta-device-test-c71-nle-analysis.txt`
- result:
  - `failures=[]`
  - `display_fps_max=120.0`
  - `source_fps_max=30.0`
  - `observer_fps_max=30.0`
  - C89 strict proof records `display_observer_decoupled=true`,
    `playback_sample_count=4`, `render_packet_sample_count=9`,
    `cpu_p95_percent=47.8`, `frame_drop_count=0`,
    `playback_cache_rebuild_event_count=0`, and
    `swiftui_publish_event_count=0`.
  - C90 dense proof preserves snap on/off cadence with dense paired SRT `48`,
    boundary crossings `70`, display `120.0`, observer `30.0`, frame drops `0`,
    playback cache rebuilds `0`, SwiftUI publish events `0`, and
    `failures=[]`; CPU p95 remains high at `95.0` / `96.7`.
  - C91 editor workflow proof records one
    `nle_boundary_recomputation_summary`, `boundary_adjustment_update_total=1`,
    `boundary_adjusted_rows_total=1`, `boundary_recomputation_max_ms=0.08570833597332239`,
    `display_fps_max=120.0`, `observer_fps_max=30.0`, `swiftui_publish_event_count=0`,
    and analyzer `failures=[]`.
  - C97 dense proof preserves snap on/off cadence with dense paired SRT `48`,
    boundary crossings `70`, display `120.0`, observer `30.0`, frame drops `0`,
    playback cache rebuilds `0`, SwiftUI publish events `0`, and
    `failures=[]`. Current-session projection reuse summaries were `236` for
    snap on and `239` for snap off. CPU p95 remains high at `95.1` / `95.0`,
    so the final CPU budget remains open.
  - C99 local patch coalesces duplicate same-frame `playTimePublisher` fan-out,
    adds budget counters for sent/skipped playback position publishes, exposes
    those counters in `analyze_device_timeline_log.py`, and moves the
    touch-widget duplicate-frame guard ahead of `viewportState.centerOnFrame(...)`.
    Connected-iPad dense proof preserved cadence/cache/publish/frame-drop gates
    but did not close CPU p95: `c99-cpu-publisher-snap-on` recorded CPU p95
    `96.4`, projection reuse `239`, and playback position publish/skip `266` /
    `40`; `c99-cpu-publisher-snap-off` recorded CPU p95 `96.6`, projection reuse
    `226`, and playback position publish/skip `262` / `31`. Both failed
    `--max-cpu-p95 94.9`, so the CPU budget remains open. STT/touch regression
    `c99-stt-prewarm-touch-overlap` passed with analyzer `failures=[]`, first
    preview p95 `7.870624991483055ms`, mode-lock p95 `5.199749997700565ms`,
    touch move-to-visual p95 `7.610833330545574ms`, sample rate
    `120.39061763620113Hz`, and STT/touch overlap max `32.0ms`.
  - C100 adds a DEBUG-only AV-only CPU probe for the next dense-device experiment:
    `TAPTION_DEBUG_C100_AV_ONLY_CPU_PROBE=1`. The probe samples playback
    performance after the AV playback state is computed, updates only the silent
    video state, and returns before active-subtitle sync, timeline publish, and
    frame/time publisher fan-out. The analyzer now summarizes
    `debug_av_only_cpu_probe_tick_count` from the existing
    `swiftui_playback_publish_budget` event.
  - C101 wires that DEBUG flag through `run_beta_device_test.sh` and adds the
    analyzer gate `--require-debug-av-only-cpu-probe`, which fails unless
    `debug_av_only_cpu_probe_tick_count > 0`. Connected-iPad dense AV-only probe
    now passes both snap states:
    - `c101-av-only-cpu-probe-snap-on`: dense paired SRT `48`, display `120.0`,
      observer/source `30.0`, frame drops `0`, playback samples `8`,
      SwiftUI publish events `0`, probe ticks `476`, CPU p95 `5.3`, and
      analyzer `failures=[]`.
    - `c101-av-only-cpu-probe-snap-off`: dense paired SRT `48`, display `120.0`,
      observer/source `30.0`, frame drops `0`, playback samples `8`,
      SwiftUI publish events `0`, probe ticks `473`, CPU p95 `5.9`, and
      analyzer `failures=[]`.
    This proves the AV-only/baseline playback path is not the source of the C99
    dense CPU p95 `96.x` failure. The next NLE implementation slice should stay
    on Taption UI fan-out/active-subtitle/timeline publish work. Because the
    probe intentionally returns before active-subtitle sync, boundary-crossing
    gates belong to the normal dense playback runs, not to the AV-only probe.
  - C102 Jammini/Hangyeol handoff
    `docs/agent_communication/sentinel/handoffs/review_taption_c102_ui_fanout_20260628.md`
    is modified-adopted only for direction. The proposed direct scroll offset /
    CALayer binding seam is not accepted as an immediate patch because it can
    race playback-follow offset against touch drag offset, hide visible-range
    subtitle text refresh issues, and regress frame/time widget sync. A
    Jammini/Seryn reality-check packet is active to narrow a smaller proof-first
    C102 slice using existing code paths and real analyzer fields.
  - C102 Jammini/Seryn reality check
    `docs/agent_communication/sentinel/handoffs/review_taption_c102_reality_check_20260628.md`
    confirms the direct `CALayer` movement path can desync SwiftUI hit-test
    bounds from the visible timeline. That path is deferred/rejected for C102.
    Visible-range subtitle lazy rendering remains a later candidate, but the
    first implementation slice is timeline playback-tick consumer coalescing:
    `playTimePublisher` may keep publishing source-frame truth while
    `TimelineViewportCanvas` and `SubtitleFrameTrackView` skip ticks that cannot
    move visible timeline geometry. Required proof should preserve display
    `120.0`, observer/source `30.0`, frame drops `0`, playback cache rebuilds
    `0`, render packet samples, frame/time widget sync, and add a compact
    coalescing counter such as `timeline_playback_tick_skip_count` and
    `timeline_playback_tick_dispatch_count`.
  - C102 Jammini/Hangyeol tick-coalescing audit
    `docs/agent_communication/sentinel/handoffs/review_taption_c102_tick_coalescing_audit_20260628.md`
    is modified-adopted for the owner points and proof gates. Do not hard-code a
    fixed `50ms` coalescing threshold as the final behavior; prefer
    same-pixel/same-visible-geometry buckets and force consume on seek, scrub,
    play-state, source FPS, total-frame, zoom, and discontinuity changes so
    frame/time widgets and lip-sync remain visually current.
  - C102 implementation lands that proof-first slice: `TimelinePlaybackRenderClock`
    skips playback anchor syncs inside the same visible-geometry bucket, logs the
    compact `timeline_playback_tick_coalescing_budget` once per second, and the
    analyzer adds `--require-timeline-playback-tick-coalescing`. Focused policy
    tests and analyzer tests pass. Connected-iPad dense proof:
    - `c102-source-sync-coalescing-snap-on`: dense paired SRT `48`, boundary
      crossings `70`, display `120.0`, observer/source `30.0`, frame drops `0`,
      playback cache rebuilds `0`, SwiftUI publish events `0`, source-sync
      skips `260`, total skip/dispatch `754` / `402`, CPU p95 `96.6`,
      analyzer `failures=[]`.
    - `c102-source-sync-coalescing-snap-off`: dense paired SRT `48`, boundary
      crossings `70`, display `120.0`, observer/source `30.0`, frame drops `0`,
      playback cache rebuilds `0`, SwiftUI publish events `0`, source-sync
      skips `262`, total skip/dispatch `777` / `385`, CPU p95 `94.0`,
      analyzer `failures=[]`.
    This is a partial CPU improvement/proof: snap-off is under the previous
    `94.9` target, while snap-on still fails it. Continue toward
    visible-range/render-node fan-out; do not move the next slice back to AV
    baseline or raw touch input.
  - C103 Jammini/Seryn follow-up
    `docs/agent_communication/sentinel/handoffs/review_taption_c103_visible_range_render_node_audit_20260628.md`
    is modified-adopted for the next owner direction. The next slice should
    narrow `SubtitleFrameTrackView` render-node filtering around
    `layout.visibleFrameRange` / `visibleTimeRange` with at least one
    viewport-width padding buffer so off-screen resize handles do not pop in.
    Required diagnostics should be compact, for example
    `is_c103_visible_range_filtering_active` and
    `visible_subtitle_render_node_count`, and connected-iPad proof must rerun
    dense snap on/off with the existing C102 coalescing gate plus CPU/frame-drop
    gates.
  - C100 STT/touch connected-iPad regression
    `c100-vad-stt2-touch-overlap` passed with `failures=[]`, display `120.0`,
    observer/source `30.0`, frame drops `0`, first preview p95
    `6.819916670792736ms`, touch move-to-visual p95 `8.281166665256023ms`, and
    STT/touch overlap max `31.0ms`. This validates the adjacent touch guard path
    but is not a dense playback CPU closeout.
  - `display_observer_decoupled=true` on C71 analyzer; post-commit analyzer
    keeps display `120.0` and observer/source `30.0` with strict
    `failures=[]`
  - `playback_sample_count=8`
  - `render_packet_sample_count=17`
  - `cpu_p95_percent=56.8` on post-evidence proof (`43.1` on C71)
  - `frame_drop_count=0`
  - `cache_rebuild_event_count=1`
  - `playback_cache_rebuild_event_count=0`
  - `swiftui_publish_event_count=0`

## Current Drag Skimming Proof

- source:
  - `docs/nle_engine/NLE_C72_DRAG_SKIMMING_X_TO_FRAME_CACHE_CHECKPOINT_20260627.md`
  - `docs/nle_engine/NLE_C73_DRAG_PREVIEW_EVIDENCE_COUNTER_CHECKPOINT_20260627.md`
  - `docs/nle_engine/NLE_C74_GLOBAL_CANVAS_OVERVIEW_DIAGNOSTIC_CHECKPOINT_20260627.md`
- result:
  - global canvas mini overview frame mapping is owned by
    `NLEDragSkimmingPolicy.globalCanvasOverviewFrame(...)`.
  - touch-widget pan frame mapping is owned by
    `NLEDragSkimmingPolicy.translatedFrame(...)` and cached
    `TimelineViewportLayout` reverse lookup.
  - drag preview and AVPlayer seek logs are separate.
  - drag preview evidence records document/autosave/undo/index/decode/cut
    analysis counts as `0`.

## Current Cut Boundary And Device Regression Proof

- source:
  - `docs/nle_engine/NLE_C75_CUT_BOUNDARY_BETA_REGRESSION_CHECKPOINT_20260627.md`
  - `docs/nle_engine/NLE_C76_LOW_RES_CUT_PRESCAN_CHECKPOINT_20260627.md`
  - `docs/nle_engine/NLE_C77_REAL_DEVICE_VISUAL_ROI_PROOF_CHECKPOINT_20260627.md`
  - `docs/nle_engine/NLE_C78_DIAGNOSTICS_FINAL_GATE_LOG_CHECKPOINT_20260627.md`
  - `docs/nle_engine/NLE_C79_AV1_REAL_DEVICE_ROUTE_PROOF_CHECKPOINT_20260627.md`
  - `docs/nle_engine/NLE_C80_AV1_CANCELLATION_CLEANUP_PROOF_CHECKPOINT_20260627.md`
  - `docs/nle_engine/NLE_C81_AV1_90S_SOAK_PROOF_CHECKPOINT_20260627.md`
  - `docs/nle_engine/NLE_C82_CODEC_ROUTE_TABLE_HARDENING_CHECKPOINT_20260627.md`
  - `docs/nle_engine/NLE_C83_SOFTWARE_CODEC_APPROVAL_PACKET_REFRESH_CHECKPOINT_20260627.md`
  - `docs/nle_engine/NLE_C84_VALIDATION_MATRIX_RUNNER_CHECKPOINT_20260627.md`
  - `docs/nle_engine/NLE_C85_VALIDATION_MATRIX_REAL_DEVICE_PROOF_CHECKPOINT_20260627.md`
  - post-commit visual refresh:
    `ios/Reports/BetaDeviceTest/20260627T-postcommit-visual-roi/beta-device-test-visual-roi-postcommit.jsonl`
  - `docs/validation_evidence/nle_real_device_visual_proof.json`
  - `docs/validation_evidence/software_codec_av1_real_device_route_proof.json`
  - `docs/validation_evidence/software_codec_av1_cancellation_cleanup_proof.json`
  - `docs/validation_evidence/software_codec_av1_90s_soak_proof.json`
  - `docs/validation_evidence/nle_validation_matrix_real_device_proof.json`
  - `ios/Reports/BetaDeviceTest/20260627T072500Z-device-regression-terminate/beta-device-test-device-regression.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T072500Z-device-regression-terminate/beta-device-test-analysis.json`
  - `ios/Reports/BetaDeviceTest/20260627T072500Z-device-regression-terminate/device-terminate-status.txt`
  - `ios/Reports/BetaDeviceTest/20260627T074500Z-basic-cut-prescan-final/beta-device-test-basic-cut-prescan.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T084900Z-visual-roi-terminate/beta-device-test-visual-roi.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T084900Z-visual-roi-terminate/beta-device-test-analysis.json`
  - `ios/Reports/BetaDeviceTest/20260627T084900Z-visual-roi-terminate/device-terminate-status.txt`
  - `ios/Reports/BetaDeviceTest/20260627T092000Z-diagnostics-final-gate/beta-device-test-diagnostics-final-gate.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T092000Z-diagnostics-final-gate/nle-device-timeline-analysis.txt`
  - `ios/Reports/BetaDeviceTest/20260627T092000Z-diagnostics-final-gate/device-terminate-status.txt`
  - `ios/Reports/BetaDeviceTest/20260627T093500Z-visual-roi-refresh/beta-device-test-visual-roi-refresh.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T093500Z-visual-roi-refresh/beta-device-test-analysis.json`
  - `ios/Reports/BetaDeviceTest/20260627T093500Z-visual-roi-refresh/device-terminate-status.txt`
  - `ios/Reports/BetaDeviceTest/20260627T102500Z-av1-route-real-device-postcommit/beta-device-test-av1-route.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T102500Z-av1-route-real-device-postcommit/beta-device-test-analysis.json`
  - `ios/Reports/BetaDeviceTest/20260627T102500Z-av1-route-real-device-postcommit/device-test-output/beta-device-test-av1-hevc-output.mp4`
  - `ios/Reports/BetaDeviceTest/20260627T102500Z-av1-route-real-device-postcommit/device-terminate-status.txt`
  - `ios/Reports/BetaDeviceTest/20260627T121000Z-av1-cancel-cleanup-real-device-postcommit/beta-device-test-av1-cancel-cleanup.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T121000Z-av1-cancel-cleanup-real-device-postcommit/beta-device-test-analysis.json`
  - `ios/Reports/BetaDeviceTest/20260627T121000Z-av1-cancel-cleanup-real-device-postcommit/device-test-output/beta-device-test-av1_cancel_cleanup_settled.png`
  - `ios/Reports/BetaDeviceTest/20260627T121000Z-av1-cancel-cleanup-real-device-postcommit/device-terminate-status.txt`
  - `ios/Reports/BetaDeviceTest/20260627T122500Z-av1-route-90s-soak-real-device/beta-device-test-av1-route-90s-soak.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T122500Z-av1-route-90s-soak-real-device/beta-device-test-analysis.json`
  - `ios/Reports/BetaDeviceTest/20260627T122500Z-av1-route-90s-soak-real-device/device-test-output/beta-device-test-av1-hevc-output.mp4`
  - `ios/Reports/BetaDeviceTest/20260627T122500Z-av1-route-90s-soak-real-device/device-terminate-status.txt`
  - `ios/Reports/WhisperProgressiveProof/20260627T070000Z-whisper-progressive-rerun/whisper-progressive-proof.jsonl`
- result:
  - project/sidecar confirmed and provisional cut-boundary metadata now maps
    into Taption import fields and candidate stores.
  - sidecar 없는 일반 영상은 import/open 직후 low-resolution background
    pre-scan으로 `cut_detected` 후보를 만든다.
  - latest connected-iPad proof scanned `48` samples, produced `14`
    `cut_detected` candidates, and kept `drag_time_analysis_count=0`.
  - connected-iPad `device_regression` completed with assertion failures `0`,
    workflow failures `0`, visual snapshots `9`, and post-test app termination
    `status=terminated`.
  - connected-iPad visual ROI proof passed all required scenarios:
    `segment_fill_border`, `playhead_tail`, `resize_dashed_preview`,
    `move_guide`, `arrow_diamond_handles`, and `keyboard_focus_edit_mode`.
    The evidence manifest was refreshed after the post-commit menu/project/STT
    workflow batch against `20260627T-postcommit-visual-roi`.
  - diagnostics final-gate proof now copies app automation logs into the beta
    report, includes matching `automation_session_id` in beta proof records, and
    passes NLE analyzer with `failures=[]`.
  - connected-iPad AV1 route proof converts the 30s AV1 long fixture to HEVC
    `hvc1`, loads the output into the editor/player, records fallback retry
    events, and terminates the app after the test.
  - connected-iPad AV1 cancellation cleanup proof cancels after transcode start,
    clears prompt/task/service/progress state, leaves no new temp outputs, avoids
    false `CancellationError` automation records, and terminates the app after
    the test.
  - connected-iPad AV1 90-second soak proof converts a 90.0065s AV1/Opus
    fixture to HEVC `hvc1`, preserves `1350` frames, records `7` VLC progress
    events, keeps thermal start/end `nominal`, and terminates the app after the
    test.
  - first-release codec routing now goes through an explicit route definition
    table; the current registered route is `av1_to_hevc` for MP4/MOV outputs.
  - software-codec approval packet generation now omits already-passed
    real-device proof from owner action requests; C88 later applies the owner
    approvals and closes the release gate.
  - NLE validation coverage is now machine-readable through
    `audit_nle_validation_matrix.py` and runnable through
    `run_nle_validation_matrix.sh`.
  - connected-iPad validation matrix passed all required device plans:
    basic features, editor workflow, speech fixture, NLE playback analyzer, AV1
    route, and AV1 cancel cleanup.
  - real Whisper progressive proof completed with status `ok`, subtitle count
    `60`, and snapshot count `7`.

## Non-Negotiables

- 01.00.15의 자막 세그먼트 fill/border, 빨간 점선, 이동 guide, arrow,
  diamond, boundary resize, whole-segment move, keyboard/focus 흐름을 바꾸지
  않는다.
- 120Hz 체감 문제를 60Hz/30Hz cap으로 숨기지 않는다.
- 드래그 중 document mutation, index rebuild, static timeline cache rebuild,
  전체 SwiftUI publish가 발생하면 실패로 본다.
- 실기기 proof 없이 simulator/build/doc 결과를 완료로 말하지 않는다.
- software codec / AV1 release gate는 license, binary size, App Store risk,
  real-device thermal/performance proof가 닫히기 전까지 release-ready가
  아니다.

## Migration Context

남은 NLE 최적화/구현 action item의 live source는
`docs/planning_queue/ACTION_ITEMS.md`의 `P0. NLE Migration Remaining Work`다. 이 섹션은
실행 큐가 아니라 완료 증거와 설계 컨텍스트만 유지한다.

- cut-boundary candidate pipeline:
  - project/sidecar confirmed and provisional cut metadata는 import 단계에서
    frame-sorted immutable candidate store로 들어간다.
  - sidecar 없는 일반 영상은 import/open 직후 background low-resolution
    pre-scan으로 `cut_detected` 후보만 만든다.
  - iOS drag-time path에서는 PySceneDetect/OpenCV-style analysis를 금지하고,
    drag 중에는 binary search로 nearest candidate만 조회한다.
  - 증거: C75/C76/C77/C78.
- diagnostics and proof:
  - beta device proof log records include `automation_session_id`.
  - beta real-device reports copy `automation-latest.jsonl` and
    `automation-input.jsonl` beside the proof log.
  - render packet sample, frame-drop counter, codec route, cache rebuild, and
    SwiftUI publish evidence are analyzer-readable in the same report.
  - 증거: C78.
- AV1 / software codec lane:
  - 현재 editor path는 AV1 original direct playback이 아니라 AV1 감지 후 HEVC
    compatibility output을 만들어 native AVPlayer path로 로드한다.
  - 30s route, cancellation cleanup, 90s soak, route table, validation matrix,
    binary-size observation, owner decision, release gate approval까지 C79-C88로
    닫혔다.
  - software codec / AV1 release gate는 release candidate artifact나 dependency
    set이 바뀌기 전까지 추가 action item이 없다.

## Verification

- 문서/정적:
  - `git diff --check`
  - `cd ios && Scripts/validate_version.sh`
- focused tests:
  - `NLEDragSkimmingPolicyTests`
  - `TimelineViewportLayoutTests`
  - `TimelineScrubSeekCoalescerTests`
  - `ContentViewModelTests+Boundary`
  - `SubtitleFrameTrackGestureManagerTests`
- proof runners:
  - `cd ios && Scripts/run_nle_goal_protocol_non_device_rehearsal.sh <run-id>`
  - `cd ios && Scripts/collect_device_automation_log.sh`
  - `python3 ios/Scripts/audit_nle_goal_completion.py --repo-root .`

## Research Notes

- Apple Final Cut Pro skimming is treated as pointer-position preview/scrub, not
  as a reason to drive AVPlayer callbacks at display refresh.
- PySceneDetect-style content detection maps well to HSV/luma/edge deltas for
  offline/background cut candidates.
- OpenCV histogram comparison and dense optical flow are reference algorithms;
  optical flow is too heavy for iPad drag-time use and belongs only in offline
  analysis or desktop-side validation.
