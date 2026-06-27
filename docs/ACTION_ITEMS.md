# ACTION_ITEMS.md

## 운영 규칙

- 이 파일은 현재 live queue만 유지한다.
- UI / UX는 owner가 명시한 수정사항 외에는 변경하지 않는다.
- broad simulator / 전체 기능 테스트는 owner가 직접 요청할 때만 수행한다.
- 평소 검증은 수정한 부분과 직접 영향 가능성이 있는 owner 범위로 제한한다.
- 완전 NLE 전환 실행은 `docs/NLE/NLE_GOAL_PROTOCOL.md`와
  `docs/NLE/NLE_EXECUTION_PROTOCOL.md`를 따른다.

## Current Truth

- canonical branch: `main`
- project: `ios/taption.xcodeproj`
- scheme: `Taption`
- bundle id: `com.taption.app`
- release baseline: `v01.00.15` UI/UX contract
- latest TestFlight result: `01.00.18 (74)`, `VALID` / `INTERNAL_ONLY`,
  delivery UUID `11e1256d-8626-4b49-9ba6-8f31fff38e65`
- latest real-device runtime proof: post-evidence app-container playback
  workload with `failures=[]`
  - CPU p95 `56.8`, display `120Hz`, observer `30fps`, frame drops `0`
  - total cache rebuild `1`, playback cache rebuild `0`, SwiftUI
    high-frequency publish `0`
  - proof:
    `ios/Reports/BetaDeviceTest/20260627T-postevidence-nle-playback/nle-device-timeline-analysis.txt`
- latest drag-skimming proof: C74 completes the shared X-to-frame/naming
  cleanup for global canvas, touch widget, and subtitle movement paths.
- latest beta device regression proof: C75 connected-iPad `device_regression`
  completed with assertion failures `0`, workflow failures `0`, visual
  snapshots `9`, and post-test app termination `status=terminated`.
  - proof:
    `ios/Reports/BetaDeviceTest/20260627T072500Z-device-regression-terminate/beta-device-test-device-regression.jsonl`
  - termination:
    `ios/Reports/BetaDeviceTest/20260627T072500Z-device-regression-terminate/device-terminate-status.txt`
- latest cut-detected pre-scan proof: C76 connected-iPad `basic_features`
  completed with background cut detection `status=ok`, sample count `48`,
  `cut_detected_candidate_count=14`, and `drag_time_analysis_count=0`.
  - proof:
    `ios/Reports/BetaDeviceTest/20260627T074500Z-basic-cut-prescan-final/beta-device-test-basic-cut-prescan.jsonl`
- latest real-device visual ROI proof: post-commit connected-iPad
  `device_regression` completed after menu/project/STT workflow changes with
  assertion failures `0`, workflow failures `0`, visual snapshots `10`, and
  post-test app termination `status=terminated`; all required visual proof
  scenarios passed the evidence audit.
  - evidence:
    `docs/evidence/nle_real_device_visual_proof.json`
  - proof:
    `ios/Reports/BetaDeviceTest/20260627T-postcommit-visual-roi/beta-device-test-visual-roi-postcommit.jsonl`
  - termination:
    `ios/Reports/BetaDeviceTest/20260627T-postcommit-visual-roi/device-terminate-status.txt`
- latest diagnostics final-gate proof: C78 connected-iPad `nle_playback`
  copied automation `latest`/`input` logs into the beta report, included
  matching `automation_session_id` in beta proof records, and passed the strict
  NLE analyzer with `failures=[]`.
  - proof:
    `ios/Reports/BetaDeviceTest/20260627T092000Z-diagnostics-final-gate/beta-device-test-diagnostics-final-gate.jsonl`
  - analysis:
    `ios/Reports/BetaDeviceTest/20260627T092000Z-diagnostics-final-gate/nle-device-timeline-analysis.txt`
- latest AV1 route proof: C79 connected-iPad `av1_route` converted the 30s AV1
  fixture to HEVC `hvc1`, loaded the output into the editor/player, observed
  fallback retry events, kept thermal start/end `nominal`, and terminated the
  app after the test.
  - evidence:
    `docs/evidence/software_codec_av1_real_device_route_proof.json`
  - proof:
    `ios/Reports/BetaDeviceTest/20260627T102500Z-av1-route-real-device-postcommit/beta-device-test-av1-route.jsonl`
