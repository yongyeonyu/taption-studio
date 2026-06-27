# Taption NLE Migration Plan

이 파일은 `implementation_plan.md`와 기존 `optimize.md`를 통합한 active
NLE 마이그레이션 계획이다. 여기에는 지금 남은 일만 둔다.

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
통과했다. 증거 source는 C71 checkpoint다.

- source:
  - `docs/NLE_C71_RUNTIME_HOT_PATH_FINAL_GATE_CHECKPOINT_20260627.md`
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
  - `docs/NLE_C72_DRAG_SKIMMING_X_TO_FRAME_CACHE_CHECKPOINT_20260627.md`
  - `docs/NLE_C73_DRAG_PREVIEW_EVIDENCE_COUNTER_CHECKPOINT_20260627.md`
  - `docs/NLE_C74_GLOBAL_CANVAS_OVERVIEW_DIAGNOSTIC_CHECKPOINT_20260627.md`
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
  - `docs/NLE_C75_CUT_BOUNDARY_BETA_REGRESSION_CHECKPOINT_20260627.md`
  - `docs/NLE_C76_LOW_RES_CUT_PRESCAN_CHECKPOINT_20260627.md`
  - `docs/NLE_C77_REAL_DEVICE_VISUAL_ROI_PROOF_CHECKPOINT_20260627.md`
  - `docs/NLE_C78_DIAGNOSTICS_FINAL_GATE_LOG_CHECKPOINT_20260627.md`
  - `docs/NLE_C79_AV1_REAL_DEVICE_ROUTE_PROOF_CHECKPOINT_20260627.md`
  - `docs/NLE_C80_AV1_CANCELLATION_CLEANUP_PROOF_CHECKPOINT_20260627.md`
  - `docs/NLE_C81_AV1_90S_SOAK_PROOF_CHECKPOINT_20260627.md`
  - `docs/NLE_C82_CODEC_ROUTE_TABLE_HARDENING_CHECKPOINT_20260627.md`
  - `docs/NLE_C83_SOFTWARE_CODEC_APPROVAL_PACKET_REFRESH_CHECKPOINT_20260627.md`
  - `docs/NLE_C84_VALIDATION_MATRIX_RUNNER_CHECKPOINT_20260627.md`
  - `docs/NLE_C85_VALIDATION_MATRIX_REAL_DEVICE_PROOF_CHECKPOINT_20260627.md`
  - post-commit visual refresh:
    `ios/Reports/BetaDeviceTest/20260627T-postcommit-visual-roi/beta-device-test-visual-roi-postcommit.jsonl`
  - `docs/evidence/nle_real_device_visual_proof.json`
  - `docs/evidence/software_codec_av1_real_device_route_proof.json`
  - `docs/evidence/software_codec_av1_cancellation_cleanup_proof.json`
  - `docs/evidence/software_codec_av1_90s_soak_proof.json`
  - `docs/evidence/nle_validation_matrix_real_device_proof.json`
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
    real-device proof from owner action requests while keeping legal, binary,
    App Store, and release-ready approvals open.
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

## Remaining Migration

### 1. Cut Boundary Candidate Pipeline

- completed:
  - source project / render sidecar / stitched cut metadata의 exact boundary를
    `cut_exact` 후보로 가져오는 project metadata bridge.
  - provisional project cut metadata를 `cut_detected` 후보로 가져오는 import
    bridge.
  - clip-derived exact boundaries와 project metadata boundaries를 frame-sorted
    candidate store로 merge.
  - sidecar 없는 일반 영상은 import/open 직후 background low-resolution
    pre-scan으로 `cut_detected` 후보만 만든다.
  - background scan start / completed / stale / cancelled 로그.
  - connected-iPad proof에서 drag 중 decode/analysis 0회 확인.
  - connected-iPad visual ROI proof로 boundary resize, move, handles,
    playhead tail, segment chrome, keyboard/focus edit mode parity 확인.
    C78 diagnostics logging 이후 같은 실기기 visual proof를 재촬영했다.
- next:
  - snap jump가 보이면 drag-session candidate snapshot lock 적용.
  - playback 중 hitch가 보이면 playback-aware scan defer scheduler 적용.
- 탐지 feature:
  - HSV/luma histogram delta
  - edge delta
  - abrupt color/brightness distance
  - optical-flow는 iOS drag-time path에서 금지하고 desktop/offline 후보
    비교용으로만 둔다.
- 저장:
  - frame-sorted immutable candidate array
  - kind: `cut_exact`, `cut_detected`
  - priority: `cut_exact > subtitle/playhead > cut_detected > vad`
  - drag 중에는 binary search로 nearest candidate만 조회한다.
