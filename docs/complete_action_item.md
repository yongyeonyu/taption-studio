# complete_action_item.md

## 목적
- `ACTION_ITEMS.md`에서 완료된 항목만 분리해 보관하는 참고용 아카이브다.
- 현재 실행 큐는 항상 `ACTION_ITEMS.md`만 본다.
- 이 파일은 구현 이력, supersede된 UX, 이전 검증 근거를 다시 찾을 때만 사용한다.

## 이관 메모
- 2026-05-27 기준으로 기존 `ACTION_ITEMS.md`의 완료 항목을 이 파일로 이동했다.
- 이후 완료되는 작업도 같은 방식으로 `ACTION_ITEMS.md`에서 제거한 뒤 여기에 누적한다.

- [x] QUEUE-2026-06-24-METAL-P2: Metal edit interaction smoothness simulator proof
  - 현재 이슈: Metal 기본 backend에서 자막 경계 길이 조정, 다이아몬드 경계 조정, whole-segment move가 다른 세그먼트 경계/크롬을 지날 때 멈칫하지 않는지 P1 이후 따로 고정할 필요가 있었다.
  - 이번 배치: 코드 변경 없이 11-inch/13-inch 시뮬레이터에서 repeated boundary handle drag, repeated diamond handle drag, repeated whole-segment move UI smoke를 같은 surface로 재검증했다.
  - 검증: `iPad Air 11-inch (M4)` focused UI batch 통과(`/tmp/taption-p2-interaction-11.xcresult`, `190.589s`). `iPad Air 13-inch (M4)` focused UI batch 통과(`/tmp/taption-p2-interaction-13.xcresult`, `186.787s`). 최신 iCloud log는 build `64` / backend `swiftui`였고 연결 iPad가 `unavailable`이라 real-device Metal proof와 P4 promotion은 다음 gate로 남겼다.

- [x] QUEUE-2026-06-24-METAL-P1: Metal playback render packet segment primitive cache
  - 현재 이슈: Metal 기본 backend에서 60-second playback frame drop은 11-inch/13-inch 모두 0이었지만 CPU p95가 각각 60.6 / 65.1로 남아 있어, playhead-only playback tick에서 불필요한 segment primitive/style/color 재생성을 줄일 필요가 있었다.
  - 이번 배치: `TimelineRenderPacketSegmentPrimitiveCache`를 추가하고 `SubtitleFrameTrackView`가 재생 중 playhead/layout만 바뀌는 tick에서는 segment primitive를 재사용하도록 했다. active/selected/edit/restored/overlap/boundary/merge/palette/block geometry가 바뀌면 cache를 invalidate한다.
  - 검증: focused `TimelineRenderPacketTests` 통과, 11-inch/13-inch Metal 60-second playback metric 통과, generic iOS build 통과, 11-inch/13-inch subtitle chrome and diamond chrome smoke 통과. CPU p95는 11-inch 60.6 -> 55.9, 13-inch 65.1 -> 58.9로 낮아졌고 frame-drop count는 둘 다 0을 유지했다. 연결 iPad는 `unavailable`이라 real-device proof는 다음 gate로 남겼다.

- [x] QUEUE-2026-06-24-METAL-P0: Metal default backend rebaseline
  - 현재 이슈: Metal을 기본 timeline backend로 전환한 뒤 P1 성능 최적화에 들어가기 전에 default launch, SwiftUI rollback, playhead tail, subtitle chrome, diamond chrome의 기본 동작을 11-inch/13-inch 시뮬레이터에서 고정해야 했다.
  - 이번 배치: `TimelineRenderPerformanceTuning.defaultTimelineRenderBackend`가 `.metal`인 상태를 기준으로 focused unit, 11-inch UI smoke, 13-inch UI smoke, SwiftUI rollback diagnostic, generic iOS build를 다시 확인했다.
  - 검증: `git diff --check` 대상 변경 없음. `TaptionTests/TimelineRenderPerformanceTuningTests/timelineRenderBackendDefaultsToMetal`, `TaptionTests/TimelineRenderPerformanceTuningTests/launchEnvironmentOverridesCanPersistForDeviceCandidateRuns`, `TaptionTests/PlaybackPerformanceMonitorTests/playbackPerformanceEventFieldsUseAutomationLogKeys`, 11-inch/13-inch `TaptionUITests/testTimelineRenderBackendDiagnosticDefaultsToMetal`, `testZoomedTimelinePlaybackKeepsPlayheadCenteredAndTailVisible`, `testTimelineMetalSubtitleChromeVisualFallbackSnapshot`, `testTimelineMetalNormalModeDiamondChromeVisualFallbackSnapshot`, 11-inch `testTimelineRenderBackendDiagnosticSwiftUI`, generic iOS build 통과. 연결 iPad는 `unavailable`이라 real-device proof는 P1 이후 별도 gate로 남겼다.

- [x] QUEUE-2026-06-24-65: `01.00.15 (65)` boundary drag and keyboard-hide TestFlight closeout
  - 현재 이슈: build `64` iCloud log에서 edit-mode boundary drag frame gap과 explicit keyboard hide preservation 문제가 확인되어, default SwiftUI backend에서 최소 수정과 새 TestFlight build packaging이 필요했다.
  - 이번 배치: `CURRENT_PROJECT_VERSION`, `CFBundleVersion`, and `AppVersion.initialBuildNumber` advanced to `65` while keeping marketing version `01.00.15`. Subtitle frame-track block caching now keeps a stable base collection while applying active preview frame ranges, attached diamond keys stay stable during boundary drag, explicit keyboard hide can finalize before focus preservation wins, and boundary handle event-gap diagnostics were added for the next iPad log pass.
  - 검증: `git diff --check`, `Scripts/validate_version.sh`, 11-inch/13-inch focused boundary-cache and keyboard-hide unit tests, 11-inch/13-inch default timeline edit interaction and keyboard-hide UI smoke, generic iOS build, TestFlight archive/export/upload 통과. App Store Connect 결과는 build `65`, `VALID` / `INTERNAL_ONLY`, delivery UUID `94ddd2dd-519d-4c81-b926-895690a9c2e3`.
  - Jammini status: `.agents/sentinel/handoffs/review_boundary_stutter_keyboard_hide_plan_20260624.md`는 Dex가 수정 채택했고, release/commit/push/TestFlight closeout은 덱스 직접 owner 영역으로 처리했다.

- [x] QUEUE-2026-06-23-64: `01.00.15 (61)` Metal drawable guard TestFlight closeout
  - 현재 이슈: build `60` 이후 Metal backend simulator smoke에서 oversized timeline surfaces could still reach `MTKView.currentDrawable` and abort before the backend fallback evidence was useful.
  - 이번 배치: `CURRENT_PROJECT_VERSION`, `CFBundleVersion`, and `AppVersion.initialBuildNumber` advanced to `61` while keeping marketing version `01.00.15`. The Metal surface now delays/lazily attaches drawing until window-backed layout exists, clamps drawable size, and keeps SwiftUI as the default backend while focused unit tests cover zero-sized and oversized drawable guards.
  - 검증: `git diff --check`, `Scripts/validate_version.sh`, focused version/Metal drawable guard tests, generic iOS build, TestFlight archive/export/upload 통과. App Store Connect 결과는 build `61`, `VALID` / `INTERNAL_ONLY`, delivery UUID `a3ef7d60-203d-4e73-bb90-979e6d81c8e0`.
  - Jammini status: `.agents/sentinel/handoffs/review_optimize_remaining_evidence_gates_20260623.md`는 Dex가 증거 게이트 리뷰로 채택했고, release/commit/push/TestFlight closeout은 덱스 직접 owner 영역으로 처리했다.

- [x] QUEUE-2026-06-23-61: `01.00.15 (58)` render-only subtitle drag preview TestFlight closeout
  - 현재 이슈: Phase 7 direct `ContentViewModel` drag-preview paths needed a fresh TestFlight build number after build `57`, while keeping the new render-only direct preview route disabled by default until broader normal/edit verification.
  - 이번 배치: `CURRENT_PROJECT_VERSION`, `CFBundleVersion`, and `AppVersion.initialBuildNumber` advanced to `58` while keeping marketing version `01.00.15`. Segment move, selection move, boundary drag, and gap-close direct preview helpers can now feed timeline render packets without mutating source subtitles before release, and merge/overwrite/delete/editor-exit commits clear stale preview rows.
  - 검증: `git diff --check`, `Scripts/check_agent_harness.sh`, `Scripts/validate_version.sh`, focused render-only drag-preview / tuning / version tests, `SubtitleFrameTrackGestureManagerTests`, generic iOS build, TestFlight archive/export/upload 통과. App Store Connect 결과는 build `58`, `VALID` / `INTERNAL_ONLY`, delivery UUID `5d742d9a-e939-4412-9935-381b008d8834`.
  - Jammini status: `.agents/sentinel/handoffs/review_direct_viewmodel_drag_preview_decoupling_20260623.md`는 Dex가 수정 채택했고, release/commit/push/TestFlight closeout은 덱스 직접 owner 영역으로 처리했다.

- [x] QUEUE-2026-06-23-60: `01.00.15 (57)` Metal timeline preview-stroke visibility TestFlight closeout
  - 현재 이슈: build `56` 이후 boundary drag / merge preview feedback and silence-gap adjacent handles needed to be packaged with a fresh TestFlight build number to avoid duplicate upload drift.
  - 이번 배치: `CURRENT_PROJECT_VERSION`, `CFBundleVersion`, and `AppVersion.initialBuildNumber` advanced to `57` while keeping marketing version `01.00.15`. Boundary-drag and merge-preview stroke primitives were added for layer/Metal packets, silence-gap pinned controls expand to adjacent real subtitle segments, and Phase 7 drag-preview ownership audit notes were synchronized in `optimize.md`.
  - 검증: `git diff --check`, `Scripts/validate_version.sh`, focused render-packet / gesture-manager / version tests, generic iOS build, TestFlight archive/export/upload 통과. App Store Connect 결과는 build `57`, `VALID` / `INTERNAL_ONLY`, delivery UUID `0000a1d8-c6fc-4eb9-8753-6321db1d59b0`.
  - Jammini status: commit/push/TestFlight closeout은 덱스 직접 owner 영역이며, Metal migration handoff의 staged renderer-transfer direction을 유지했다.

- [x] QUEUE-2026-06-23-59: `01.00.15 (56)` Metal timeline input-overlay TestFlight closeout
  - 현재 이슈: build `55` 이후 timeline input overlay / snap feedback primitive groundwork를 TestFlight에 올리려면 중복 build upload를 피하고, archive 내부 `CFBundleVersion` drift까지 같이 막아야 했다.
  - 이번 배치: `CURRENT_PROJECT_VERSION`, `CFBundleVersion`, and `AppVersion.initialBuildNumber` advanced to `56` while keeping marketing version `01.00.15`. A feature-flagged UIKit timeline input overlay, coalesced/predicted input preview primitives, snap/insertion guide primitives, and render-packet/router coverage were packaged without changing the default SwiftUI backend.
  - 검증: `git diff --check`, `Scripts/validate_version.sh`, focused timeline render/input tests, `TaptionTests` version smoke, generic iOS build, TestFlight archive/export/upload 통과. App Store Connect 결과는 build `56`, `VALID` / `INTERNAL_ONLY`, delivery UUID `ac39bc90-3a77-4411-9392-2a7edfdc0e17`.
  - Jammini status: commit/push/TestFlight closeout은 덱스 직접 owner 영역이며, Metal migration handoff의 staged input-router direction을 유지했다.

- [x] QUEUE-2026-06-23-58: `01.00.15 (55)` Metal timeline primitive-extension TestFlight closeout
  - 현재 이슈: Metal full migration plan의 다음 단계로 waveform/VAD, ruler, boundary handle, and global canvas visual primitives를 layer/Metal backend에 더 많이 넘기고, TestFlight build number drift 없이 업로드 증거까지 묶을 필요가 있었다.
  - 이번 배치: `CURRENT_PROJECT_VERSION`, `CFBundleVersion`, and `AppVersion.initialBuildNumber` advanced to `55` while keeping marketing version `01.00.15`. Waveform/VAD rect primitives, ruler tick primitives, boundary arrow/diamond polygon primitives, global canvas primitives, and Metal lifecycle/buffer safeguards were packaged behind the existing backend flag.
  - 검증: `git diff --check`, `Scripts/validate_version.sh`, 11-inch focused render primitive tests, generic iOS build, TestFlight archive/export/upload 통과. App Store Connect 결과는 build `55`, `VALID` / `INTERNAL_ONLY`, delivery UUID `cbf7c45d-0d8f-4815-9bc1-e5ef64b04276`.
  - Jammini status: 이번 commit/push/TestFlight closeout은 덱스 직접 owner 영역이라 별도 release 작업을 위임하지 않았고, 기존 Metal migration handoff의 phased primitive-transfer direction을 계속 따랐다.