- latest AV1 cancellation proof: C80 connected-iPad `av1_cancel_cleanup`
  cancelled after transcode start, cleared prompt/task/service/progress state,
  left zero new temp outputs, avoided current-session cancellation error logs,
  and terminated the app after the test.
  - evidence:
    `docs/evidence/software_codec_av1_cancellation_cleanup_proof.json`
  - proof:
    `ios/Reports/BetaDeviceTest/20260627T121000Z-av1-cancel-cleanup-real-device-postcommit/beta-device-test-av1-cancel-cleanup.jsonl`
- latest AV1 soak proof: C81 connected-iPad `av1_route` converted a
  90.0065-second AV1/Opus fixture to HEVC `hvc1`, preserved `1350` frames,
  recorded `7` VLC progress events, kept thermal start/end `nominal`, and
  terminated the app after the test.
  - evidence:
    `docs/evidence/software_codec_av1_90s_soak_proof.json`
  - proof:
    `ios/Reports/BetaDeviceTest/20260627T122500Z-av1-route-90s-soak-real-device/beta-device-test-av1-route-90s-soak.jsonl`
- latest codec route table proof: C82 registers the first-release
  `av1_to_hevc` route through `MediaCodecRoutePlanner.firstReleaseRouteDefinitions`
  and proves MP4/MOV support with focused route-owner tests.
  - proof:
    `docs/NLE/NLE_C82_CODEC_ROUTE_TABLE_HARDENING_CHECKPOINT_20260627.md`
- latest software-codec approval packet proof: C83 refreshes the local approval
  packet so owner actions only list the remaining approvals; real-device AV1
  proof is passed and no longer requested again.
  - proof:
    `docs/NLE/NLE_C83_SOFTWARE_CODEC_APPROVAL_PACKET_REFRESH_CHECKPOINT_20260627.md`
- latest NLE validation matrix proof: C84 adds a machine-readable coverage
  audit plus host-level matrix runner for NLE structure, basic features, UI
  proof, performance trace, Whisper, and AV1 validation coverage.
  - proof:
    `docs/NLE/NLE_C84_VALIDATION_MATRIX_RUNNER_CHECKPOINT_20260627.md`
- latest NLE validation matrix real-device proof: C85 connected-iPad matrix
  passed all required feature/UI/performance/Whisper/AV1 device plans with
  post-test termination for each plan.
  - evidence:
    `docs/evidence/nle_validation_matrix_real_device_proof.json`
  - proof:
    `docs/NLE/NLE_C85_VALIDATION_MATRIX_REAL_DEVICE_PROOF_CHECKPOINT_20260627.md`
- latest release binary-size observation: C86 refreshes the software-codec
  binary-size evidence against the current `01.00.18 (74)` archive/export.
  The artifact now matches the current project version, but owner binary-size
  approval remains open.
  - evidence:
    `docs/evidence/release_binary_size_observations.json`
  - proof:
    `docs/NLE/NLE_C86_RELEASE_BINARY_SIZE_REFRESH_CHECKPOINT_20260627.md`
- latest software-codec owner decision packet: C87 records the remaining
  owner decisions for license notice, binary-size review, App Store review-risk,
  and release-ready intent without granting approval.
  - proof:
    `docs/NLE/NLE_C87_SOFTWARE_CODEC_OWNER_DECISION_PACKET_20260627.md`
- latest software-codec release gate approval: C88 applies owner approval for
  license notice, binary-size review, App Store review-risk, and release-ready
  intent. The structured release gate now audits as `pass` with
  `release_ready=true`.
  - evidence:
    `docs/evidence/software_codec_release_gate.json`
  - proof:
    `docs/NLE/NLE_C88_SOFTWARE_CODEC_RELEASE_GATE_APPROVAL_20260627.md`
- latest Whisper implementation proof: C09 closes post-v1 correction contract
  with beta-only manual SRT AI review bundles, checksum/timecode/count guarded
  text-only import validation, and hidden/deferred external AI provider
  surfaces.
  - evidence:
    `docs/evidence/whisper_post_v1_correction_proof.json`
  - proof:
    `docs/WHISPER_C09_POST_V1_CORRECTION_CHECKPOINT_20260627.md`
