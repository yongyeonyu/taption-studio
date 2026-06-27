# ACTION_ITEMS.md

## 운영 규칙

- 이 파일은 현재 live queue만 유지한다.
- UI / UX는 owner가 명시한 수정사항 외에는 변경하지 않는다.
- broad simulator / 전체 기능 테스트는 owner가 직접 요청할 때만 수행한다.
- 평소 검증은 수정한 부분과 직접 영향 가능성이 있는 owner 범위로 제한한다.
- 완전 NLE 전환 실행은 `docs/NLE_GOAL_PROTOCOL.md`와
  `docs/NLE_EXECUTION_PROTOCOL.md`를 따른다.

## Current Truth

- canonical branch: `main`
- project: `ios/taption.xcodeproj`
- scheme: `Taption`
- bundle id: `com.taption.app`
- release baseline: `v01.00.15` UI/UX contract
- latest TestFlight result: `01.00.18 (74)`, `VALID` / `INTERNAL_ONLY`,
  delivery UUID `11e1256d-8626-4b49-9ba6-8f31fff38e65`
- latest real-device negative proof: app-container log,
  `status=analysis_failed`

## P0. NLE Migration Remaining Work

- `real-device runtime hot path`
  - goal: 120Hz visual cadence 유지, CPU p95 `<=65`, playback cache rebuild `0`.
  - current failing facts: C68 beta remote device test runner now produces a
    real playback workload from app-container `Documents/test`; playback samples,
    render packet samples, codec route, frame-drop, SwiftUI publish counter, and
    playback-cache evidence are present. Strict gate still fails because CPU p95
    is `66.8` against the `<=65` target.
  - current HEAD refresh: `01.00.18 (74)` launch anchor now has
    `automation_session_id`; input-session mismatch is fixed in the analyzer.
    Launch-only cache rebuild improved from `5` to `1`. C68 proves the beta-only
    remote test execution path, but final runtime proof remains negative until
    CPU p95 closes at or below `65`.
  - next:
    1. CPU p95 `66.8 -> <=65` 원인 분리
    2. `ios/Scripts/run_beta_device_test.sh` 기준 실기기 app-container
       playback workload log로 final analyzer 재실행
    3. strict analyzer failure 0개일 때 NLE runtime gate closeout
  - owner focus:
    - `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
    - `ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift`
    - `ios/Taption/UX/Release/PlaybackRefreshClock.swift`
    - `ios/Taption/UI/Release/TimelineViewportCanvas.swift`
    - `ios/Scripts/analyze_device_timeline_log.py`

- `Final Cut Pro-style drag skimming`
  - goal: global canvas drag, widget drag, subtitle segment drag를 포인터-프레임
    즉시 매핑 방식으로 처리하고, drag-time decode/analysis/document commit을
    없앤다.
  - current applied seam:
    - global canvas drag now routes through VAD-bypass scrub policy.
    - widget playhead drag already bypasses VAD snapping.
    - subtitle segment movement removes VAD speech ranges from movement snap
      candidates.
  - next:
    1. X-to-frame cache lookup을 global canvas / widget drag hot path에 직접 연결
    2. drag preview state와 AVPlayer seek coalescing 로그 분리
    3. drag 중 document mutation/autosave/undo/index rebuild 0회 증명
  - owner focus:
    - `ios/Taption/UX/Release/NLEDragSkimmingPolicy.swift`
    - `ios/Taption/UI/Release/NormalMode/EditorCanvasView+NormalTimelineNavigation.swift`
    - `ios/Taption/UI/Release/TimelineTrackpadView.swift`
    - `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
    - `ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift`

- `cut-boundary candidates`
  - goal: stitched video cut boundary에 subtitle boundary resize가 정확히 snap.
  - policy:
    - sidecar/project metadata -> `cut_exact`
    - low-resolution background pre-scan -> `cut_detected`
    - drag 중 PySceneDetect/OpenCV-style analysis 금지, 후보 binary search만 허용
  - next:
    1. desktop roughcut sidecar의 stitched cut boundary payload 정리
    2. Taption project/import model에 cut candidate store 추가
    3. `SubtitleBoundarySnapCandidate` priority에 `cut_exact` / `cut_detected`
       추가
    4. low-resolution background pre-scan prototype 작성
    5. drag 중 decode/analysis 0회 proof
  - owner focus:
    - `ios/Taption/UX/Release/SubtitleBoundarySnapping.swift`
    - `ios/Taption/UX/Release/SubtitleBoundaryAdjustment+Common.swift`
    - `ios/Taption/UI/Release/ContentViewModel+Import.swift`
    - `ios/Taption/Core/Files/*`
    - `/Users/u_mo_c/Downloads/ai_subtitle_studio/core/roughcut/*`

- `real-device visual proof`
  - goal: segment fill/border, playhead tail, resize dashes, move guide,
    arrow/diamond handles, keyboard/focus edit mode가 01.00.15와 동일함을 증명.
  - next:
    1. connected iPad screenshot/video capture
    2. ROI analyzer 결과를 `docs/evidence/nle_real_device_visual_proof.json`에
       연결
    3. `audit_nle_real_device_visual_proof.py --require-pass` 통과

- `AV1 / software codec release gate`
  - goal: AV1 -> HEVC compatibility route를 실기기에서 검증하고 future codec
    route 확장 구조 유지.
  - 현재 AV1 release path는 direct original-AV1 editor playback이 아니라
    AV1 detection -> HEVC compatibility transcode -> native AVPlayer editing이다.
  - next:
    1. representative long-media AV1 real-device route proof
    2. thermal/performance/cancellation/retry proof
    3. license notice / binary size / App Store review-risk approval
    4. `audit_software_codec_release_gate.py --require-release-ready` 통과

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
