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

## Current Failing Proof

최신 실기기 app-container 로그는 proof source로 유효하지만 결과는
`analysis_failed`다. 이것은 완료 증거가 아니라 남은 work target이다.

- 확인됨:
  - `display_fps_max=120.0`
  - `source_fps_max=30.0`
  - `observer_fps_max=30.0`
  - `display_observer_decoupled=true`
- 실패:
  - CPU p95 `99.1` -> 목표 `<=65`
  - static/cache rebuild `493` -> 목표 `<=1`
  - render packet sample `0`
  - frame-drop counter evidence 없음
  - codec route evidence 없음
  - `automation_session_id` 없음
  - 실기기 visual proof 없음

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

### 1. Runtime Hot Path

- Playback tick은 `videoState` 전체 publish가 아니라 lightweight clock/render
  channel로 흘린다.
- Frame-to-X cache는 playback/drag hot path에서 O(1) lookup으로 사용하고,
  zoom/viewport/media/document signature가 바뀔 때만 rebuild한다.
- Static subtitle/waveform/ruler content는 retained 2D surface 또는 cache로
  고정하고, playhead/guide/drag preview만 dynamic overlay로 움직인다.
- 최신 실패 로그에서 잡힌 `cache_rebuild_event_count=493`의 owner를 찾아 playback 중
  rebuild를 제거한다.

### 2. Final Cut Pro-Style Drag Skimming

Final Cut Pro식 즉각 스키밍은 "재생"이 아니라 포인터 위치를 캐시된
frame/preview 후보로 즉시 매핑하는 동작으로 본다.

- 공통 정책:
  - pointer/touch X -> frame 변환은 frame-to-X / X-to-frame cache를 우선한다.
  - 드래그 중에는 timeline preview state/layer만 즉시 갱신한다.
  - AVPlayer seek는 source FPS 이하로 coalescing하고, release 시 exact seek를
    수행한다.
  - 드래그 중 video decode, 컷 분석, document commit, autosave, undo 기록을
    실행하지 않는다.
- Global canvas drag:
  - VAD snapping을 타지 않고 포인터-프레임 직접 매핑을 우선한다.
  - 현재 패치에서 global canvas path는 touch widget playhead scrub과 같은
    VAD-bypass path로 들어간다.
- Widget drag:
  - 기존 trackpad playhead scrub처럼 VAD snapping을 bypass한다.
  - drag는 preview, release는 commit/seek 경계로 유지한다.
- Subtitle segment move:
  - VAD speech range는 movement 후보에서 제거한다.
  - subtitle/cut boundary guide만 사용하고, document commit은 release에서만
    수행한다.
- Subtitle boundary resize:
  - 기존 01.00.15 boundary resize / VAD snap 계약은 유지한다.
  - cut boundary 후보가 생기면 `cut_exact` / `cut_detected` candidate로
    같은 snap candidate index에 추가한다.

### 3. Cut Boundary Candidate Pipeline

- 1순위: source project / render sidecar / stitched cut metadata의 exact
  boundary를 `cut_exact`으로 저장한다.
- 2순위: sidecar 없는 일반 영상은 import/open 직후 background low-resolution
  pre-scan으로 `cut_detected` 후보만 만든다.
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
  - import/pre-scan이 background에서 끝났는지 로그로 증명
  - drag 중 decode/analysis가 0회인지 로그로 증명
  - boundary resize 빨간 점선과 move guide가 01.00.15처럼 보이는지 실기기
    screenshot/analysis로 증명

### 4. Diagnostics And Proof

- `automation_session_id`를 모든 real-device final-gate 로그에 넣는다.
- render packet sample, frame-drop counter, codec route evidence를 real-device
  analyzer가 읽을 수 있게 복구한다.
- final gate:
  - playback samples >= 5
  - render packet samples >= 5
  - display >= 120Hz on iPad Pro
  - observer/source FPS bound 유지
  - CPU p95 <= 65
  - dropped frames = 0
  - playback cache rebuilds = 0
  - SwiftUI high-frequency publish = 0

### 5. AV1 / Software Codec Lane

- 현재 editor path는 AV1 original direct playback이 아니라 AV1 감지 후 HEVC
  compatibility output을 만들어 native AVPlayer path로 로드한다.
- 남은 일:
  - representative long-media AV1 real-device route proof
  - thermal/performance/cancellation/retry proof
  - software codec license notice / binary size / App Store review-risk gate
  - future codec을 추가 가능한 route table 구조 유지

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