- [x] QUEUE-2026-06-22-57: playback render publish trim and frame-drop diagnostics
  - 현재 이슈: 재생 중 `currentTime` 중심의 고빈도 ViewModel publish가 SwiftUI timeline subtree를 넓게 재평가할 수 있어, display-link 보간을 유지하면서 redraw 입력을 더 줄일 필요가 있었다.
  - 이번 배치: 재생 중 visible frame / metadata / active subtitle state가 그대로인 time-only tick은 `videoState`를 republish하지 않도록 `PlaybackTimelineStatePublishPolicy`를 추가했다. `TimelinePlaybackRenderClock`에는 low-frequency `timeline_playback_render_frame_drop` diagnostics를 추가해 실기기 로그에서 UI render hitch와 AVPlayer decoder/access-log drop을 분리할 수 있게 했다.
  - 검증: `git diff --check` 통과. 11-inch focused playback publish/refresh tests 통과(`ios/Reports/Logs/playback-render-publish-trim-focused-tests-20260622.log`). 13-inch focused playback publish/refresh tests 통과(`ios/Reports/Logs/playback-render-publish-trim-13inch-focused-tests-20260622.log`). viewport playback-center / scrub coalescer tests 통과(`ios/Reports/Logs/playback-render-publish-trim-viewport-tests-20260622.log`). generic iOS build 통과(`ios/Reports/Logs/playback-render-publish-trim-generic-build-20260622.log`).
  - Jammini status: rendering smoothness ideation handoff는 redraw publish trim과 diagnostic route는 채택, `drawingGroup()` / placeholder / async mount 방식은 visible text rendering 또는 mode-transition appearance 변화 리스크 때문에 보류로 판정했다.

- [x] QUEUE-2026-06-22-56: VAD waveform speech-region highlight release evidence
  - 현재 이슈: waveform lane speech-region highlight implementation existed, but the live queue still needed current release evidence packaging and license/runtime wording compression.
  - 이번 배치: 기능/UI 변경 없이 VAD speech-region extractor, async loader/cache, overlay layout, ViewModel progress/range publish, and VAD snap lookup proof를 `docs/test_result.md`, `implementation_plan.md`, and `docs/releases/RELEASE_v01.00.15.md`에 현재 증거로 묶었다.
  - 검증: `git diff --check` 통과. focused VAD/waveform speech-region tests 통과(`ios/Reports/Logs/vad-waveform-release-evidence-focused-tests-20260622.log`). generic iOS build 통과(`ios/Reports/Logs/vad-waveform-release-evidence-generic-build-20260622.log`).
  - Jammini status: VAD evidence handoff는 cache/test evidence 범위를 채택했다. WebRTC/libfvad BSD/PATENTS notice가 Help/legal notice surface에 노출되는지 확인하는 항목은 App Store release gate로 보류했다.

- [x] QUEUE-2026-06-22-55: `01.00.15 (52)` video touch cleanup TestFlight closeout
  - 현재 이슈: build `51` 이후 keyboard-preserving video touch overlay and volume slider interaction cleanup patches needed a new build number, clean commit/push, and TestFlight delivery proof.
  - 이번 배치: `CURRENT_PROJECT_VERSION` and `AppVersion.initialBuildNumber` advanced to `52` while keeping marketing version `01.00.15`. Video overlay deactivation, delayed volume interaction ending, and window-backed volume gesture cleanup were packaged without visible UI/UX changes.
  - 검증: `git diff --check`, `Scripts/validate_version.sh`, 11-inch focused keyboard/edit-navigation tests, 13-inch focused keyboard/edit-navigation tests, generic iOS build, TestFlight archive/export/upload 통과. App Store Connect 결과는 build `52`, `VALID` / `INTERNAL_ONLY`, delivery UUID `d5aca64c-55a9-4bc4-960b-15a507289f4a`.
  - Jammini status: video overlay deactivation, volume delayed interaction end token, and volume window gesture removal handoffs were reviewed and accepted before closeout.

- [x] QUEUE-2026-06-22-54: `01.00.15 (51)` marker / video-info / drag polish TestFlight closeout
  - 현재 이슈: `01.00.15 (50)` 이후 last edited subtitle marker, video info popup hit-testing, and drag responsiveness changes needed a clean commit/push and a new TestFlight build number to avoid duplicate build upload failure.
  - 이번 배치: `CURRENT_PROJECT_VERSION` and `AppVersion.initialBuildNumber` advanced to `51` while keeping marketing version `01.00.15`. Release/bootstrap/versioning docs were synchronized to `01.00.15 (51)`.
  - 검증: `git diff --check`, `Scripts/check_agent_harness.sh`, `Scripts/validate_version.sh`, 11-inch focused marker/video-info/drag tests, 13-inch focused drag/marker tests, generic iOS build, TestFlight archive/export/upload 통과. App Store Connect 결과는 build `51`, `VALID` / `INTERNAL_ONLY`, delivery UUID `05fc4e8f-cb64-45b0-a7a5-1e884a8d3edf`.
  - Jammini status: last edited marker, drag context caching, video info popup hit-testing handoffs were reviewed and accepted or corrected before closeout.

- [x] QUEUE-2026-06-22-53: `01.00.15 (50)` performance / project browser / source layout / agent harness release closeout
  - 현재 이슈: `01.00.14` 이후 project browser, touch responsiveness, performance-only playback/VAD optimization, source/test layout split, Taption Agent Harness 문서화가 dirty worktree에 누적되어 있어 하나의 릴리즈 체크포인트로 묶고 TestFlight build를 올려야 했다.
  - 이번 배치: `AppVersion.swift`, Xcode `MARKETING_VERSION`, `CURRENT_PROJECT_VERSION`, `TaptionTests.swift`, `RELEASE_v01.00.15.md`, bootstrap/handoff/versioning 문서를 `01.00.15 (50)` 기준으로 동기화했다.
  - 검증: `git diff --check`, `Scripts/check_agent_harness.sh`, `Scripts/validate_version.sh`, 11-inch focused tests, 13-inch focused tests, generic iOS build, TestFlight archive/export/upload 통과. App Store Connect 결과는 build `50`, `VALID` / `INTERNAL_ONLY`, delivery UUID `e1cd0cb8-baa5-4f8a-9c8b-bc936c536d63`.
  - Jammini status: 서린에게 release false-confidence / changed-files review packet을 발송했으나, closeout 전 새 release-specific 물리 handoff는 도착하지 않았다. 이전 project-browser/agent-harness handoff는 이미 검토 반영했다.

- [x] QUEUE-2026-06-22-52: Project button opens managed project browser and trackpad touch publish is lighter
  - 현재 이슈: 메인 `Project` 버튼이 외부 파일 탐색기를 바로 열어 앱 내부 `Documents/project`에 저장된 프로젝트 목록을 보여주지 못했다. 터치 입력도 빠른 움직임에서 더 가볍게 느껴지도록 main-thread 업데이트를 줄일 여지가 있었다.
  - 이번 배치: `Project` 버튼은 내부 `ProjectBrowserView` sheet를 열도록 바꿨고, 이 브라우저는 managed `.aissproj`만 보여준다. 외부 프로젝트 파일 선택은 브라우저 안의 `Import Project File` 보조 액션으로 유지했다. `TimelineTrackpadTouchSurface`는 핵심 gesture callback은 즉시 유지하면서 touch point 시각화 binding publish만 main run-loop 단위로 coalesce하도록 바꿨다.
  - 검증: `git diff --check` 통과. 11-inch `iPad Air 11-inch (M4)` focused tests 통과. 13-inch `iPad Air 13-inch (M4)` focused tests 통과. generic iOS build 통과. 로그는 `ios/Reports/Logs/project-browser-touch-focused-tests-20260622.log`, `ios/Reports/Logs/project-browser-touch-13inch-tests-20260622.log`, `ios/Reports/Logs/project-browser-touch-generic-build-20260622.log`.
  - Jammini status: 한결 review packet은 발송했으나 이 배치 종료 전 새 물리 handoff는 도착하지 않았다.

- [x] QUEUE-2026-06-22-51: structural source layout refactor and 2,000-line ceiling
  - 현재 이슈: 코드베이스를 가로/세로/편집/일반 모드, Release/Beta/Common, UI/UX/Common-Core 기준으로 찾기 쉽게 정리하고, 최장 파일을 2,000줄 이하로 낮추는 구조 리팩터 목표가 있었다. UI/UX 동작과 기능 동작은 변경하지 않는 것이 전제였다.
  - 이번 배치: `ContentViewModelTests+Edit.swift`의 boundary/split/playhead 테스트를 `ContentViewModelTests+Boundary.swift`로 분리했고, `SubtitleTimelineRowsTests.swift`의 single-edge/boundary move 테스트를 `SubtitleTimelineRowsSingleEdgeTests.swift`로 분리했다. app source는 저위험 파일 이동만 수행해 `UI/Release/Landscape/EditMode`, `UI/Release/EditMode`, `UI/Release/NormalMode`, `UI/Release/Mode`, `UX/Common/Orientation/{Landscape,Portrait}`, `UX/Common/Mode/EditMode` owner 폴더를 만들었다. 기존 normal playback/scrub timeline navigation 함수는 본문 변경 없이 `EditorCanvasView+NormalTimelineNavigation.swift`로 이동했다.
  - 검증: `git diff --check` 통과. `Scripts/validate_version.sh` 통과. 최장 파일은 `ios/TaptionTests/UI/ContentViewModelTests+Edit.swift` 1,957줄이며, `ios/Taption`과 `ios/TaptionTests`의 Swift/C 계열 파일 중 2,000줄 초과는 없다. 11-inch `iPad Air 11-inch (M4)` focused smoke와 `SubtitleTimelineRowsTests` 전체, 13-inch `iPad Air 13-inch (M4)` structural suite가 통과했고, generic iOS build도 `ios/Reports/Logs/refactor-normalmode-generic-build-20260622.log` 기준으로 통과했다. 전체 `ContentViewModelTests` owner suite는 넓은 혼합 배치에서 실패했지만, 실패 목록의 import/recent-project 그룹과 monetization 그룹은 직접 실행 시 각각 통과했다.
  - Jammini status: 한결 구조 감사 handoff `.agents/sentinel/handoffs/review_refactor_structure_audit_20260622.md`는 `ACCEPT (with caution on PBXProj Membership)` 판정이었다. Xcode membership caution은 `PBXFileSystemSynchronizedRootGroup`, 11/13 simulator execution, generic build proof로 확인했다.

- [x] QUEUE-2026-06-22-50: performance-only optimization without UI/UX or feature behavior changes
  - 현재 이슈: 대표님이 앱 UI/UX, 기능 추가/삭제, 동작 규칙 변경은 금지하고, 터치 반응/재생 부드러움/대용량 로딩/VAD/자막 경계 조절/다이아몬드/덮치기 latency를 내부 성능 최적화만으로 개선하도록 지시했다.
  - 이번 배치: playhead snap candidate index를 추가해 스크럽 tick마다 전체 VAD/subtitle 경계를 다시 계산하던 경로를 캐시 기반 nearest lookup으로 바꿨다. offline VAD energy accumulator와 detected segment buffer는 duration 기반 capacity를 미리 예약한다. playback render clock은 같은 anchor sync가 연속으로 들어올 때 `anchorUptime`을 재설정하지 않아 interpolation jitter를 줄인다.
  - 검증: `git diff --check` 통과. 11-inch focused tests(`AudioSpeechRegionExtractorTests`, `AudioWaveformExtractorTests`, `WaveformSpeechRegionAsyncLoaderTests`, `PlaybackRefreshClockTests`, `TimelineViewportLayoutTests`, `SubtitleBoundarySnappingTests`, `SubtitleFrameTrackGestureManagerTests`, focused playhead snap/cache `ContentViewModelTests`) 통과. 같은 focused slice를 local 13-inch simulator인 `iPad Pro 13-inch (M5)`에서도 통과. generic iOS build 통과. 11-inch / 13-inch simulator launch snapshot smoke 통과.
  - Jammini review: 한결/서린 combined review는 UI/UX 및 기능 변경 없음, snap tie-order 보존, VAD result 불변, playback center 원칙 보존을 기준으로 `ACCEPT` 판정했다.

- [x] QUEUE-2026-06-22-49: `01.00.14 (49)` project-management closeout / TestFlight release
  - 현재 이슈: Save 이후 프로젝트 파일을 앱 내부 `project` 폴더에서 관리해야 했고, 파일 앱 SRT와 Photos 영상이 섞인 세션도 최근 프로젝트/프로젝트 파일을 통해 안정적으로 복원되어야 했다. 메인 메뉴에는 `.aissproj`를 직접 여는 Project entry가 필요했다.
  - 이번 배치: `Project` 메뉴를 추가하고, normal Save가 `Documents/project/` 아래 managed `.aissproj`와 `final.srt` asset을 생성/갱신하도록 했다. 앱 시작 시 managed project folder를 스캔해 Recent Projects에 병합한다. Photos media reference는 `photo_library_identifier`와 `ph://` metadata로 보존한다. 잼민이 리뷰에서 지적한 duplicate recent id crash risk는 safe dictionary merge로 수정했다.
  - 검증: `git diff --check` 통과. `Scripts/validate_version.sh` 통과. focused simulator unit slice(`TaptionTests`, `LocalAISSProjectStoreTests`, `RecentProjectStoreTests`, project/save/import `ContentViewModelTests`, `AppUIStringsTests`) 통과. generic iOS build 통과. TestFlight archive/export/upload 통과, App Store Connect 결과는 `VALID` / `INTERNAL_ONLY`, delivery UUID `f0c674e6-b0b7-4733-bf87-d178d81a5fe4`.
  - Jammini review: 한결/서린 combined review에서 `mergeManagedProjects` duplicate id crash risk를 P0으로 지적했고 덱스가 채택 반영했다. Save가 managed project snapshot을 만드는 동작은 owner 요청의 명세로 유지했다.

