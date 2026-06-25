# complete_action_item.md

## 목적
- `ACTION_ITEMS.md`에서 완료된 항목만 분리해 보관하는 참고용 아카이브다.
- 현재 실행 큐는 항상 `ACTION_ITEMS.md`만 본다.
- 이 파일은 최신 릴리즈(v01.00.17) 관련 hotfix 및 6월 하순 이후의 완료 이력만 유지한다.
- 더 오래된 완료 이력은 [complete_action_item_complete.md](complete_action_item_complete.md)로 이관하여 보존한다.

## 이관 메모
- 2026-06-24 기준으로 오래된 완료 항목들을 `complete_action_item_complete.md`로 분리 이관했다.

- [x] QUEUE-2026-06-25-71: `01.00.17 (71)` iCloud focus / move-guide TestFlight closeout
  - 현재 이슈: build `70` iCloud 로그에서 edit-mode playback subtitle-widget focus가 `timeline_navigation_focus_frame=-1`로 사라지고, 오른쪽 `singleEdgeMove`가 drag begin과 preview/release 사이에서 `total_frames=5374` / `35947` 좌표계를 섞어 빨간 경계 guide가 튀는 문제가 확인됐다.
  - 이번 배치: `CURRENT_PROJECT_VERSION`, `CFBundleVersion`, and `AppVersion.initialBuildNumber` advanced to `71` while keeping marketing version `01.00.17`. Playback-start edit focus preservation, edit-mode playback visible target follow, boundary whole-move preview guide resolution, and `beginBoundaryDrag` track-total-frame routing are packaged for TestFlight.
  - 검증: `git diff --check`, `Scripts/validate_version.sh`, comparator helper tests, focused version/render/gesture/focus tests, default-path UI smoke, generic iOS build, TestFlight archive/export/upload 통과. App Store Connect 결과는 build `71`, `VALID` / `INTERNAL_ONLY`, delivery UUID `9690dd88-f21c-4157-ad58-2fe100631658`.
  - Device proof: connected iPad/iPhone were `unavailable`, so physical iPad behavior proof remains separate and will come from owner-uploaded iCloud logs after installing build `71`.

- [x] QUEUE-2026-06-25-67: `01.00.16 (67)` Metal default + SwiftUI fallback chrome TestFlight closeout
  - 현재 이슈: Metal backend를 기본으로 유지하되, 01.00.15에서 안정적이었던 subtitle segment arrow/diamond handle, boundary chrome, hit target, dashed resize preview, and playhead tail clarity 계약을 TestFlight build로 다시 고정할 필요가 있었다.
  - 이번 배치: `CURRENT_PROJECT_VERSION`, `CFBundleVersion`, and `AppVersion.initialBuildNumber` advanced to `67` with marketing version `01.00.16`. Metal remains the default timeline body renderer while UIKit input overlay, Metal boundary handle chrome, on-demand chrome, and render-only drag preview stay off by default so SwiftUI fallback handle/chrome/input owns the 01.00.15-style interaction path.
  - 검증: `git diff --check`, `Scripts/validate_version.sh`, version smoke, focused timeline render/unit tests, 11-inch/13-inch default fallback diagnostic UI smoke, 11-inch fallback chrome snapshots, snapshot analyzer report generation, generic iOS build, TestFlight archive/export/upload 통과. App Store Connect 결과는 build `67`, `VALID` / `INTERNAL_ONLY`, delivery UUID `c02c5daa-a180-46f3-881f-ce6aa5736cfd`.
  - Device proof: connected iPad/iPhone were `unavailable`, so this batch has TestFlight delivery proof and simulator behavior proof only; physical iPad behavior proof remains separate.

- [x] QUEUE-2026-06-25-66: `01.00.16 (66)` Metal timeline stabilization TestFlight closeout
  - 현재 이슈: Metal 기본 backend 전환 이후 iPad 실기에서 subtitle chrome blur, playhead tail jitter, segment move/resize preview chrome, edit-mode keyboard hide, global canvas scrub highlight, and portrait touch-widget geometry를 release 기준으로 묶어 TestFlight에 올릴 필요가 있었다.
  - 이번 배치: `CURRENT_PROJECT_VERSION`, `CFBundleVersion`, and `AppVersion.initialBuildNumber` advanced to `66` with marketing version `01.00.16`. Metal remains the default timeline backend with SwiftUI rollback, scrub preview keeps live selection highlight, stale editing-target visual highlight is suppressed during scrub sessions, explicit keyboard-hide timeout proof was added, and portrait touch-widget bottom border rendering was fixed for keyboard-integrated geometry.
  - 검증: `git diff --check`, `Scripts/validate_version.sh`, focused 11-inch simulator tests for version, scrub highlight, deferred selection compatibility, explicit keyboard-hide timeout/preservation, portrait touch-widget layout, and `TimelineRenderPacketTests`, generic iOS build, TestFlight archive/export/upload 통과. App Store Connect 결과는 build `66`, `VALID` / `INTERNAL_ONLY`, delivery UUID `d2766875-0f10-4d27-b150-58c376b8a034`.
  - Jammini status: `.agents/sentinel/handoffs/review_release_01_00_16_changed_files_20260625.md`는 Dex가 검토했다. Scrub/highlight and portrait bottom-line findings were already fixed; explicit keyboard-hide no-didHide risk was accepted as a test hardening item and covered by `explicitKeyboardHideIntentExpiresWithoutDidHideNotification`.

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
  - 현재 이슈: build `64` iCloud log에서 edit-mode boundary drag frame gap and explicit keyboard hide preservation 문제가 확인되어, default SwiftUI backend에서 최소 수정과 새 TestFlight build packaging이 필요했다.
  - 이번 배치: `CURRENT_PROJECT_VERSION`, `CFBundleVersion`, and `AppVersion.initialBuildNumber` advanced to `65` while keeping marketing version `01.00.15`. Subtitle frame-track block caching now keeps a stable base collection while applying active preview frame ranges, attached diamond keys stay stable during boundary drag, explicit keyboard hide can finalize before focus preservation wins, and boundary handle event-gap diagnostics were added for the next iPad log pass.
  - 검증: `git diff --check`, `Scripts/validate_version.sh`, 11-inch/13-inch focused boundary-cache and keyboard-hide unit tests, 11-inch/13-inch default timeline edit interaction and keyboard-hide UI smoke, generic iOS build, TestFlight archive/export/upload 통과. App Store Connect 결과는 build `65`, `VALID` / `INTERNAL_ONLY`, delivery UUID `94ddd2dd-519d-4c81-b926-895690a9c2e3`.
  - Jammini status: `.agents/sentinel/handoffs/review_boundary_stutter_keyboard_hide_plan_20260624.md`는 Dex가 수정 채택했고, release/commit/push/TestFlight closeout은 덱스 직접 owner 영역으로 처리했다.

- [x] QUEUE-2026-06-23-64: `01.00.15 (61)` Metal drawable guard TestFlight closeout
  - 현재 이슈: build `60` 이후 Metal backend simulator smoke from oversized timeline surfaces could still reach `MTKView.currentDrawable` and abort before the backend fallback evidence was useful.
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

---

> [!NOTE]
> 2026-06-22 이전의 오래된 완료 액션아이템 상세 내역은 [complete_action_item_complete.md](complete_action_item_complete.md) 아카이브 파일에 별도로 보존되어 있습니다.