- proof:
  - import/pre-scan이 background에서 끝났는지 로그로 증명 완료: C76
  - drag 중 decode/analysis가 0회인지 로그로 증명 완료: C76
  - boundary resize 빨간 점선과 move guide가 01.00.15처럼 보이는지 실기기
    screenshot/analysis로 증명 완료: C77

### 2. Diagnostics And Proof

- completed:
  - beta device proof log records include `automation_session_id`.
  - beta real-device reports copy `automation-latest.jsonl` and
    `automation-input.jsonl` beside the proof log.
  - `run_beta_device_test.sh` can run `analyze_device_timeline_log.py` against
    the copied automation logs with `ANALYZE_NLE_TIMELINE_LOG=1`.
  - render packet sample, frame-drop counter, codec route, cache rebuild, and
    SwiftUI publish evidence are analyzer-readable in the same report.
  - C78 connected-iPad final-gate analyzer passed with `failures=[]`.
- next:
  - no diagnostics action remains unless future NLE changes touch the final-gate
    log path.

### 3. AV1 / Software Codec Lane

- 현재 editor path는 AV1 original direct playback이 아니라 AV1 감지 후 HEVC
  compatibility output을 만들어 native AVPlayer path로 로드한다.
- completed:
  - representative 30s AV1 real-device route proof:
    `20260627T102500Z-av1-route-real-device-postcommit`
  - connected-iPad route proof covers AV1 prompt, fallback retry events,
    `vlc_frame_stream` completion, HEVC `hvc1` artifact, editor/player load,
    nominal thermal start/end, and post-test app termination.
  - cancellation cleanup proof:
    `20260627T121000Z-av1-cancel-cleanup-real-device-postcommit`
  - connected-iPad cancel proof covers transcode-start cancellation, output path
    absence after cancel, zero new temp files, no editor output load,
    current-session automation error count `0`, and post-test app termination.
  - longer thermal/performance soak:
    `20260627T122500Z-av1-route-90s-soak-real-device`
  - connected-iPad 90s soak proof covers AV1/Opus input, HEVC `hvc1` output,
    `1350` frame parity, `vlc_frame_stream` progress records, current-session
    automation error count `0`, nominal thermal start/end, and post-test app
    termination.
  - future codec route table hardening:
    `docs/NLE_C82_CODEC_ROUTE_TABLE_HARDENING_CHECKPOINT_20260627.md`
  - `MediaCodecRoutePlanner.firstReleaseRouteDefinitions` registers the current
    `av1_to_hevc` route for MP4/MOV outputs and keeps unsupported codecs on an
    explicit no-registered-route path.
  - approval packet refresh:
    `docs/NLE_C83_SOFTWARE_CODEC_APPROVAL_PACKET_REFRESH_CHECKPOINT_20260627.md`
  - `docs/evidence/software_codec_release_approval_packet.json` can be
    regenerated locally as an ignored review packet; after C88 it reports no
    decision-needed fields.
  - validation matrix runner:
    `docs/NLE_C84_VALIDATION_MATRIX_RUNNER_CHECKPOINT_20260627.md`
  - `audit_nle_validation_matrix.py --require-covered` checks NLE owner seams,
    basic feature beta-device assertions, subtitle edit workflow, UI visual
    proof, performance trace, Whisper STT, AV1 route, and full runner coverage
    as one machine-readable matrix.
  - connected-iPad validation matrix proof:
    `docs/NLE_C85_VALIDATION_MATRIX_REAL_DEVICE_PROOF_CHECKPOINT_20260627.md`
  - C85 matrix status `passed`, required failures `0`, all `6 / 6` device plans
    passed, and each plan terminated the app after test.
  - release binary-size observation refresh:
    `docs/NLE_C86_RELEASE_BINARY_SIZE_REFRESH_CHECKPOINT_20260627.md`
  - `docs/evidence/release_binary_size_observations.json` now points at the
    current `01.00.18 (74)` archive/export: IPA `24.7MB`, archive `83.0MB`,
    app bundle `42.7MB`, and `selected_artifact_matches_current_project_version=true`.
  - owner decision packet:
    `docs/NLE_C87_SOFTWARE_CODEC_OWNER_DECISION_PACKET_20260627.md`
  - C87 records the exact owner approvals needed without granting release
    readiness.
  - owner approval:
    `docs/NLE_C88_SOFTWARE_CODEC_RELEASE_GATE_APPROVAL_20260627.md`
  - C88 applies owner approval for license notice, binary-size review,
    App Store review-risk, and release-ready intent. The gate now audits as
    `pass` with `release_ready=true`.
- 남은 일:
  - no software codec / AV1 release gate action remains unless the release
    candidate artifact or dependency set changes.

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