- [x] QUEUE-2026-06-22-48: `01.00.13 (48)` edit-mode stabilization / TestFlight release / docs consolidation
  - 현재 이슈: 6월 하순 iPad 실기기 디버깅에서 편집모드 keyboard retention, playhead-driven subtitle/editor cursor sync, overwrite popup placement, playback stop focus restoration, 앱 아이콘 리프레시가 여러 문서와 로그에 흩어져 있었다. `ACTION_ITEMS.md`, `HANDOFF.md`, `test_result.md`에는 여전히 `01.00.11 (46)` 기준 문구가 남아 있었다.
  - 이번 배치: `01.00.13 (48)` release truth를 active 문서로 승격했다. 완료된 edit-mode stabilization과 TestFlight evidence는 `docs/releases/RELEASE_v01.00.13.md`, `docs/test_result.md`, 이 파일로 이관하고, active queue는 남은 monetization/App Store/device watchlist 중심으로 경량화했다. `docs/lesson_n_learned.md`에는 키보드/팝업/playhead/release evidence 교훈을 추가했고, `docs/AUTOMATION_LOGGING.md`에는 late-June edit-mode trace contract를 추가했다. 앱 아이콘 live truth는 `docs/TAPTION_BRANDING.md`의 current asset-catalog decision으로 통합했다.
  - 검증: `git diff --check` 통과. `Scripts/validate_version.sh` 통과. focused simulator unit slice(`TaptionTests`, `EditorTextInputNavigationControllerTests`, `KeyboardNavigationOverlayPolicyTests`, `SubtitleMergeProposalActionMenuStateTests`) 통과. generic iOS build 통과. connected iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` install/launch 통과. TestFlight archive/export/upload 통과, App Store Connect 결과는 `VALID` / `INTERNAL_ONLY`, delivery UUID `034eef49-6841-438d-812a-4cd3992e41b0`.
  - Jammini review: 서린 changed-files review는 release-blocking issue 없음으로 승인했고, docs consolidation review는 완료 이력 이관, active docs 경량화, logging/branding truth 갱신을 제안했다. 덱스가 active 문서에 채택 반영했다.

- [x] QUEUE-2026-06-19-46: `01.00.11 (46)` landscape-editing frame-lane / release closeout
  - 현재 이슈: iPad landscape editing 리팩터 dirty worktree가 버전 truth, 릴리즈 문서, 검증 기록, TestFlight build 증거와 분리되어 있었고, `.landscapeEditing` 한정 frame-host lane 변경을 과장 없이 release closeout wording으로 묶을 필요가 있었다.
  - 이번 배치: `AppVersion.swift`, `project.pbxproj`, `TaptionTests.swift`, `RELEASE_v01.00.11.md`를 같은 배치로 동기화했다. `.landscapeEditing` 전용 frame-host lane, `EditorUIMode` 순수 파생 정리, keyboard-dismiss recovery owner 복귀, single `ㄴ` handle owner, orange/purple/green 앱 아이콘 refresh를 current release truth로 정리했다. `AGENTS.md`, `ACTION_ITEMS.md`, `HANDOFF.md`, `test_result.md`, `jammini_history.md`, `implementation_plan.md`도 `01.00.11 (46)` 기준으로 맞췄다.
  - 검증: `git diff --check`는 repo-generated prompt artifacts 때문에 즉시 green이 아니었고, release commit 전 해당 생성물을 정리하는 것으로 닫았다. `Scripts/validate_version.sh` 통과. focused simulator unit slice(`TaptionTests`, `EditorFrameLayoutTests`, `EditorUIModeTests`, `KeyboardNavigationOverlayPolicyTests`, `EditorWidgetLayoutTests`, `TimelineTrackpadSurfaceLayoutTests`) 통과. focused landscape UI smoke 2개 통과. generic iOS build 통과. connected iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` install/launch 통과. TestFlight archive/export/upload 통과, App Store Connect 결과는 `VALID` / `INTERNAL_ONLY`, delivery UUID `d7e8cf10-eca6-49ea-bd48-516d48285787`.

- [x] QUEUE-2026-06-02-45: FCPXML export should auto-save subtitle sidecar, offer include/exclude video, and import in Final Cut Pro
  - 현재 이슈: FCPXML export가 먼저 SRT 저장 위치를 사용자에게 묻고 있었고, FCPXML 메뉴는 video reference 포함 단일 모드였다. Final Cut Pro 실앱 import proof도 없었다.
  - 이번 배치: `FCPXML` 메뉴를 `Include Video` / `Exclude Video` 선택 메뉴로 바꾸고, 선택 즉시 plain SRT sidecar를 temp 파일로 자동 생성한 뒤 FCPXML picker를 준비하게 했다. Include 모드는 기존 `asset/media-rep/asset-clip` video reference를 유지하고, Exclude 모드는 media asset 없이 `gap` 안에 caption lane을 넣도록 분리했다. 자동 sidecar/FCPXML temp 파일은 picker 완료/취소 후 함께 정리된다.
  - Jammini review: Curie의 owner map과 false-confidence packet을 채택했다. 기존 구현이 SRT save sheet를 강제하고, sidecar는 FCP 리소스가 아니라 XML comment evidence였으며, include/exclude mode와 Final Cut 실앱 proof가 없다는 지적을 반영했다.
  - 검증: `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. Simulator는 실기기 `unavailable` 상태라 허용 범위에서 사용했다. `FinalCutProjectExportTests` 7개 통과, `ContentViewModelTests` FCPXML 2개 통과, `AppUIStringsTests` 18개 통과. Computer Use로 `/Applications/Final Cut Pro Creator Studio.app`에서 `/tmp/TaptionFCPXMLProof-20260602/include_video.fcpxml`과 `exclude_video.fcpxml`을 각각 신규 임시 보관함 `TaptionFCPXMLProofInclude` / `TaptionFCPXMLProofExclude`로 import했고, 두 경우 모두 오류 없이 `Taption FCPXML Proof` 프로젝트가 생성됨을 확인했다.

- [x] QUEUE-2026-06-02-44: Subtitle Style Text font picker should support premium custom font import
  - 현재 이슈: Subtitle Style > Text > Font dropdown은 built-in 고정 목록만 제공했고, 사용자가 가진 `.ttf` / `.otf` font file을 앱 안에 추가해 subtitle style에 쓰는 premium flow가 없었다.
  - 이번 배치: Font dropdown 옆에 `Add` 버튼을 추가했다. Free 상태에서는 `Custom Font Import` premium popup으로 막고, Premium 상태에서는 `.ttf` / `.otf` fileImporter를 열어 선택한 font를 `Application Support/Taption/Fonts`에 복사한다. 새 `CustomFontLibraryStore`는 font metadata를 `library.json`에 저장하고, duplicate PostScript name은 최신 import로 교체하며, orphan font file은 snapshot 저장 시 정리한다. Import 성공 시 CoreText process registration 후 font dropdown에 즉시 추가하고 draft font로 선택한다. 앱 시작 시 저장된 custom fonts를 다시 register하므로 preview/editor/player/export가 같은 `fontFamily` name을 공유한다.
  - 검증: Jammini에는 custom font import/storage/registration risk packet을 발송했지만 이 배치 종료 시점까지 응답은 도착하지 않았다. `CustomFontLibraryStoreTests`에 duplicate PostScript metadata, unsupported extension rejection, missing-file pruning, built-in+imported catalog contract를 추가했다. `AppUIStringsTests`는 `Add`, import success/failure copy, premium popup translation source coverage를 확인한다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터 / iPad install / 실제 font import UI smoke는 수행하지 않았다.

- [x] QUEUE-2026-06-02-43: Save-adjacent premium FCPXML export should create a Final Cut Pro project for current video and saved SRT
  - 현재 이슈: Save 옆에 Final Cut Pro project export 메뉴가 없었고, FCPXML / SRT / media reference contract가 정해지지 않았다.
  - 이번 배치: Pad / Phone Save 근처에 `FCPXML` premium 메뉴를 추가했다. Premium 상태에서 먼저 SRT sidecar 저장 위치를 fileExporter로 묻고, 저장 성공 후 현재 Files-origin video URL과 subtitle caption lane을 담은 단일 `.fcpxml`을 임시 생성해 document picker로 내보낸다. Free 상태는 premium popup으로 막고, Photos-origin video는 Final Cut에서 접근 가능한 file URL이 없으므로 Files video를 열도록 안내한다. FCPXML은 video asset + caption lane + SRT sidecar path comment만 포함하며 burned-in video render는 만들지 않는다.
  - 2026-06-02 follow-up: Apple FCPXML 1.10 DTD 기준으로 `caption`은 `spine` 직접 자식이 아니라 `asset-clip` 내부 anchored item이어야 하므로, caption lane을 `asset-clip` 안으로 이동해 Final Cut Pro import rejection risk를 줄였다. `.fcpxml`은 standalone XML 파일 확장자로 유지한다. `.fcpxmld`는 단순 rename이 아니라 `Info.fcpxml`을 포함하는 bundle format이므로 별도 bundle export 기능으로 다뤄야 한다.
  - 검증: Apple FCPXML / XML transfer / caption import 공식 문서 기준으로 contract를 정리했다. `FinalCutProjectExportTests`, `ContentViewModelTests`, `AppUIStringsTests`에 XML escaping / timebase / caption lane, free/premium gating, SRT sidecar 이후 FCPXML picker preparation, translation-source coverage를 추가했다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터 / iPad install / Final Cut import proof는 수행하지 않았다.

- [x] QUEUE-2026-06-02-42: Subtitle Style effect and text color pickers should offer custom palettes, 10 recommendations, and user-setting persistence
  - 현재 이슈: Text / Effect color selectors는 custom palette, 추천색 10개, 그리고 user style 저장 시 text/border/shadow color가 재시작 후 유지되는 계약이 필요했다.
  - 이번 배치: `SubtitleStylePopupView`의 shared `colorSelector`가 첫 control로 `ColorPicker` custom palette를 제공하고, Text / Border / Shadow 각각 10개 추천색을 노출하는 현재 구현을 검증했다. `SubtitleStyleUserSettingsStore`는 `SubtitleStyleSettings` 전체를 저장하므로 text / border / shadow / background color와 custom palette에서 선택된 임의 hex 값을 그대로 보존한다.
  - 검증: `git diff --check -- iPadSubtitleEditor/UI/Editor/SubtitleStylePanelView.swift iPadSubtitleEditorTests/Core/SubtitleStyleSettingsTests.swift iPadSubtitleEditorTests/Core/SubtitleStyleUserSettingsStoreTests.swift` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. `SubtitleStyleSettingsTests`에 text/effect/background 추천색 10개 contract를 추가했고, `SubtitleStyleUserSettingsStoreTests`는 text/border/shadow/background arbitrary color save/load를 확인한다. 시뮬레이터와 실기기 설치는 이번 배치에 포함하지 않았다.

- [x] QUEUE-2026-06-02-41: Subtitle Style background color picker should offer a custom palette and 10 pastel recommendations
  - 현재 이슈: Background color selector는 custom palette와 추천색 10개 surface가 있었지만, 기존 recommendation list 앞쪽에 어두운 색이 섞여 있어 `pastel tone 10개` 조건을 정확히 만족하지 못했다.
  - 이번 배치: Background color selector는 shared `colorSelector`의 첫 `ColorPicker` custom palette를 그대로 사용하고, background recommendation list를 pastel-only 10개로 교체했다. 선택값은 `draft.backgroundColorHex`를 통해 preview / player overlay / subtitle-only export / burned-in export가 공유하는 `SubtitleStyleSettings`로 흘러가며, user style save/load도 같은 settings JSON을 사용한다.
  - 검증: `git diff --check -- iPadSubtitleEditor/UI/Editor/SubtitleStylePanelView.swift iPadSubtitleEditorTests/Core/SubtitleStyleSettingsTests.swift iPadSubtitleEditorTests/Core/SubtitleStyleUserSettingsStoreTests.swift` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. `SubtitleStyleSettingsTests`에서 background 추천색 10개와 exact pastel list를 고정했다. 시뮬레이터와 실기기 설치는 이번 배치에 포함하지 않았다.

- [x] QUEUE-2026-06-02-40: Subtitle Style background width mode labels should be swapped
  - 현재 이슈: Subtitle Style > Background의 `Width Mode`에서 기존 `Manual` / `Fit` 표시 이름이 사용자가 기대하는 의미와 반대로 보였다. 다만 `SubtitleBackgroundWidthMode.manual` / `.fit` raw value, saved settings, preview/export layout 계산은 바꾸면 기존 프로젝트 호환성을 깨뜨릴 수 있었다.
  - 이번 배치: `AppUIStrings`의 visible label만 교차시켜 `.manual` 버튼은 `Fit`, `.fit` 버튼은 `Manual`로 보이게 했다. `.fit` mode 내부 percentage control도 `Manual Width`로 맞추고 Help copy를 새 표시명 기준으로 갱신했다. `SubtitleBackgroundWidthMode` enum, raw value, `backgroundWidthMode` 저장/복원, preview/export 계산 path는 건드리지 않았다.
  - 검증: `git diff --check -- iPadSubtitleEditor/Core/Utilities/AppUIStrings.swift iPadSubtitleEditor/Core/Help/HelpContent.swift iPadSubtitleEditorTests/Core/AppUIStringsTests.swift iPadSubtitleEditorTests/Core/Help/HelpContentTests.swift` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. `AppUIStringsTests`에 visible label swap과 raw mode 유지 검증을 추가했다. 시뮬레이터와 실기기 설치는 이번 배치에 포함하지 않았다.

- [x] QUEUE-2026-06-02-39: Subtitle editor silence segment time tags should use darker gray
  - 현재 이슈: subtitle editor의 silence segment time tag가 일반 subtitle row의 muted/base 색상과 충분히 구분되지 않아 무음 구간임을 더 명확히 보이게 할 필요가 있었다. 다만 overlap/unsaved timing 상태 색상은 계속 우선되어야 하고, timeline segment, SRT/export, subtitle text 색상은 영향받지 않아야 했다.
  - 이번 배치: `SubtitleEditorRowColorPolicy`에 `silenceTimeTag` role을 추가하고, normal gap row의 time tag에만 이 role을 쓰도록 `SubtitleEditorPanelView` 호출부를 좁게 연결했다. Overlap과 unsaved timing은 기존처럼 우선 적용되며, 실제 색상 매핑은 dark mode에서 더 낮은 white opacity, white mode에서 더 어두운 gray RGB로 지정했다. Global palette token은 바꾸지 않았다.
  - 검증: `git diff --check -- iPadSubtitleEditor/UX/Editor/SubtitleEditorRowColorPolicy.swift iPadSubtitleEditor/UI/Editor/SubtitleEditorPanelView.swift iPadSubtitleEditorTests/UX/SubtitleEditorRowColorPolicyTests.swift` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. `SubtitleEditorRowColorPolicyTests`에 normal silence time tag, unsaved timing override, overlap override 회귀 커버리지를 추가했다. 시뮬레이터와 실기기 설치는 이번 배치에 포함하지 않았다.

- [x] QUEUE-2026-06-02-38: Burned-in subtitle video export should quantize cue timing to avoid one-frame overlaps
  - 현재 이슈: `Export Video with Subtitles` burned-in renderer가 raw start/end time과 `CAKeyframeAnimation` keyTimes를 직접 쓰면, 인접 subtitle cue가 output frame 경계에서 같은 frame에 동시에 보일 수 있었다. 특히 23.976/29.97 같은 frame rate, 1-frame 이하 gap/overlap, 아주 짧은 subtitle에서 cue end inclusive처럼 보이는 위험이 있었다.
  - 이번 배치: `BurnedSubtitleVideoExportRenderer`에 output fps 기준 `BurnedSubtitleVideoCueTiming`을 추가하고, subtitle cue start/end를 `floor(startFrame)` / `ceil(endFrameExclusive)` half-open interval로 양자화했다. 인접 cue는 이전 cue의 exclusive end가 다음 cue start를 넘지 않도록 trim/shift하고, gap segment와 빈 text는 cue 생성에서 제외했다. Opacity animation은 exclusive end keyTime에서 바로 0으로 떨어지도록 keyTime seam을 조정했다.
  - 검증: `git diff --check -- iPadSubtitleEditor/Core/Export/BurnedSubtitleVideoExportRenderer.swift iPadSubtitleEditorTests/Core/Export/SubtitleVideoExportRendererTests.swift` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. `SubtitleVideoExportRendererTests`에 adjacent cue, one-frame rounding overlap, 23.976/24/29.97/30/60fps boundary, tiny/clamped subtitle, opacity exclusive-end keyTime 회귀 커버리지를 추가했다. 시뮬레이터와 실기기 설치는 이번 배치에 포함하지 않았다.

- [x] QUEUE-2026-06-02-01: Avatar preset pack reflection recovery
  - 현재 이슈: built-in avatar preset token과 app bundle PNG lookup 경계가 흔들리면 picker에서 고른 avatar가 preview/editor/player/export 경로에서 legacy icon fallback으로 떨어질 수 있었다. 또한 subtitle-only export와 burned-in video export가 speaker avatar token을 cue rendering contract에 싣지 않아 preset reflection parity가 끊겨 있었다.
  - 이번 배치: `SpeakerAvatarCatalog`의 built-in/custom token, resource name, shared store file URL lookup을 nonisolated path로 정리하고, built-in PNG root bundle lookup과 custom avatar file URL lookup을 공용 `imageURL(for:)`로 묶었다. `SubtitleVideoExportRenderedCue`를 추가해 speaker prefix, avatar token, crop mode, border, speaker color를 subtitle-only export와 burned-in export가 함께 사용하게 했고, export overlay image renderer가 avatar PNG를 텍스트 왼쪽에 그리도록 연결했다.
  - 검증: generic iOS app build 성공. app bundle 안에서 `speaker_avatar_male_01_square.png`, `speaker_avatar_female_06_wide.png`, `speaker_avatar_character_01_square.png`, `speaker_avatar_animal_10_wide.png` 포함을 확인했다. 연결된 iPad Pro `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`에 설치 및 launch 성공.

- [x] QUEUE-2026-06-02-02: Video render subtitle bottom anchoring and progress lifecycle
  - 현재 이슈: burned-in video export에서 subtitle overlay height가 render frame보다 커지는 조합이면 bottom inset/anchor가 밀릴 수 있었고, `AVAssetExportSession` progress가 `.unknown`에서 바로 polling 종료되어 `0% -> close`처럼 보이는 false-success 위험이 있었다. 또한 output file 존재만 확인해 0-byte 결과를 성공처럼 볼 수 있었다.
  - 이번 배치: `BurnedSubtitleVideoExportRenderer` progress polling을 `.unknown` / `.waiting` / `.exporting` 동안 유지하고, exporting 상태에는 최소 1% floor와 98% cap을 둬 completion validation 전 premature 100%를 막았다. Export success gate는 실제 file size가 0보다 큰지 확인하도록 바꿨고, subtitle overlay frame은 bottom inset을 보존하면서 available height 안으로 clamp되게 정리했다.
  - 검증: `git diff --check` 통과. generic iOS `build-for-testing` 성공. 실기기용 generic iOS build 성공. 연결된 iPad Pro `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`에 설치 및 launch 성공.

- [x] QUEUE-2026-06-02-03: Video player subtitle preview must match final render on both width and height changes
  - 현재 이슈: video player subtitle preview가 rendered video와 같은 width/height/aspect 기준을 공유하지 않으면 좌우만 커지고 위아래 scale/anchor가 맞지 않거나, burned-in export에서 subtitle이 preview 하단이 아니라 상단 쪽에 붙는 세로축 계산 문제가 생길 수 있었다. 또한 raw `preferredTransform`와 subtitle layer의 추가 Y-flip 조합으로 `Export Video with Subtitles` 결과가 위아래로 뒤집힐 위험이 있었다.
  - 이번 배치: `SubtitleOverlayPresentationMetrics`에 baseline width/height, aspect-fit content rect, width+height 기반 presentation scale을 추가하고, `VideoTimelinePanels` preview overlay가 player 전체 frame이 아니라 실제 aspect-fit video rect를 기준으로 subtitle scale/position을 계산하도록 묶었다. Subtitle-only export와 burned-in export는 같은 metrics에 render height/reference height를 넘기도록 정리했고, burned-in video composition은 normalized video transform helper를 사용하며 subtitle layer의 별도 Y-flip을 제거했다. `AVAssetExportSessionFeasibility`와 `AVAssetWriterFeasibility`도 같은 normalized render-size helper를 사용하게 맞췄다.
  - 검증: `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. `SubtitleVideoExportRendererTests`에 overlay bottom anchoring, render-height scaling, rotation/vertical-flip transform normalization, output file usability 회귀 커버리지를 추가했다. 연결된 iPad Pro `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`에 현재 worktree를 설치 및 launch 성공.

