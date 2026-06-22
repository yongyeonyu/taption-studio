# ACTION_ITEMS.md

## 운영 규칙
- 이 파일은 **현재 live queue만** 유지한다.
- 완료된 세부 이력은 `docs/complete_action_item.md`, `docs/releases/`, git history에 남기고 여기에는 남기지 않는다.
- 기본값은 상단 우선순위부터 1개씩 좁게 처리하는 것이다.
- owner가 채팅에서 우선순위를 직접 바꾸면 그 지시를 우선한다.
- UI / UX는 owner가 명시한 수정사항 외에는 변경하지 않는다.
- Jammini 전달은 여러 planning / review / refactor 항목이 걸리면 **큐리스트 1회**로 묶어 보낸다.
- broad simulator / 전체 기능 테스트는 owner가 직접 요청할 때만 수행한다.
- 평소 검증은 수정한 부분과 직접 영향 가능성이 있는 owner 범위로 제한한다.

## Current Queue

현재 truth:
- canonical branch: `main`
- current working branch: check live with `git status --short --branch`
- project: `ios/taption.xcodeproj`
- scheme: `Taption`
- bundle id: `com.taption.app`
- current release checkpoint: `01.00.15 (52)`
- release tag: `v01.00.15`
- latest release commit: pending current build 52 gesture/video-touch cleanup commit (confirm hash with `git log -1`)
- latest TestFlight result: build `52` upload pending; previous build `51`, `VALID` / `INTERNAL_ONLY`, delivery UUID `05fc4e8f-cb64-45b0-a7a5-1e884a8d3edf`
- latest connected iPad proof: install / launch succeeded on `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- first public release scope: `iPad landscape + iPad portrait integrated edit mode`
- next device roadmap: `iPhone support`

### P0. First Release Ship Blockers

- `release monetization proof`
  - 목적:
    - free path 광고 정책과 paid path 광고 제거 정책을 release 기준으로 증명한다.
    - same Apple account iPad purchase / restore proof를 current gate로 유지한다.
  - 현재 상태:
    - 코드/문서/focused tests는 대체로 정리되어 있다.
    - real-device purchase / restore proof와 live AdMob serving proof는 여전히 weak evidence다.
  - 남은 일:
    1. connected iPad 기준 purchase / restore current-gate proof
    2. free banner / paid hidden-banner physical evidence 정리
    3. no-fill / review-pending / code-path 문제를 최종 분리
  - owner focus:
    - `ios/Taption/Core/Common/Monetization/*`
    - `ios/Taption/UI/Release/AdMobHomeBannerView.swift`
    - `ios/Taption/UI/Release/ContentViewModel.swift`
    - `ios/Reports/ReleaseGates/premium_cross_device_purchase_restore_2026-06-02.md`

- `edit-mode stabilization watchlist`
  - 목적:
    - 01.00.13에서 닫은 키보드/포커스/덮치기 팝업/재생 동기화 경로가 실제 iPad에서 계속 같은 패턴으로 유지되는지 추적한다.
  - 현재 상태:
    - boundary drag keyboard preservation, playhead-driven edit cursor sync, overwrite popup placement, playback stop focus restoration을 01.00.13 release truth로 묶었다.
    - 관련 lesson과 automation log contract는 `docs/lesson_n_learned.md`, `docs/AUTOMATION_LOGGING.md`, `docs/test_result.md`에 정리한다.
  - 남은 일:
    1. owner가 새 iPad 로그/영상으로 재현을 보고하면 최신 `ios/Reports/Automation/*-input.jsonl`을 source of truth로 분석
    2. keyboard hide / popup / playback hitch는 서로 다른 owner로 나눠 패치
    3. build/install 성공을 behavior proof로 과장하지 않기
  - owner focus:
    - `ios/Taption/UI/Release/EditorCanvasView.swift`
    - `ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift`
    - `ios/Taption/UI/Release/EditorCanvasView+SubtitleEditorEditMode.swift`
    - `ios/Taption/UI/Release/TouchWidgetPopupViews.swift`
    - `ios/Taption/UI/Release/VideoTimelinePanels.swift`
    - `ios/Taption/UX/Release/SubtitleFrameTrackGestureManager+Drag.swift`

- `release closeout residual`
  - 목적:
    - 01.00.15 이후 남은 App Store / TestFlight / device proof 상태를 분리해 관리한다.
  - 현재 상태:
    - local version/build truth와 release note는 01.00.15 (52) 기준으로 갱신 중이며, TestFlight upload proof는 build 52 업로드 완료 후 갱신한다.
    - optional connected iPad behavior proof는 별도 증거로 분리한다.
    - App Store Connect의 심사 제출/메타데이터/monetization proof는 별도 owner gate다.
  - 남은 일:
    1. App Store metadata / screenshots / privacy / monetization evidence 최종 점검
    2. 다음 release가 필요하면 build number만 증가시키고 `cd ios && Scripts/validate_version.sh`와 release checkpoint test를 같이 갱신
    3. release docs는 `docs/releases/RELEASE_v*.md`에만 상세 보관
  - owner focus:
    - `ios/Taption/Core/Common/AppVersion.swift`
    - `ios/taption.xcodeproj/project.pbxproj`
    - `ios/Taption/Info.plist`
    - `docs/releases/`
    - `docs/test_result.md`

### P1. Release-Adjacent But Not Launch Blockers

- `first-release feature gating / internal-vs-release surface`
  - 목적:
    - 첫 릴리즈 포함 / 제외 / 보류 기능을 runtime surface 기준으로 확정한다.
    - internal build와 release build가 서로 오염되지 않게 한다.
  - 남은 일:
    1. hidden / disabled / upsell surface proof 정리
    2. Help / App Store / popup wording 충돌 재점검
    3. `Settings > Internal` 기준과 release surface 기준 대조
  - owner focus:
    - `ios/Taption/Core/Common/Monetization/*`
    - `ios/Taption/UI/Release/ContentViewModel.swift`
    - `ios/Taption/UI/Release/EditorCanvasView.swift`
    - `ios/Taption/Core/Common/Help/HelpContent.swift`
    - `ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift`

- `VAD waveform speech-region highlight release evidence`
  - 목적:
    - media load 이후 waveform lane 위 speech-region highlight가 안정적으로 보이는 기존 구현 증거를 release wording으로 압축한다.
  - 현재 상태:
    - speech-region extractor, async loader, cache, in-flight dedupe, overlay wiring까지 구현되어 있다.
    - core implementation보다는 release evidence packaging이 남은 일이다.
  - 남은 일:
    1. current focused proof를 release-closeout evidence에 묶기
    2. 실제 noisy fixture가 더 필요하면 acceptance clip만 추가
    3. license/runtime note를 release closeout wording으로 압축
  - owner focus:
    - `ios/Taption/Core/Release/Media/AudioSpeechRegionExtractor.swift`
    - `ios/Taption/Core/Release/Media/WaveformSpeechRegionAsyncLoader.swift`
    - `ios/Taption/UI/Release/ContentViewModel.swift`
    - `ios/Taption/UI/Release/VideoTimelinePanels.swift`
    - `docs/VAD_LICENSE_REVIEW.md`

- `Luma / FCPXML / VLLO / advanced export`
  - 목적:
    - 첫 릴리즈를 흔들지 않도록 post-release 또는 gated backlog로 남긴다.
  - 남은 일:
    1. release 이후 reopen 순서 유지
    2. owner boundary와 proof order만 보존
    3. Help/App Store public copy에 beta export 기능을 섞지 않기
  - owner focus:
    - `ios/Taption/Core/Export/*`
    - `ios/Taption/UI/Common/SharedEditorViews.swift`
    - `ios/Taption/UI/Release/ContentViewModel.swift`

### P2. Post-Release Next Roadmap

- `shared portrait/iPhone strategy`
  - roadmap priority:
    1. `iPad portrait integrated edit mode refinement`
    2. `iPhone support`
  - 기본 원칙:
    - `same core, different frame assembly`
    - `iPad portrait integrated edit mode`를 첫 적용 surface로 사용하고, 같은 frame system을 iPhone portrait에 재사용
  - 남은 일:
    1. iPad portrait integrated edit mode 실기기/스크린샷 proof
    2. shared widget spec 보강
    3. iPhone portrait reuse
    4. portrait bottom-safe-area / keyboard flow refinement
  - owner focus:
    - `ios/Taption/UX/Common/EditorWidgetLayout.swift`
    - `ios/Taption/UI/Release/EditorCanvasView.swift`
    - `ios/Taption/UI/Release/TimelineViewportCanvas.swift`
    - `ios/Taption/UI/Release/VideoTimelinePanels.swift`
    - `ios/Taption/ContentView.swift`
    - `ios/Taption/UI/Common/SharedEditorViews.swift`
    - `ios/Taption/UI/Release/Pad/PadBottomMenuBarView.swift`
    - `ios/Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift`
    - `ios/Taption/Core/Common/Utilities/TaptionOrientationPolicy.swift`

- `Mozilla RNNoise audio noise reduction integration`
  - 목적:
    - 저장된 비디오 파일의 오디오 소음 제거 기능을 post-release 기능으로 검토한다.
  - 남은 일:
    1. RNNoise C source/model licensing 확인
    2. Objective-C bridge 및 Swift wrapper 설계
    3. `AVAssetReader` / `AVAssetWriter` 파이프라인 proof
    4. export UI toggle은 release surface와 premium gating 검토 후 결정
  - owner focus:
    - `ios/Taption/Core/Audio/*`
    - `ios/Taption/UI/Release/SubtitleStylePanelView.swift`
    - `ios/Taption/UI/Release/ContentViewModel.swift`

## 우선순위 기준

- 1순위: first public release를 닫는 실기기/계정/심사 증거
- 2순위: release surface와 internal surface의 gating 안정화
- 3순위: edit-mode watchlist의 실제 iPad 로그 기반 회귀 대응
- 4순위: iPad portrait refinement와 iPhone shared architecture
- 5순위: Luma / VLLO / FCPXML / advanced export 재오픈