- latest Whisper progressive real-device proof: connected-iPad HeyDealer first
  `180s` run completed with `status=ok`, subtitle count `65`, snapshot count
  `1`, elapsed `47.16s`, first stable latency `46.78s`, and post-test app
  termination `status=terminated`.
  - proof:
    `ios/Reports/WhisperProgressiveProof/20260627T-final-whisper-progressive/whisper-progressive-proof-20260627T-final-whisper-progressive.jsonl`
  - termination:
    `ios/Reports/WhisperProgressiveProof/20260627T-final-whisper-progressive/device-terminate-status.txt`
- latest STT menu action proof: connected-iPad `stt_menu_actions` beta plan
  completed with assertion failures `0`, workflow failures `0`, visual
  snapshots `1`, and post-test app termination `status=terminated`.
  - covered:
    three-model select/download-progress/cancel/delete, video-required guard,
    Recognition start/stop, generated subtitle fluorescent-cyan style proof
  - proof:
    `ios/Reports/BetaDeviceTest/20260627T-stt-menu-actions-r2/beta-device-test.jsonl`
  - screenshot:
    `ios/Reports/BetaDeviceTest/20260627T-stt-menu-actions-r2/device-test-output/beta-device-test-stt_menu_generated_subtitle_cyan.png`
  - termination:
    `ios/Reports/BetaDeviceTest/20260627T-stt-menu-actions-r2/device-terminate-status.txt`

## P0. NLE Migration Remaining Work

- source policy:
  - active NLE plan/proof context: `docs/NLE/optimize.md`
  - NLE 최적화 및 구현 중 남은 live action item은 이 섹션으로 통합한다.
  - `docs/NLE/optimize.md`에는 완료 증거와 설계 컨텍스트만 유지하고,
    새 실행 항목은 여기에서 추적한다.

- `cut-boundary candidates`
  - goal: stitched video cut boundary에 subtitle boundary resize가 정확히 snap.
  - policy:
    - sidecar/project metadata -> `cut_exact`
    - low-resolution background pre-scan -> `cut_detected`
    - drag 중 PySceneDetect/OpenCV-style analysis 금지, 후보 binary search만 허용
  - next:
    1. visual/performance proof에서 snap jump가 보이면 drag-session candidate
       snapshot lock 적용
    2. playback 중 scan CPU/GPU 경합이 보이면 playback-aware defer scheduler
       적용
  - done:
    - C75 maps desktop/project confirmed and provisional cut-boundary metadata
      into Taption import fields.
    - C75 merges clip-derived exact boundaries with sidecar/project
      `cut_exact` / provisional `cut_detected` candidates.
    - C76 adds plain-video low-resolution background pre-scan and maps detected
      cuts into the same immutable candidate store.
    - C76 logs start / completed / stale / cancelled scan lifecycle events and
      proves `drag_time_analysis_count=0` on connected iPad.
    - C77/C78 refresh proves connected-iPad visual ROI parity for resize, move,
      handles, playhead tail, segment chrome, keyboard/focus edit mode, and
      post-test termination.
  - owner focus:
    - `ios/Taption/UX/Release/SubtitleBoundarySnapping.swift`
    - `ios/Taption/UX/Release/SubtitleBoundaryAdjustment+Common.swift`
    - `ios/Taption/UI/Release/ContentViewModel+Import.swift`
    - `ios/Taption/Core/Release/Media/VideoCutBoundaryBackgroundDetector.swift`
    - `ios/Taption/Core/Files/*`
    - `/Users/u_mo_c/Downloads/ai_subtitle_studio/core/roughcut/*`

- `runtime optimization / validation guard`
  - goal: NLE owner 변경이 120Hz visual cadence, AVPlayer observer-source
    decoupling, render-packet evidence, cache rebuild budget, SwiftUI publish
    budget을 깨지 않게 유지.
  - next:
    1. playback / playhead / global canvas / subtitle segment regression이
       보고되면 최신 beta-device `automation-latest` / `automation-input`
       로그와 strict NLE analyzer 결과를 먼저 수집한다.
    2. NLE owner를 건드리는 변경은 validation matrix coverage
       basic features / editor workflow / UI visual proof / performance trace /
       Whisper STT / AV1 route를 유지한다.
  - done:
    - C71 proves post-evidence app-container playback with display `120Hz`,
      observer/source `30fps`, frame drops `0`, cache rebuild `1`, playback
      cache rebuild `0`, SwiftUI high-frequency publish `0`.
    - C78 copies beta automation logs into the device report and passes the
      strict NLE analyzer with `failures=[]`.
    - C84/C85 make NLE validation matrix coverage machine-readable and prove
      the required connected-iPad plans with post-test termination.