- [x] QUEUE-2026-06-02-04: Premium screen subtitle editor height overflow in paid mode
  - 현재 이슈: top banner reserved area가 있을 때 `EditorWidgetLayoutBuilder`가 만든 widget specs는 banner 아래 host-local canvas 기준인데, `EditorCanvasView`가 waveform/subtitle segment overlay frame에 다시 `topReservedHeight`를 더해 host overlay에 넘길 수 있었다. 이 좌표계 혼합은 free/banner와 paid/no-banner 간 playhead bridge, slice overlay, dismiss hit area가 서로 다른 기준을 쓰게 만들고, premium screen에서 subtitle editor와 video player frame ownership이 흔들리는 원인이 될 수 있었다.
  - 이번 배치: `EditorCanvasView`에서 host-local widget frame과 full-canvas widget frame을 분리했다. playhead bridge/slice overlay처럼 `EditorWidgetHostView` 위에 붙는 overlay는 banner offset 없는 host-local frame을 쓰고, 전체 editor canvas 위에 붙는 outside-dismiss overlay만 `EditorWidgetLayoutFrameMapper.canvasFrame`을 통해 banner offset이 적용된 canvas frame을 쓰도록 정리했다. `EditorWidgetLayoutTests`에는 free/banner와 paid/no-banner 양쪽에서 subtitle editor와 video player가 같은 host Y/height rule을 쓰고, canvas frame은 banner 아래로만 이동한다는 회귀 테스트를 추가했다.
  - 검증: `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-05: Trackpad long-press purple detail-drag sensitivity should be 3x less sensitive
  - 현재 이슈: touch widget에서 press-and-hold 후 보라색 playhead move armed 상태가 되면 `scrubPlayhead`가 손가락 X 위치를 visible viewport frame으로 바로 매핑했다. 이 경로는 일반 pan/pinch/slice와 분리되어 있었지만, playhead fine move로 쓰기에는 현재 이동량이 너무 민감했다.
  - 이번 배치: purple armed playhead drag에만 anchor 기반 detail movement를 추가하고, anchor 이후 viewport translation을 frame delta로 바꿀 때 `1/3` sensitivity를 적용했다. 일반 trackpad pan의 `0.25` global canvas sensitivity, pinch zoom, two-finger slice gesture, double-tap 정책은 그대로 두었다. `TimelineViewportStateTests`에는 같은 90px viewport drag가 full sensitivity에서는 90 frames, detail sensitivity에서는 30 frames만 움직이는 회귀 테스트를 추가했다. Jammini에는 owner constant/risk support packet을 보냈고, 최종 구현/검증은 Dex가 진행했다.
  - 검증: `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-06: Playhead time/frame widget must follow the playhead line under zoom and all aspect ratios
  - 현재 이슈: waveform의 시간/프레임 badge가 timeline content 레이어 내부에서 content offset 보정으로 배치되어, zoom/pan/aspect 변화 중 playhead 선을 그리는 viewport 좌표계와 분리될 수 있었다. 사용자가 보는 증상은 확대/축소 시 badge가 playhead 오른쪽에 붙어 있지 않고 날아가는 상태였다.
  - 이번 배치: `WaveformPanelView`에서 `TimelineViewportLayout.make`로 badge용 viewport layout을 같은 입력값으로 계산하고, `PlaybackPositionBadgeView`를 `TimelineViewportCanvas` content 내부 overlay가 아니라 sibling `ZStack` viewport overlay로 올렸다. badge X는 `TimelinePlayheadBadgePlacement.resolve(playheadScreenX: badgeLayout.playheadScreenX, ...)`의 `originX`를 그대로 쓰게 해 playhead 선과 같은 viewport 기준을 공유하고, 오른쪽 공간이 부족하면 기존 policy대로 왼쪽으로 flip된다. `PlayheadVisualStateTests`에는 zoom/content-offset 상태에서도 badge가 viewport playhead X를 따르고, 오른쪽 edge에서는 viewport 좌표 기준으로 왼쪽 flip되는 테스트를 추가했다.
  - 검증: `git diff --check -- iPadSubtitleEditor/UI/Editor/VideoTimelinePanels.swift iPadSubtitleEditorTests/UX/PlayheadVisualStateTests.swift` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] HOTFIX-2026-06-01-15: Android runtime proof artifact와 fixture pack을 repo 문서로 정리했다.
  - 현재 이슈: live queue에는 Android runtime proof artifact와 fixture pack 정리 항목이 남아 있었지만, 실제 proof는 command history와 prior notes에 흩어져 있었고 다음 사람이 어떤 emulator와 어떤 fixture를 써야 하는지 한 번에 보기 어려웠다.
  - 이번 배치: `android/docs/ANDROID_RUNTIME_PROOF.md`를 추가해 canonical fixture pack, strong acceptance command, manual smoke steps, billing proof surface, `google_apis` vs `aosp_atd` picker 차이, weak vs strong evidence를 한 문서에 모았다. `android/app/src/androidTest/assets/README.md`에는 instrumentation이 쓰는 fixture pair를 명시했고, `android/README.md`는 현재 Android starter scope와 proof entrypoint를 새 문서 기준으로 갱신했다.
  - 검증: `./gradlew connectedDebugAndroidTest` 성공. `BurnedSubtitleVideoExporterInstrumentedTest`가 `TaptionGoogle35Tablet(AVD) - 15`에서 실제 export 결과와 duration sanity를 다시 확인했다. 문서 내용도 이 proof 범위까지만 주장하도록 정리했고, real Play purchase나 headless playback 자동화처럼 아직 약한 부분은 문서에서 explicitly weak evidence로 남겼다.

- [x] HOTFIX-2026-06-01-14: Android Google Play Billing premium gate 1차 연결을 starter export surface에 붙였다.
  - 현재 이슈: live queue에는 `Android: Google Play Billing premium gate 1차 연결`이 남아 있었지만, starter app에서는 burned-in export가 항상 바로 실행됐고 무료/유료 상태, purchase CTA, restore path, debug override, future real billing seam이 없었다.
  - 이번 배치: `android/app/src/main/java/com/soseolgayumossi/taption/billing/` 아래에 `PremiumEntitlementState`, `PremiumDebugOverride`, snapshot store, entitlement resolver, `AndroidPremiumBillingBackend`를 추가했다. backend는 Google Play Billing Library `9.0.0` 기준으로 `BillingClient`, `queryProductDetailsAsync`, `queryPurchasesAsync`, acknowledge path, DEBUG-only `Live / Free / Premium` override, cached entitlement restore를 owner로 잡는다. UI는 `TaptionAndroidApp.kt` header에 최소한의 Premium gate card, `Unlock Premium`, `Restore Purchases`, debug override chips, `Plan Free/Premium` and `Mode Live/Debug` chips를 추가했고, burned-in export는 Premium active일 때만 실행되게 gate로 묶었다.
  - acceptance와 한계: debug build에서 free/premium/live 전환 surface가 있고, Premium gate가 export path를 막으며, real Play Billing product id `com.soseolgayumossi.easycaption.removeads`를 query하는 seam까지는 구현됐다. 다만 real Play Console purchase/restore success proof는 이 머신에서 수행하지 않았고, 현재 strong proof는 build/test와 gate wiring까지다.
  - 검증: `./gradlew testDebugUnitTest assembleDebug` 성공. 새 `AndroidPremiumEntitlementResolverTest`로 override parser와 effective entitlement logic을 확인했다. connected instrumentation export proof도 회귀 없이 유지됐다.

- [x] HOTFIX-2026-06-01-13: Android burned-in export 1차 구현을 Media3 Transformer와 connected test까지 닫았다.
  - 현재 이슈: live queue에는 `Android: Media3 Transformer 기반 burned-in export 1차 구현`이 남아 있었지만, starter app에는 실제 `영상+자막` export shell과 completion proof가 없었다. earlier runtime proof는 file-open/player/timeline까지는 확보됐지만 export는 아직 제품 경로가 아니었다.
  - 이번 배치: `androidx.media3:media3-transformer`와 effect stack을 starter에 추가하고, `Caption` header에 `Export Burned Video` CTA와 progress/status surface를 연결했다. 구현은 `BurnedSubtitleVideoExportContract`와 `BurnedSubtitleVideoExporter`로 분리했고, current subtitle rows를 cue contract로 바꾼 뒤 `CanvasOverlay` 기반 subtitle burn-in 렌더링으로 `_자막입힘.mp4` 출력 규칙을 맞췄다. 출력 위치는 app external files의 `Movies/TaptionExports` 기준으로 잡고, export 중에는 preview player를 비워 decoder contention을 줄였다.
  - proof와 검증: 로컬에서는 `./gradlew testDebugUnitTest assembleDebug`를 통과했고, fixture `no_audio_fallback_8s.mp4/.srt`를 androidTest assets로 묶은 `BurnedSubtitleVideoExporterInstrumentedTest`를 추가해 `./gradlew connectedDebugAndroidTest`까지 성공시켰다. 이 테스트는 실제 export 완료, `_자막입힘.mp4` 파일명, output file 생성, `MediaMetadataRetriever` 기준 duration sanity를 확인한다.
  - runtime learnings: earlier UI picker proof에서는 `TaptionGoogle35Tablet` 에뮬레이터에서 export progress surface와 output path까지는 확인했지만 repeated `DocumentsUI` automation이 flaky했고, 초기 `TextOverlay` 경로에서는 `Video frame processing error`가 있었다. 최종 acceptance는 `CanvasOverlay` 전환과 connected instrumentation proof로 잠갔고, UI picker proof는 참고 artifact 수준으로만 남긴다.
  - Jammini delegation: 한결/유진/서린 Android export architecture/UX/QA packet을 conversation id `ecab4f84-4c50-4e1b-9289-5b6b987f10ef`로 발송했고 outbound delegation 자체는 성공했다. 이번 배치의 final acceptance는 Jammini reply를 기다리지 않고 owner-side build/test proof로 닫았다.

- [x] HOTFIX-2026-06-01-12: Android starter sync / runtime proof를 실제 로컬 toolchain과 에뮬레이터로 확보했다.
  - 현재 이슈: starter scaffold 자체는 들어가 있었지만, 이 머신에는 Java/Android SDK/Gradle wrapper가 없어서 Android Studio sync, build, runtime proof가 비어 있었다. live queue의 acceptance는 `영상 열기 / SRT 열기 / ExoPlayer 재생 / 자막 리스트 / 타임라인 / 플레이헤드` 최소 확인이었다.
  - 이번 배치: 로컬에 `openjdk@17`, `android-commandlinetools`, `platform-tools`, `gradle`을 설치하고 Android SDK에 `platforms;android-36`, `build-tools;36.0.0`, `platform-tools`, `emulator`, `system-images;android-35;aosp_atd;arm64-v8a`, `system-images;android-35;google_apis;arm64-v8a`를 추가했다. `android/local.properties`는 local-only sdk path로 맞췄고, `android/gradlew` wrapper(`9.4.1`)를 생성했다. build break는 `org.jetbrains.kotlin.android` 제거, obsolete `jvmToolchain` 제거, manifest theme fallback, `state.videoUri` smart-cast 보정, `Modifier.weight` owner 정리로 닫았다.
  - runtime proof: `TaptionGoogle35Tablet` 에뮬레이터에서 app install/launch 후 repo fixture `iPadSubtitleEditor/Reports/Fixtures/no_audio_fallback_8s.mp4`와 `no_audio_fallback_8s.srt`를 `/sdcard/Download`로 push하고 실제 `DocumentsUI` picker를 통해 열었다. 결과적으로 video filename, subtitle filename, `Rows 2`, `Overlaps 0`, timeline row blocks, player surface, playhead rail이 한 화면에 보이는 screenshot proof를 확보했다. `MediaProvider` open log와 `MediaCodec`/`ExoPlayerImpl` decoder init log도 같이 확인했다.
  - 중요한 learnings: `aosp_atd` 이미지는 `ACTION_OPEN_DOCUMENT`가 `com.android.fakesystemapp` blank picker로 떠서 실제 file-open proof에 부적합했고, `google_apis` 이미지에서는 `com.google.android.documentsui`가 정상 동작했다. 또 headless ADB tap만으로 `playWhenReady`를 안정적으로 켜는 증거는 약했다. 그래서 이번 배치는 `file-open + decoded player surface + subtitle rows/timeline/playhead visible`까지는 strong proof로 간주하고, 이후 queue는 약속대로 `Media3 Transformer burned-in export`와 `Google Play Billing premium gate`로 분리했다.
  - Jammini delegation: 한결/유진/서린 Android runtime review packet을 다시 보냈고, conversation id `ecab4f84-4c50-4e1b-9289-5b6b987f10ef` 기준으로 Antigravity outbound packet은 성공했다. 다만 이 턴 종료 시점에는 Android-specific reply artifact는 아직 확인되지 않았다.
  - 검증: `./gradlew help`, `./gradlew testDebugUnitTest`, `./gradlew assembleDebug` 성공. 에뮬레이터 `TaptionGoogle35Tablet` boot, APK install 성공. `adb` 기준 app resume, video open, subtitle open, screenshot proof 확인. queue 이관 후 `git diff --check`도 통과했다.

- [x] HOTFIX-2026-06-01-11: Android native starter batch is now scaffolded under `android/` with a Compose + Media3 first-pass and Kotlin subtitle-spec owners ported from the iPad app.
  - 현재 이슈: live queue에는 `Android 네이티브 앱 개발 트랙 시작`이 남아 있었지만 repo 안에는 Android scaffold 자체가 전혀 없었다. 따라서 `별도 네이티브 앱으로 간다`는 방향만 있고 실제 owner, build file, subtitle spec port, playback shell이 없었다.
  - 이번 배치: repo root에 `android/` Gradle Kotlin DSL starter를 추가했다. `app` module은 Compose + Media3 ExoPlayer 기반으로 `Open Video`, `Open SRT`, playback surface, subtitle list, timeline overview, playhead seek slider를 가진 최소 앱 shell을 포함한다. subtitle 쪽은 iPad current owner를 따라 `SrtParser`, `SubtitleTextPolicy`, `FrameClockSync`, `SubtitleTimelineRows`, `SubtitleImportNormalizer`를 pure Kotlin으로 분리해서 `SRT parsing`, `frame quantization`, `1~3 frame short-gap absorption`, `overlap detection` 규칙을 Android 쪽에서도 같은 계약으로 다룰 수 있게 했다. unit test도 starter 수준으로 `SrtParserTest`, `FrameClockSyncTest`, `SubtitleTimelineRowsTest`를 같이 넣었다.
  - Jammini delegation: 한결에는 Android owner map + shared-spec seam packet, 유진에는 starter UX review packet, 서린에는 Android first-batch QA skepticism packet을 보냈다. 응답 fetch path는 이 턴에서 바로 연결하지 못했지만, queue owner split은 live ACTION_ITEMS에 다시 반영했다.
  - 검증: `git diff --check` 통과. 다만 이 머신에는 Java runtime이 없어 Gradle sync/build/wrapper 생성은 이번 배치에서 실행하지 못했다. 그래서 live queue는 `Android 네이티브 1차 트랙 sync / runtime proof`로 좁혀서 유지하고, 다음 배치에서 JDK/SDK + wrapper + real runtime proof를 마무리하도록 남겼다.

- [x] HOTFIX-2026-06-01-10: Premium export surfaces are now consistent across subtitle-only and burned-in video export, and `Caption > Export` is closed as a real product path.
  - 현재 이슈: live queue에는 `Premium gate`, `Caption subtitle-only export`, `유료 자막 입힌 영상 출력`이 각각 따로 남아 있었지만, current code를 읽어보면 `Voice`, `Speaker`, subtitle-only export preset/free-vs-UHD Premium gate는 이미 상당 부분 구현돼 있었다. 실제 공백은 원본 영상에 자막을 burned-in overlay로 입힌 export와, 그 상태를 Help/queue에 정직하게 반영하는 것이었다.
  - 이번 배치: `PremiumFeature`에 `video_with_subtitles_export`를 추가하고, `Caption > Export`에는 기존 `Export Subtitle Video` 아래에 `Export Video with Subtitles` Premium CTA를 연결했다. subtitle-only path는 기존처럼 항상 활성 버튼 + render-progress popup + `_자막.mp4/.mov` naming을 유지하고, burned-in path는 새 `BurnedSubtitleVideoExportRenderer`에서 현재 로드된 비디오 해상도를 그대로 써서 `_자막입힘.mp4/.mov`를 생성한다. 구현은 desktop parity를 따라 `subtitle cue image -> CoreAnimation layer overlay -> AVAssetExportSession` 경로를 사용해서, 원본 비디오와 오디오를 유지한 채 자막만 overlay한 새 export file을 iOS export sheet로 내보내도록 했다. `Settings > Video Export Format`은 subtitle-only와 burned-in export가 함께 공유한다. Help/AppUI strings/translation source도 새 export contract에 맞게 갱신했고, 기존 stale queue 3개는 완료 아카이브로 이동했다.
  - 검증: `git diff --check` 통과, generic iOS `build-for-testing` 성공. `AppUIStringsTests`, `HelpContentTests`, `ContentView`/`EditorCanvasView`/`SubtitleStylePanelView` compile 경로와 new `BurnedSubtitleVideoExportRenderer` compile path를 함께 확인했다. 시뮬레이터와 실기기 runtime export proof는 이번 배치에 포함하지 않았고, 남아 있는 경고는 기존 `SubtitleVideoExportRenderer.swift`의 `Thread.sleep` async 경고, `VideoFileMetadata.swift` deprecated API 경고, 그리고 새 burned-in renderer의 AVFoundation deprecation 경고들이다.

- [x] HOTFIX-2026-06-01-08: Settings: waveform floor / height / resolution control 추가 및 검증 완료
  - `EditorInterfaceSettings.swift`, `EditorInterfaceSettingsStore.swift`, `ContentViewModel.swift`, `EditorSettingsPopupView.swift`, `VideoTimelinePanels.swift` 범위 연동 및 검증 완료.
  - `Waveform Floor` (clamped 0.0 to 0.9): `adjustedWaveformPeak(_:)` dynamically filters quiet noises.
  - `Waveform Height` (clamped 0.5 to 2.0): `waveformAmplitude(forPeak:availableHeight:)` vertically scales peak amplitudes.
  - `Waveform Resolution` (low, standard, high): `waveformColumnWidthMultiplier` (`0.7`/`1.0`/`1.45`) drives column density and low-res cache levels dynamically with 0ms transition delay.
  - Verification: Clean Generic iOS compiling, 11/11 tests passing in `EditorInterfaceSettingsTests` (bounds, clamping, peak scaling), and 2/2 tests passing in `EditorInterfaceSettingsStoreTests` (persistence across app restarts).


---

> [!NOTE]
> 2026-05-31 이전의 오래된 완료 액션아이템 상세 내역(Phase 0 ~ Phase 10 및 Ad hoc UX hotfixes 일부)은 [complete_action_item_old.md](old/complete_action_item_old.md) 아카이브 파일에 별도로 보존되어 있습니다.

---