- `AV1 / software codec release gate`
  - goal: AV1 -> HEVC compatibility route를 실기기에서 검증하고 future codec
    route 확장 구조 유지.
  - 현재 AV1 release path는 direct original-AV1 editor playback이 아니라
    AV1 detection -> HEVC compatibility transcode -> native AVPlayer editing이다.
  - next:
    1. no software-codec release gate action remains after C88 unless the
       release candidate artifact or dependency set changes.
  - done:
    - C79 proves connected-iPad AV1 detection -> H.265 compatibility conversion
      -> HEVC artifact -> native editor/player load for the 30s AV1 fixture.
    - C80 proves connected-iPad AV1 transcode-start cancellation cleanup for the
      30s AV1 fixture, including stale proof-log guard and post-test
      termination.
    - C81 proves connected-iPad AV1 90-second route soak with nominal thermal
      start/end, VLC progress, HEVC artifact, and post-test termination.
    - C82 hardens future codec route extensibility with
      `MediaCodecRoutePlanner.firstReleaseRouteDefinitions` and focused tests.
    - C83 refreshes the software-codec approval packet generator so passed
      real-device proof is not repeated as a required owner action.
    - C84 adds `audit_nle_validation_matrix.py` and
      `run_nle_validation_matrix.sh` so implemented NLE feature validation
      coverage is checked as one matrix before full runtime execution.
    - C85 proves the matrix on a connected iPad: basic features, editor
      workflow, speech fixture, NLE playback analyzer, AV1 route, and AV1
      cancel cleanup all passed.
    - C86 refreshes binary-size evidence against the current `01.00.18 (74)`
      archive/export and confirms the selected artifact matches the current
      project version.
    - C87 records the owner decision packet for license notice, binary-size
      review, App Store review-risk, and release-ready intent.
    - C88 applies owner approval and proves
      `audit_software_codec_release_gate.py --require-release-ready` passes.

## P0. Release Ship Blockers

- `monetization proof`
  - same Apple account iPad purchase / restore proof
  - free banner / paid hidden-banner physical evidence
  - no-fill / review-pending / code-path issue separation

- `release closeout`
  - App Store metadata / screenshots / privacy / monetization evidence final pass
  - WebRTC/libfvad BSD/PATENTS notice surface check
  - next release requires build number bump and `Scripts/validate_version.sh`

## P1. Release-Adjacent Backlog

- `subtitle video export includes source audio`
  - 자막 출력 진행 중 자막영상을 만들 때 원본 비디오의 음성 트랙을 함께 포함한다.
  - export path별 오디오 트랙 유지 여부, 무음/무오디오 소스 fallback, 싱크 drift, 파일 크기/코덱 로그를 자동 테스트와 실기기 로그로 검증한다.

- `beta basic_features cut-boundary sampling truth`
  - simulator `basic_features`에서 `background_cut_detection`이 `sample_count=0` / `empty_no_detected_cuts`로 실패하는 경로를 분리한다.
  - final status가 실패 assertion을 숨기지 않도록 유지하고, `AVAssetImageGenerator` 실패 원인/샘플 실패 카운트/환경 차이를 로그로 남긴다.
  - proof: `ios/Reports/BetaDeviceTest/20260627T134529Z-sim-video-info-strict/beta-device-test.jsonl`

- `first-release feature gating / internal-vs-release surface`
  - hidden/disabled/upsell surface proof
  - Help/App Store/popup wording conflict check
  - Internal settings vs release surface check

- `edit-mode stabilization watchlist`
  - analyze latest iPad automation/input logs when owner reports regression
  - split keyboard hide, overwrite popup, playback hitch by owner path
  - never treat build/install success as behavior proof

## P2. Post-Release Roadmap

- `iPad portrait refinement and iPhone support`
  - shared frame assembly
  - bottom safe-area / keyboard flow proof
  - iPhone portrait reuse

- `on-device Whisper / WhisperKit auto-caption`
  - compare WhisperKit, whisper.cpp, Apple SpeechAnalyzer/SFSpeechRecognizer
  - define model size policy by device class
  - checksum / rollback / partial-download repair policy
  - Review Notes: downloaded model is local ML resource, not executable code

- `RNNoise audio noise reduction`
  - license check
  - bridge/wrapper design
  - AVAssetReader/Writer proof
  - release/premium surface decision