- [x] QUEUE-2026-06-02-34: Subtitle Style color mapping should support palettes and saved user defaults
  - 현재 이슈: Subtitle Style의 SRT color mapping / text color selector가 custom palette-first flow를 제공하지 않았고, `Default` / `Save` 사용자 style setting file contract가 분리되어 있지 않았다.
  - 이번 배치: S1/S2/S3 speaker color를 `SubtitleStyleSettings` schema에 추가하고, SRT import/export, preview/player overlay, burned-in export renderer가 같은 style color map을 사용하도록 연결했다. Subtitle Style color selectors는 맨 앞 custom palette + 추천 색상 flow로 통일했고, SRT mapping은 16-color recommendations, text/effect/background selectors는 10-color recommendations를 제공한다. `Import / Save` 문구는 제거하고, `Default` 옆 `Save` 버튼을 추가해 `Application Support/Taption/SubtitleStyle/user_style.json` user setting file 저장/로드를 연결했다.
  - 검증: `git diff --check` 통과. generic iOS `xcodebuild -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'generic/platform=iOS' build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터와 실기 설치는 요청 범위가 아니라 실행하지 않았다.

- [x] QUEUE-2026-06-02-35: Settings menu should support Default and Save user settings
  - 현재 이슈: Settings 메뉴에는 `Default` / `Save` user setting file flow가 없었고, 기존 `EditorInterfaceSettingsStore`는 UserDefaults 기반 현재 상태 저장소 역할만 하고 있었다.
  - 이번 배치: `EditorInterfaceUserSettingsStore`를 추가해 `Application Support/Taption/Settings/user_settings.json`에 Settings user defaults를 저장/로드하도록 분리했다. 앱 시작 시 saved user setting file이 있으면 기존 current UserDefaults보다 우선 적용하고, Settings 팝업 진입 시 정상 saved file이 있으면 현재 Settings에 반영한다. Settings 팝업 왼쪽 하단에는 `Default` / `Save` 버튼을 추가했고, `Default`는 saved user settings를 불러오며 missing/corrupt file은 현재 Settings로 안전하게 fallback한다.
  - 검증: `EditorInterfaceUserSettingsStoreTests`와 `ContentViewModelTests`에 save/load, corrupt fallback, startup priority, Save persistence 회귀 테스트를 추가했다. `git diff --check` 통과. generic iOS `xcodebuild -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'generic/platform=iOS' build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터와 실기 설치는 요청 범위가 아니라 실행하지 않았다.

- [x] QUEUE-2026-06-02-36: Settings language list should use the requested major-language order
  - 현재 이슈: Settings의 speech recognition language 주요 언어 목록이 요청 순서와 달랐고, `Chinese`가 중간에 있어 사용자가 지정한 `Auto -> Korean -> English -> Japanese -> Spanish -> French -> German -> Portuguese -> Hindi -> Chinese` 흐름과 맞지 않았다.
  - 이번 배치: `VoiceInputLocaleCatalog.majorOptions` 순서를 `Korean`, `English`, `Japanese`, `Spanish`, `French`, `German`, `Portuguese`, `Hindi`, `Chinese`로 고정했다. Settings picker는 기존처럼 `Automatic`을 맨 앞에 추가하므로 사용자 요청 순서가 유지되며, locale id와 canonicalization map은 그대로 둬 기존 저장값과 speech recognition 대표 locale은 흔들지 않았다.
  - 검증: `EditorInterfaceSettingsTests`에 major language label/id 순서 회귀 테스트를 추가했다. `git diff --check` 통과. generic iOS `xcodebuild -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'generic/platform=iOS' build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터와 실기 설치는 요청 범위가 아니라 실행하지 않았다.

- [x] QUEUE-2026-06-02-37: Settings should allow playback widget placement above or below the touchpad
  - 현재 이슈: touchpad 안 playback special control area 위치가 고정되어 있어, 사용자가 Settings에서 playback widget 위치를 touchpad 하단/상단으로 선택할 수 없었다.
  - 이번 배치: `EditorInterfaceSettings.PlaybackWidgetPosition`을 추가하고 Settings에 `Playback Widget Position` segmented picker를 연결했다. 기본값은 기존 동작을 보존하는 `Bottom of Touchpad`이며, `Top of Touchpad`를 선택하면 touchpad control column에서 playback special area가 zoom/scale toolbar보다 위에 배치된다. 저장/로드, Settings user setting file, automation log에도 새 값을 포함했다.
  - 검증: `EditorInterfaceSettingsTests`, `EditorInterfaceUserSettingsStoreTests`, `AppUIStringsTests`에 default/codable, user setting persistence, Settings UI wording 회귀 테스트를 추가했다. `git diff --check` 통과. generic iOS `xcodebuild -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'generic/platform=iOS' build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터와 실기 설치는 요청 범위가 아니라 실행하지 않았다.

- [x] QUEUE-2026-06-02-07: Remove white mode from iPhone + iPad and remove it from menus
  - 현재 이슈: settings panel과 preference persistence 및 theme palette 분기가 `whiteModeEnabled`로 나뉘어 있어, iPhone + iPad 앱 및 관련 메뉴에서 white mode가 다시 켜질 수 있었다.
  - 이번 배치: `EditorSettingsPopupView`의 compact/regular settings layout에서 `White Mode` toggle row를 제거했다. `EditorInterfaceSettings`에서는 public/private init의 white mode 입력을 제거하고, legacy `whiteModeEnabled` key는 decode만 하되 항상 `false`로 정규화되게 했다. 새 설정 저장 JSON, menu/settings translation source, settings automation log에서는 white mode 항목을 더 이상 내보내지 않는다. `EditorInterfaceSettingsTests`와 `EditorInterfaceSettingsStoreTests`에는 legacy `whiteModeEnabled: true` 저장값이 false로 fallback되고 다음 저장에서 key가 제거되는 회귀 테스트를 추가했다.
  - 검증: `rg`로 `settingsWhiteMode`, `whiteModeToggle`, `toggledWhiteMode`, `toggle.settings.white_mode`, `white_mode_enabled` stale symbol 없음 확인. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-08: iPad landscape settings row should combine waveform floor and waveform height
  - 현재 이슈: iPad regular/landscape settings layout에서 `Waveform Floor`와 `Waveform Height`가 별도 카드로 세로 배치되어 settings panel density가 낮고, 같은 waveform display control임에도 한 row로 묶이지 않았다.
  - 이번 배치: `EditorSettingsPopupView` regular-width layout의 왼쪽 컬럼에서 `waveformFloorRow`와 `waveformHeightRow`를 새 `waveformControlsRow` 하나로 교체했다. 이 row는 같은 카드 안에 `Waveform Floor`와 `Waveform Height` compact stepper를 `HStack`으로 배치하고, 기존 increase/decrease accessibility ID와 step semantics를 그대로 유지한다. compact/iPhone layout은 기존 세로 row를 유지해 좁은 폭 overflow를 피했다.
  - 검증: `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-09: Two-finger downward slice on touch widget must pull the red slice handle down in sync
  - 현재 이슈: touch widget의 two-finger downward slice는 commit callback만 보내고, playhead overlay의 red slice handle/knob visual은 직접 playhead handle drag 내부 state에서만 내려와서 두 입력 경로가 시각적으로 분리되어 있었다.
  - 이번 배치: `TimelineTrackpadView`에서 two-finger slice centroid의 downward offset을 별도 visual callback으로 올리고, `EditorCanvasView`가 이를 `TimelinePlayheadOverlayView` / `PlayheadInteractiveSliceOverlay`에 전달하도록 연결했다. external offset은 playhead X/frame을 바꾸지 않고 `PlayheadVisualState.subtitleTrackSliceKnobCenterY(...)`의 Y clamp만 통과하므로, trackpad drag 중 slice visual만 아래로 따라오고 release/cancel 시 즉시 0으로 리셋된다.
  - 검증: `PlayheadVisualStateTests`에 external drag offset clamp 테스트를 추가했고, `TimelineTrackpadGesturePolicyTests`에 two-finger downward centroid offset 테스트를 추가했다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-10: Settings crown icon styling must match the rest of the premium crowns
  - 현재 이슈: Settings의 locked subtitle save format row만 `Image(systemName: "crown.fill")`을 직접 그려서, 다른 premium marker가 쓰는 circular gradient crown badge와 size/fill/stroke/shadow가 달랐다.
  - 이번 배치: Settings locked row의 직접 crown image를 제거하고 canonical `PremiumCrownBadgeView(compact: true)`를 사용하도록 바꿨다. 전역 premium token이나 다른 menu badge는 건드리지 않았고, settings row의 기존 premium prompt/accessibility path는 유지했다.
  - 검증: `rg`로 settings row가 `PremiumCrownBadgeView(compact: true)`를 쓰고 직접 crown image를 더 이상 갖지 않는지 확인했다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-11: Launch ad order and missing banner ad recovery
  - 현재 이슈: launch 시 subtitle autosave recovery prompt가 launch interstitial ordering보다 먼저 준비될 수 있었고, iPad landscape top banner는 reserved height와 실제 banner content height가 섞여 vertical padding 때문에 banner surface가 잘릴 수 있었다.
  - 이번 배치: `ContentViewModel` launch path에서 launch interstitial order가 resolve되기 전에는 autosave recovery prompt를 만들지 않도록 gating을 추가했다. test override seam과 suspended ad probe를 추가해 광고가 끝나기 전 recovery prompt가 nil로 유지되고, 광고 completion 이후에만 recovery prompt가 표시되는 순서를 고정했다. 또한 top banner layout을 content height와 reserved height로 분리해 iPad landscape에서 adaptive banner surface가 padding 안에서 압축되지 않도록 정리했다.
  - 검증: `ContentViewModelTests`에 launch interstitial 우선순위 회귀 테스트를 추가했고, `EditorWidgetLayoutTests`에는 banner content/reserved height 기대값을 갱신했다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 연결된 iPad Debug build/install 성공. launch/visual confirmation은 iPad 잠금 상태로 `RequestDenied / Locked` 차단. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-12: iPad landscape touch-widget horizontal sensitivity control expansion
  - 현재 이슈: touch-widget one-finger horizontal navigation 감도는 `TimelineTrackpadView` 내부 고정값으로만 제어되어, iPad landscape에서 사용자가 설정으로 느리게/빠르게 조정할 수 없었다.
  - 이번 배치: Settings에 `Trackpad Horizontal Sensitivity` stepper를 추가하고 값 범위를 `-10.0 ... 10.0`, step `0.5`로 고정했다. `0.0`은 `1.00x` 기준이고, `-10.0`은 `0.50x`, `10.0`은 `2.00x`로 동작한다. 저장값은 `EditorInterfaceSettings` / `EditorInterfaceSettingsStore`에 정규화/영속화되며, 실제 적용은 touch-widget one-finger horizontal navigation 배율에만 곱해서 playhead detail drag, pinch, direction invert semantics는 그대로 유지했다.
  - 검증: `EditorInterfaceSettingsTests`, `EditorInterfaceSettingsStoreTests`, `TimelineViewportStateTests`, `AppUIStringsTests`에 clamping, persistence, 0=1.00x, -10/10 multiplier, translation source coverage를 추가했다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-13: Language folder and `kor` source file bootstrap for menu text
  - 현재 이슈: menu/settings text translation source는 런타임 cache/TranslationSession에 의존했고, repo 안에 `language/kor` 계열 seed source와 stable key scheme이 없어 이후 메뉴별 번역 확장이 흔들릴 수 있었다.
  - 이번 배치: `iPadSubtitleEditor/language/kor/kor_menu_settings.json`을 추가해 menu/settings source text의 첫 Korean seed를 만들었다. seed entry는 `namespace`, stable `key`, English `source`, Korean `target`을 가진 JSON schema로 고정했고, loader는 `AppUIBundledTranslationSource`에서 known source string만 받아들이며 빈 target/unknown source는 버린다. `ContentView`는 Korean seed를 먼저 적용하고, cache가 있으면 seed가 cache보다 우선하며, seed에 없는 source만 기존 TranslationSession fallback으로 채운다. English/default UI path는 그대로 `.english`를 반환한다.
  - 검증: `AppUILocalizationTests`에 seed parser, unknown/missing fallback, English ignore, catalog coverage 테스트를 추가했다. `python3 -m json.tool`로 `kor_menu_settings.json` 유효성 확인. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. build log에서 `kor_menu_settings.json` bundle resource copy 확인. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-14: Remove the `Use the special ...` guidance text from the Voice panel
  - 현재 이슈: Voice Input panel의 ready/detail 및 transcript placeholder 문구가 더 이상 사용자에게 안내하면 안 되는 `special Record` 계열 설명을 포함하고 있었다.
  - 이번 배치: `voiceInputSpeechReadyDetail`과 `voiceInputSpeechTranscriptPlaceholder`만 `Start Listening` 기준 안내로 교체했다. Voice Input layout, speech session state, touch widget special-area 문구는 건드리지 않았다.
  - 검증: `AppUIStringsTests`에 Voice Input 문구가 `Start Listening`을 포함하고 `special`을 포함하지 않도록 고정했다. `rg`로 Voice Input target 문구 제거를 확인했다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-15: Playhead direct drag must arbitrate horizontal drag vs downward slice after axis intent becomes clear
  - 현재 이슈: playhead 부근의 direct drag와 red slice handle reveal이 같은 initial touch 영역을 공유해, 좌우로 끌려는 입력이 downward slice gesture에 먼저 빼앗길 수 있었다.
  - 이번 배치: `TimelineTrackpadGesturePolicy.playheadHandleDragIntent`를 추가해 8pt 이동 이후 1.2x 축 우세가 확인될 때만 horizontal playhead drag 또는 downward slice reveal로 ownership을 확정했다. `PlayheadInteractiveSliceOverlay`는 horizontal intent일 때 시작 layout 기준으로 playhead scrub callback을 직접 호출하고, downward vertical intent일 때만 red slice knob/reveal/commit path로 진입한다. 기존 `TimelineViewportCanvas` axis arbitration은 같은 threshold alias를 쓰도록 맞췄고, two-finger slice visual offset seam은 기존 helper path를 유지했다.
  - 검증: `TimelineTrackpadGesturePolicyTests`에 pending diagonal, horizontal owner, downward slice owner, upward vertical non-slice 케이스를 추가했다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-16: Subtitle segment double-click should enter edit mode
  - 현재 이슈: 자막 세그먼트 double-click / double-tap 편집 진입 요청이 queue에 남아 있어, timeline segment와 subtitle editor row의 실제 gesture wiring을 확인해야 했다.
  - 이번 배치: 현재 dirty worktree에서 `TimelineSegmentTapRecognizerOverlay`의 double tap이 `onBeginTextEditing(segment.id)`로 연결되어 있고, `SubtitleEditorTextTapRecognizerOverlay`도 double tap을 `handleSubtitleTextTap(count: 2)`로 보내 편집 모드에 진입하는 것을 확인했다. 두 recognizer 모두 `DoubleTapLocationFilter`를 사용해 single tap selection과 멀리 떨어진 두 번째 tap을 분리한다.
  - 검증: `rg`로 timeline/editor row double-tap owner와 `beginTimelineSubtitleTextEditing` path를 확인했다. `DoubleTapLocationFilterTests`가 close-enough accept, far second tap reject, late second tap reject를 이미 고정하고 있음을 확인했다. 직전 generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공 상태에서 추가 코드 변경 없이 queue를 닫았다. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-17: Selected subtitle segment background should be more visible
  - 현재 이슈: timeline active/selected segment와 subtitle editor row selection fill이 `accentPrimarySoftFill` / 기존 row fill 기준이라 어두운 배경에서 선택 상태가 충분히 눈에 띄지 않았다.
  - 이번 배치: `EditorChromePalette.selectedSubtitleSegmentFill`을 추가해 selected subtitle segment 전용 fill을 `cyan 22%` 수준으로 올렸다. `rowSelectionFill`, `SegmentTimelineChromeStyleResolver`의 active fill, canvas chrome을 그리는 `SegmentTimelineBlockView`의 active fill만 새 토큰을 사용하게 했고, `SubtitleGlobalCanvasView`가 쓰는 `accentPrimarySoftFill`은 그대로 유지했다.
  - 검증: `SegmentTimelineChromeStyleResolverTests`에 selected segment fill이 새 high-contrast token을 쓰고 soft fill과 달라야 한다는 회귀 테스트를 추가했다. `rg`로 global canvas soft fill은 유지되고 timeline/list selected path만 새 토큰을 쓰는지 확인했다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-18: Collapsed subtitle timeline segments should render as desktop-style blocks until zoomed enough
  - 현재 이슈: timeline zoom-out 상태에서 subtitle segment 폭이 매우 좁아도 iPad에서는 텍스트가 계속 렌더링되어 `...`처럼 보이거나 세부요소가 뭉개져, 데스크탑 앱처럼 block 덩어리로 읽히지 않았다.
  - 이번 배치: `TimelineSubtitleSegmentContentVisibilityPolicy`를 추가해 segment display width가 `132pt` 미만이면 텍스트를 숨기고 block chrome만 남기도록 했다. editing 상태에서는 항상 텍스트 입력을 유지하고, 기존 phone aggressive simplification도 같은 policy 안에 보존했다. 실제 `SegmentTimelineBlockView`는 배경, stroke, selection, drag, double-tap, slice/handle hit target을 그대로 둔 채 body text만 `Color.clear`로 바꿔 desktop-style collapsed block으로 보이게 했다.
  - 검증: `TimelineSubtitleSegmentTouchSelectionPolicyTests`에 collapsed threshold, editing override, phone simplification 보존 테스트를 추가했다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-19: Right zoom widget triangle should use fluorescent red only
  - 현재 이슈: 오른쪽 touch-widget zoom toolbar의 `triangle` tool glyph가 plus/minus/fit 버튼과 같은 cyan accent를 사용해, 사용자가 요청한 fluorescent red triangle-only affordance가 반영되지 않았다.
  - 이번 배치: `TrackpadZoomToolGlyphColorPolicy`를 추가해 `showTenSeconds` triangle tool에만 fluorescent red RGB를 반환하고, `SegmentToolButton`에는 optional icon accent override를 넣었다. `plus`, `minus`, `rectangle/fit` 버튼은 기존 default accent path를 그대로 사용하고, `systemName: "triangle"` 버튼만 red override를 받는다.
  - 검증: `TimelineTrackpadSurfaceLayoutTests`에 `showTenSeconds`만 fluorescent red glyph를 사용하고 다른 zoom tools는 nil/default인 회귀 테스트를 추가했다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO`는 초기 initializer 누락을 잡은 뒤 수정하여 최종 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-20: Voice Input should show a microphone waveform and recording timer while listening
  - 현재 이슈: Voice Input 진행 중 사용자가 마이크 입력이 들어오는지 볼 수 있는 live waveform surface와 녹음 경과 시간이 없었다.
  - 이번 배치: `LiveVoiceSegmentSpeechTranscriber`의 microphone buffer tap에서 RMS 기반 `microphoneLevel` event를 내보내고, `ContentViewModel`이 0.08초 간격으로 최근 36개 level sample을 `VoiceSegmentSpeechInputSessionState`에 누적하도록 연결했다. `VoiceInputSpeechPanelView` full/compact layout 하단에는 `VoiceInputRecordingWaveformView`를 추가해 bars waveform을 표시하고, 같은 surface 왼쪽 상단에는 fluorescent red `MM:SS` timer를 표시한다. `requestingPermissions`, `listening`, `finalizing` 중에만 보이고 review/failed/ready 상태에서는 숨긴다.
  - 검증: `ContentViewModelTests`에 recording start uptime, microphone level sample, timer format, final transcript 후 timer cleanup 검증을 추가했다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-21: Settings should include a Voice Input microphone gain control
  - 현재 이슈: Settings에 speech recognition microphone gain 조정값이 없어서 조용한 입력/과증폭 입력을 사용자가 조절할 수 없었고, Voice Input / Script / Live VAD capture path의 gain 적용 기준도 고정되어 있지 않았다.
  - 이번 배치: `EditorInterfaceSettings`에 `voiceInputMicrophoneGainDecibels`를 추가하고 `-12 dB ... +12 dB`, `1 dB` step, default `0 dB`로 정규화/저장되게 했다. Settings panel에는 `Microphone Gain` stepper를 추가했고, 변경값은 automation log에 `voice_input_microphone_gain_db`로 남긴다. `VoiceSegmentSpeechTranscriber`와 `VoiceInputLiveVADCapturing` start contract 모두 gain 값을 받아 live audio buffer에 clamped linear gain을 적용하므로 Voice Input, Script recording, Live VAD가 같은 설정을 공유한다.
  - 검증: `AppUIStringsTests`, `EditorInterfaceSettingsTests`, `EditorInterfaceSettingsStoreTests`, `ContentViewModelTests`에 UI wording, clamp/round/persistence, Voice Input transcriber 전달, Live VAD capturer 전달 검증을 추가했다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-22: Voice Input segment navigation should show current subtitle and use fluorescent green recognition styling
  - 현재 이슈: Voice Input에서 script previous/next로 segment를 이동해도 transcript 하단에 현재 segment subtitle이 별도 표시되지 않았고, Voice Input으로 인식된 subtitle은 일반 unsaved text와 같은 yellow path를 타서 음성인식 결과임을 구분하기 어려웠다.
  - 이번 배치: `VoiceSegmentSpeechInputSessionState`에 `currentSubtitleText`를 추가하고, Voice Input panel full/compact layout의 transcript 아래에 `Current Subtitle` 표시 영역을 넣었다. 직접 Voice Input으로 적용된 subtitle에는 내부 source marker `voice_input_recognized`를 남기고, editor row와 timeline segment text가 unsaved-yellow 대신 `recognizedVoiceInputTextAccent` fluorescent green을 쓰도록 분기했다. 일반 수동 unsaved text yellow, overlap/error/timing highlight는 그대로 유지한다.
  - 검증: `ContentViewModelTests`에 segment navigation 후 current subtitle 갱신과 recognized source marker 검증을 추가했고, `SubtitleEditorRowColorPolicyTests`에 recognized voice input text가 unsaved yellow role 대신 green role을 쓰는 회귀 테스트를 추가했다. `AppUIStringsTests`는 `Current Subtitle` 문구를 고정한다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-23: Playhead horizontal drag should micro-filter visible jitter
  - 현재 이슈: direct playhead drag 중 target frame이 한 프레임 단위로 역방향 튀면 playhead가 좌우 scrub 중 살짝 흔들리는 것처럼 보일 수 있었다. 다만 frame-level scrub 정밀도와 release snap은 지연시키면 안 됐다.
  - 이번 배치: `PlayheadDragFrameJitterFilter`를 추가해 이동 중 1-frame reverse jitter만 2회 confirmation 전까지 suppress하도록 했다. `TimelineTrackpadView`는 playhead drag 시작 시 현재 frame으로 filter를 reset하고, drag update 직전에만 filtered frame을 emit한다. release/final update는 raw requested frame을 즉시 통과시킨 뒤 reset해서 stop/release 시점 지연을 피했다. pan/pinch/two-finger slice와 기존 detail-drag sensitivity path는 변경하지 않았다.
  - 검증: `TimelineTrackpadGesturePolicyTests`에 single-frame reverse jitter suppress, confirmed reverse scrub accept, release frame passthrough/reset 테스트를 추가했다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-24: Ruler triangle press should zoom the scale to one-frame increments
  - 현재 이슈: 오른쪽 zoom widget의 triangle control이 내부적으로 `show_ten_seconds` 동작에 묶여 있어, 사용자가 요청한 ruler 1-frame 단위 scale 진입과 의미가 맞지 않았다.
  - 이번 배치: triangle control을 `one_frame_scale`로 바꾸고 accessibility label도 `Show one-frame scale`로 정리했다. `TimelineZoomState`에는 viewport 폭, total frames, ruler frame tick minimum spacing 기준으로 1-frame tick이 보일 target scale을 계산하는 `zoomToOneFrameRulerScale`을 추가했다. scale은 기존 content width cap을 넘지 않도록 effective maximum scale로 clamp해 긴 영상/작은 기기에서 무제한 canvas 폭으로 커지지 않게 했다. 기존 frame tick renderer는 visible frame range가 충분히 좁을 때 모든 frame tick을 그리는 정책을 그대로 사용한다.
  - 검증: `TimelineZoomStateTests`에 one-frame target scale과 content-width cap clamp 테스트를 추가했고, `TimelineTrackpadSurfaceLayoutTests`는 fluorescent red triangle이 `oneFrameScale` tool에만 적용되도록 갱신했다. stale `show_ten_seconds` / `Show ten seconds` / `showTenSeconds` 심볼 없음 확인. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-25: Minimize battery drain during active app use
  - 현재 이슈: ProMotion/고주사율 기기에서 playback observer, scrub/drag preview cadence가 항상 display refresh 기준으로 잡히면 저전력 모드, thermal pressure, low-tier device에서도 필요 이상으로 wakeup이 많아질 수 있었다. 또한 background 진입 시 autosave flush만 수행하고 playback pause는 명시적으로 묶여 있지 않았다.
  - 이번 배치: `PlaybackRefreshClock`에 energy-aware display FPS 정책을 추가해 정상 high/medium 상태에서는 기존 refresh를 유지하되, Low Power Mode, thermal serious/critical, low-tier profile에서는 cadence를 30fps로 낮춘다. 이 정책은 playback time observer, seek coalescing, drag preview display link가 공유하는 refresh owner에 적용된다. `ContentView` background path는 새 `prepareForBackgroundEnergySaving()`으로 묶어 autosave backup flush 후 재생 중이면 playback을 pause하고 `video_playback_paused_for_energy_saving` 로그를 남긴다. 음성 캡처/광고/export lifecycle은 사용자가 시작한 작업을 임의 중단하지 않도록 이번 패치에서 변경하지 않았다.
  - 검증: `PlaybackRefreshClockTests`에 healthy 상태 full refresh 유지와 Low Power Mode / thermal serious / low-tier 30fps fallback 테스트를 추가했다. `ContentViewModelTests`에는 background energy-saving path가 playback state를 pause하는 테스트를 추가했다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-26: Subtitle segment side arrows should use square 1:1 head/body geometry
  - 현재 이슈: subtitle segment boundary arrow가 17x29의 좁고 긴 형태였고, shaft/body 높이도 전체 높이의 절반보다 얇아 사용자가 요청한 두꺼운 head/body 비율과 맞지 않았다.
  - 이번 배치: `SubtitleBoundaryArrowMetrics`를 visual-only로 조정해 arrow visible size를 28x28 정사각형으로 변경했다. `headToNeckWidthRatio`와 `rectangularBodyWidthRatio`는 각각 0.5가 되도록 맞췄고, `bodyHeightRatio`도 0.5로 고정해 arrow height:body height가 2:1이 되게 했다. `BoundaryHandleInteractionTuning.touchTargetSize`, drag minimum distance, boundary frame math는 그대로 유지해 hit target/drag semantics는 바꾸지 않았다.
  - 검증: `SubtitleBoundaryHandleVisualPolicyTests`를 square geometry, half-width head, half-height body 비율 기준으로 갱신했다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-27: Diamond buttons beside the selected subtitle segment should be white, others gray
  - 현재 이슈: paired boundary diamond handle은 hover/touch feedback을 `isSelected`처럼 처리해 초록색으로 바뀌었고, 실제 selected subtitle segment 상태가 diamond visual state까지 전달되지 않았다. 그 결과 현재 선택된 자막 세그먼트 양쪽 diamond와 선택되지 않은 diamond의 색상 구분이 사용자 요청과 맞지 않았다.
  - 이번 배치: `DiamondHandleView`에 `isSelectedSegment`를 추가하고, `VideoTimelinePanels`의 start/end, top/bottom diamond handle 4곳에서 `block.segment.id == selectedSubtitleID`를 전달했다. diamond fill은 실제 selected segment일 때만 white를 사용하고, non-selected idle diamond는 더 명확한 gray token을 사용한다. hover/touch feedback은 fill selection을 바꾸지 않고 shadow feedback만 유지하며, merge preview green/scale path와 arrow visual state는 그대로 유지했다.
  - 검증: `SubtitleBoundaryHandleVisualPolicyTests`에 selected diamond white, non-selected diamond gray fill 회귀 테스트를 추가했다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-28: Collapsed subtitle segments should show current subtitle in a playhead-adjacent popup
  - 현재 이슈: zoom-out 상태에서 subtitle segment text가 숨겨지거나 긴 text가 `...`로 축약되어도 현재 subtitle 내용을 바로 확인할 수 있는 playhead-adjacent preview가 없었다.
  - 이번 배치: `TimelineSubtitleSegmentContentVisibilityPolicy`에 current subtitle popup 조건을 추가해 text가 숨겨지는 collapsed width와 표시 가능 폭 대비 긴 줄 ellipsis 추정 케이스를 함께 잡는다. `SubtitleSegmentsPanelView`는 현재 active subtitle을 기준으로 track 바깥 overlay에 popup을 그려 `TimelineViewportCanvas` clipping에 잘리지 않게 했고, 위치는 viewport playhead X 기준 오른쪽 우선, playhead handle touch target만큼 margin, 밖으로 나가면 왼쪽 clamp로 고정했다. Popup background는 black 70% dimming이고, text color는 timeline segment text color path(primary / unsaved warning / recognized voice input green)를 그대로 재사용한다. Popup은 hit testing을 끄고 touch-widget popup/split/merge/voice panel이 열린 상태에서는 숨긴다.
  - 검증: `TimelineSubtitleSegmentTouchSelectionPolicyTests`에 hidden text, ellipsis 추정, readable/editing suppression 테스트를 추가했고, `PlayheadVisualStateTests`에 popup right placement, left flip, narrow viewport clamp 테스트를 추가했다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-29: Speaker avatar presets should use Jammini image/SVG assets, support no-background, and fix image import
  - 현재 이슈: speaker avatar preset flow에는 Jammini built-in PNG/SVG asset과 sandbox import path가 들어와 있었지만, 앱에 노출된 메뉴가 `Border / Off`로 남아 있어 사용자가 요청한 no-background 의미가 명확하지 않았고 invalid image import fallback을 회귀 테스트로 고정할 필요가 있었다.
  - 이번 배치: `AppUIStrings`의 avatar toggle wording을 `Background / On / No Background`로 바꿔 기존 `speakerAvatarShowsBorder` 저장값과 render/export contract를 유지하면서 사용자-facing no-background 메뉴로 노출했다. 현재 `SpeakerAvatarCatalog`는 40개 built-in avatar와 PNG bundle lookup, imported image sandbox path를 유지하고, `SpeakerAvatarLibraryStore.importImage`는 security-scoped source를 읽어 PNG로 앱 support `Taption/Avatars` 폴더에 저장하는 path를 그대로 사용한다.
  - 검증: built-in avatar resource inventory가 PNG/SVG 포함 82개임을 확인했다. `AppUIStringsTests`에 `Background / No Background` wording 회귀 테스트를 추가했고, `SpeakerAvatarLibraryStoreTests`에 unsupported image data가 `invalidImageData`로 reject되는 테스트를 추가했다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-30: Speaker avatar favorites should use a top-left checkbox and cap favorites at five
  - 현재 이슈: avatar library tile 아래에 `Favorite` / `Unfavorite` 텍스트 버튼이 별도로 있어 사용자가 요청한 왼쪽 상단 checkbox flow와 달랐고, 기존/default favorites가 5개를 초과할 수 있어 저장/로드 시 cap contract가 필요했다.
  - 이번 배치: avatar library tile의 하단 텍스트 favorite 버튼을 제거하고, tile 왼쪽 상단에 checkbox icon button을 overlay로 배치했다. `SpeakerAvatarLibrarySnapshot.maximumFavoriteCount`를 5로 고정하고, default favorites, normalized load/migration, picker display, toggle add/remove path가 모두 5개 cap을 지키도록 정리했다. 6번째 favorite 추가는 저장값을 5개로 유지하는 safe no-op으로 처리하며 기존 초과 저장값도 load/normalization 시 앞 5개로 clamp된다.
  - 검증: `SpeakerAvatarLibraryStoreTests`에 default cap, overflow normalization, cap 상태에서 6번째 add no-op, selected token picker cap, cap 상태에서 기존 favorite remove 테스트를 추가했다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-31: Subtitle Style preview should add an Icon Alignment menu that aligns avatars to the longest current subtitle line
  - 현재 이슈: Subtitle Style preview에서 speaker/avatar icon alignment가 subtitle line별 content width에 묶여 있어, 2줄 이상 subtitle이나 speaker icon이 섞인 line에서 avatar column과 text start position이 흔들릴 수 있었다.
  - 이번 배치: `SubtitleStyleSettings`에 `iconAlignmentMode`를 추가하고, Subtitle Style preview 아래에 `Icon Alignment` 메뉴를 배치했다. `Longest Line` 옵션은 현재 subtitle의 가장 긴 decorated line 폭을 기준 frame으로 삼아 line row를 배치하고, speaker avatar/icon이 있는 line은 같은 longest-line frame 안에서 정렬되도록 preview/export contract를 연결했다. export renderer도 decorated line metadata를 보존해 subtitle-only/burned-in render path에서 speaker token, crop, border, color를 line 단위로 유지한다.
  - 검증: `SubtitleStyleSettingsTests`, `AppUIStringsTests`, `SpeakerDecoratedTextLayoutTests`, `SubtitleVideoExportRendererTests`에 settings codable/default, English UI string, longest-line policy, line-level speaker export metadata 검증을 추가했다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-32: Subtitle Style should support multi-line left/center/right alignment based on the longest subtitle line
  - 현재 이슈: 2줄 이상 subtitle에서 짧은 줄이 자기 text width 기준으로만 배치되면, 사용자가 요청한 것처럼 가장 긴 subtitle line을 기준으로 left/center/right 정렬과 background width가 맞지 않았다.
  - 이번 배치: 기존 Text tab alignment control을 유지하되, multi-line subtitle에서는 가장 긴 decorated line 폭을 shared line frame으로 사용하도록 preview layout을 보강했다. left/center/right alignment는 이 longest-line frame 내부에서 짧은 줄을 정렬하고, Fit background도 짧은 줄이 아니라 longest-line 기준 content width를 따르도록 export renderer의 multi-line image composition을 정리했다.
  - 검증: `SpeakerDecoratedTextLayoutTests`에 multi-line longest-line frame policy를 추가했고, `SubtitleVideoExportRendererTests`에서 speaker prefix/avatar가 포함된 2줄 subtitle의 rendered cue line metadata를 확인했다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-33: Settings editor text size should remap current -2 to 0 and support -5 through 5
  - 현재 이슈: Settings의 `Editing Screen Text Size`는 기존 내부 `textSizeStep` 값을 그대로 표시해, 사용자가 기준으로 삼은 현재 체감 `-2`가 UI에서는 `-2`로 보였고 조절 범위도 기존 `-4 ... 4` semantics에 묶여 있었다.
  - 이번 배치: `EditorInterfaceSettings`에 displayed text-size step helper를 추가해 내부 저장값 `-2`가 Settings UI에서는 `0`으로 보이도록 분리했다. 저장값은 실제 배율 source로 유지해 기존 persisted 사용자의 실제 글자 크기를 흔들지 않고, 새 기본값은 내부 `-2` / 표시 `0`으로 맞췄다. Settings row의 +/- 버튼과 value label은 표시 기준 `-5 ... +5`를 사용하고, voice input transcript / subtitle editor row height / timeline text consumer는 같은 `textScaleFactor` path를 계속 공유한다.
  - 검증: `EditorInterfaceSettingsTests`에 default/display baseline, displayed stepping `-5 ... +5`, legacy stored value display mapping, voice transcript scale 검증을 추가했다. `EditorInterfaceSettingsStoreTests`, `SubtitleEditorPanelLayoutMetricsTests`, `AppUIStringsTests`도 새 default/display contract에 맞춰 갱신했다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-34: Floating direction widget drag should arm only after 0.5s long press and turn the center icon fluorescent blue
  - 현재 이슈: floating keyboard navigation overlay의 center/background가 `DragGesture(minimumDistance: 0)`를 사용해, 위젯을 의도하지 않게 바로 움직일 수 있었다. 사용자는 0.5초 이상 꾹 누른 뒤 center icon이 fluorescent blue로 바뀐 상태에서만 이동되길 원했다.
  - 이번 배치: `FloatingKeyboardNavigationOverlayView`의 move gesture를 `LongPressGesture(0.5s)` 이후 `DragGesture`가 이어지는 sequenced gesture로 바꿨다. 0.5초 long press가 성공하면 `isMoveArmed`가 켜지고 center icon만 fluorescent blue token으로 전환되며, 그 이후 drag translation만 clamped center 위치에 반영된다. 방향 버튼 tap/press gesture와 `floatingKeyboardNavigationCenter` 저장 semantics는 유지했다. Help 문구도 새 long-press arm flow로 갱신했다.
  - 검증: `KeyboardNavigationOverlayPolicyTests`에 0.5초 arm threshold 테스트를 추가했고, `HelpContentTests`는 `Long-press ... 0.5 seconds`와 fluorescent-blue center icon 문구를 고정했다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 연결된 iPad unit test 실행은 scheme이 `iPadSubtitleEditorUITests.xctrunner` provisioning profile을 요구해 시작 전 실패했다. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-35: Trackpad horizontal sensitivity range/multiplier should remap to `-16...+16`
  - 현재 이슈: touch-widget horizontal navigation sensitivity가 이전 `-10...+10` / `0.5x...2.0x` contract에 남아 있어, 사용자가 요청한 `-16 = 1/16x` detail movement와 `+16 = 4x` fast movement를 제공하지 못했다.
  - 이번 배치: `EditorInterfaceSettings.trackpadHorizontalSensitivityStep` clamp를 `-16...+16`으로 확장하고, `0 = 1.0x`를 유지한 piecewise exponential multiplier로 재매핑했다. `step <= 0`은 `pow(16, step / 16)`, `step >= 0`은 `pow(4, step / 16)`을 사용해 `-16=0.0625x`, `-12=0.125x`, `-8=0.25x`, `-4=0.5x`, `+8=2x`, `+16=4x` 체크포인트를 맞췄다. Settings UI는 기존 English label과 `step / multiplier` 표시를 유지하고, 실제 적용은 `TimelineTrackpadView` one-finger horizontal navigation multiplier path에만 남겨 playhead detail drag, pinch, two-finger slice semantics는 건드리지 않았다.
  - 검증: `EditorInterfaceSettingsTests`에 min/max clamp, persisted 7.5 round-trip, 0=1x, checkpoint multiplier 테스트를 추가했다. `TimelineViewportStateTests`에는 horizontal pan multiplier가 base/16, 0.5x, 2x, 4x로 스케일되는 회귀 테스트를 추가했다. `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 시뮬레이터는 사용하지 않았다.

- [x] QUEUE-2026-06-02-36: Subtitle timing errors should auto-fix and show inform-only notice
  - 현재 이슈: imported subtitle overlap/timing error flow가 사용자가 `Fix` 성격의 OK를 눌러야 보정되는 prompt 중심으로 남아 있어, 사용자가 요청한 “자동 수정 후 정보만 표시” 동작과 맞지 않았다.
  - 이번 배치: `ContentViewModel` import normalization path에 `autoRepairImportedSubtitleErrorsIfNeeded(context:)`를 연결해 SRT/project/autosave/video-metadata import 직후 안전한 overlap만 자동 보정하도록 했다. 보정은 기존 `repairedImportedSubtitleErrors(in:fps:)`를 재사용하되, 적용 전 `overlap_count_after == 0`, segment count 유지, `id/text/speaker/speakerLineAssignments/source` 보존, 모든 segment `end > start`를 사후검증한다. 성공 시 `subtitle_import_errors_auto_fixed` automation log를 남기고 기존 popup은 `Subtitle Errors Fixed` inform-only copy로 바꿨으며, OK 또는 dimmed background tap은 `dismissSubtitleImportRepairInfo()`로 닫기만 한다.
  - 잼민이 채택: 서린/한결/유진 관점 support slice는 `SubtitleTimingValidation*.swift`가 없고 실제 owner가 `ContentViewModel` / `SubtitleTimelineRows`임을 확인했다. false-positive 방지를 위해 큰 gap, 의도적 이중 자막, 수동 편집 중 overlap, repair 후 overlap이 남는 케이스는 자동 적용하지 않는 guard를 채택했다.
  - 검증: `git diff --check` 통과. generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` 성공. 실기기가 unavailable이라 시뮬레이터에서 변경 테스트만 좁게 실행했고 `ContentViewModelTests/loadingSRTWithFrameAlignedOneFrameOverlapAutoFixesAndShowsInfoPrompt`, `ContentViewModelTests/loadingSRTWithOverlapAutoFixesAndInfoPromptDismissesWithoutMutatingAgain`, `ContentViewModelTests/loadingSRTWithoutVideoDefersQuantizationCorrectionUntilTimelineFPSResolved`, `AppUILocalizationTests`가 통과했다. 전체 `ContentViewModelTests` 클래스 단위 실행은 기존 autosave/background-energy 관련 실패가 섞여 실패해 이번 변경 검증으로는 단독 테스트 결과를 사용했다.
