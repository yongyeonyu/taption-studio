# ACTION_ITEMS.md

## 운영 규칙
- 이 파일은 **현재 live queue만** 유지한다.
- 완료된 세부 이력은 여기 남기지 않는다.
- 기본값은 상단 우선순위부터 1개씩 좁게 처리하는 것이다.
- owner가 채팅에서 우선순위를 직접 바꾸면 그 지시를 우선한다.
- UI / UX는 owner가 명시한 수정사항 외에는 변경하지 않는다.
- Jammini 전달은 여러 planning / review / refactor 항목이 걸리면 **큐리스트 1회**로 묶어 보낸다.
- broad simulator / 전체 기능 테스트는 owner가 직접 요청할 때만 수행한다.
- 평소 검증은 수정한 부분과 직접 영향 가능성이 있는 owner 범위로 제한한다.

## Current Queue

현재 truth:
- branch: `main`
- project: `ios/taption.xcodeproj`
- scheme: `Taption`
- bundle id: `com.taption.app`
- current version: `01.00.11 (46)`
- first public release scope: `iPad landscape + iPad portrait integrated edit mode`
- next device roadmap: `iPhone support`

### P0. First Release Ship Blockers

- `release-critical code review / refactor / md sync`를 현재 최우선으로 유지
  - 목적:
    - long file / shared helper / state ownership / memory/perf red flag를 release 전에 정리한다.
    - Jammini 보고를 받아 Dex가 `채택 / 수정 채택 / 보류`로 판정하고 실제 적용 순서를 결정한다.
    - `docs/ACTION_ITEMS.md`, `docs/MOBILE_RELEASE_ROADMAP.md`, `docs/HANDOFF.md`, `docs/cooperation.md`의 truth를 계속 맞춘다.
  - 현재 상태:
    - Dex 쪽 non-UI refactor는 진행 중이다.
    - Jammini worker 회신 및 3대 대형 파일 리팩토링 검증이 최종 완료되어 `수정 채택` 완료됨.
    - 2026-06-16 Dex `01.00.09` pass에서 편집 상태를 `EditorMode.editing(EditorEditingSession)` 단일 source of truth로 재정의했다. 선택 세그먼트, 실제 편집 타겟, focus acquisition/transfer, keyboard-navigation retention을 하나의 세션 값으로 묶고 `EditorCanvasView`/`EditorCanvasView+Keyboard`가 그 상태만 갱신하도록 정리했다.
    - 같은 pass에서 `ProductSurfaceGatingPolicy`를 도입해 `Common / Release / Beta` cutline 판단을 `surfaceMode == .beta` 분기 대신 공용 gating policy로 모았다. voice-script special navigation, speaker settings visibility, UHD controls, internal settings 노출이 이 policy를 경유한다.
    - public path에 남아 있던 `Task.detached`를 waveform loader, speech-region loader, voice-script recording export 경로에서 제거해 부모 cancellation과 teardown owner가 끊기지 않도록 정리했다.
    - `AppUIStrings.swift`를 help/internal settings/luma/timeline trackpad/video info 도메인 파일로 분리해 common strings owner를 줄였다. file split은 `Common` boundary 안에서만 수행하고 beta/release surface는 섞지 않았다.
    - 이번 batch의 release-now 분류는 `editing session state`, `feature gating policy`, `public-path task ownership`, `AppUIStrings seam split` 네 묶음으로 고정한다. deeper `ContentViewModel` session-object 물리 분해와 추가 beta/export 대수술은 release-safe-later로 유지한다.
    - 리팩토링 과정에서의 findings 분류 문서(`docs/old/RELEASE_CRITICAL_REFINDINGS.md`) 작성을 완료하여 MD 동기화 완료함.
    - 2026-06-16 Dex pass에서 앱 소스 production `print` 호출을 제거하고 `OSLog.Logger`로 치환했다. `SubtitleVideoExportRenderer`의 렌더/AVAssetWriter back-pressure loop는 stdout 대신 `.debug` 로거를 사용한다.
    - `SubtitleVideoExportRenderer` / `SpeakerDecoratedTextLayout` / `SubtitleLineDisplayPolicy` / `SubtitleMultilineTextPolicy` / `PrivacyPermissionCopy`의 pure DTO/accessor 경로에 `nonisolated`를 명시해 Swift 6 actor-isolation 경고를 줄였다.
    - `docs/LONG_FILE_OWNERSHIP_MAP.md`를 현재 줄 수 기준으로 갱신했으며, 다음 큰 release owner는 `AV1HEVCTranscodingService.swift`의 transcode state machine / temp lifecycle / cancellation seam이다.
    - 2026-06-16 Dex AV1 pass에서 `AV1HEVCTranscodingService`의 active export/output state를 transcode 시작/종료에 스코프하고, fallback 전 partial output 제거를 helper로 통합했다. VLC/ImageGenerator fallback의 `Task.detached`를 제거해 부모 cancellation이 전달되도록 했고, finalize 실패 시 `videoOnlyOutputURL` 고아 파일을 즉시 삭제한다. AVFoundation export/image-generator deprecated API도 iOS 18 async API로 전환해 generic iOS build warning 0을 확인했다.
    - 2026-06-16 Dex AV1 follow-up에서 assetReaderWriter / imageGenerator / vlcFrameStream 실패가 `ContentViewModel` 최종 failure log에 stale AVFoundation error로 남지 않도록 `lastFailureContext`를 실제 fallback error로 갱신했다.
    - 2026-06-16 Dex AV1 state-machine cleanup pass에서 fallback retry마다 반복되던 failure context capture/record, retry event emit, partial output 삭제, active state reset을 `prepareRetry` helper로 중앙화했다. AVFoundation direct/composition은 최신 recorded failure를 보존하고, readerWriter/image fallback은 현재 fallback error를 새 context로 기록하는 기존 계약을 enum으로 명시했다.
    - 2026-06-16 Dex AV1 engine split pass에서 profile/config DTO를 `AV1HEVCTranscodeConfigurations.swift`로, asset reader/writer software fallback engine을 `AV1ReaderWriterHEVCTranscoder.swift`로 분리했다. `AV1HEVCTranscodingService.swift`는 2,179줄에서 1,786줄로 감소했으며, VLC C callback과 ImageGenerator/VLC engine은 pointer lifecycle 안정성을 위해 다음 분리 후보로 유지했다.
    - 2026-06-16 Dex AV1 software engine split follow-up에서 ImageGenerator fallback을 `AV1ImageGeneratorHEVCTranscoder.swift`로, VLC frame-stream engine과 C callback/frame-writer context를 `AV1VLCVideoOnlyHEVCTranscoder.swift`로 분리했다. VLC pointer lifecycle은 한 파일에 묶어 유지했고, `AV1HEVCTranscodingService.swift`는 1,036줄로 감소했다.
    - 2026-06-16 Dex AV1 AVFoundation support split에서 export configuration / progress monitor / export runner / preset compatibility / file extension policy를 `AV1HEVCAVFoundationExportSupport.swift`로 분리했다. `activeExportSession`, `activeOutputURL`, `lastFailureContext`, retry cleanup ownership은 service에 남겨 cancellation/failure/temp-output 계약을 유지했고, `AV1HEVCTranscodingService.swift`는 964줄로 감소했다.
    - 2026-06-16 Dex AV1 cleanup follow-up에서 최상위 `transcode`가 성공하지 못하고 throw/cancel로 빠질 때 현재 `activeOutputURL`을 삭제하도록 보강했다. 성공한 output은 결과 URL로 반환하고 state만 clear하여 편집 세션은 유지한다.
    - 2026-06-16 Dex Luma pass에서 `.lfpackage` 생성 시 원본 비디오와 최종 ZIP을 모두 `Data`로 중복 보관하던 경로를 파일 스트리밍 ZIP writer로 교체했다. 실패 시 partial package를 제거하고, 더미 비디오 기반 package 구조 검증 테스트를 추가했다.
    - 2026-06-16 Dex Luma writer split pass에서 streaming ZIP writer를 `LumaStoreZipWriter.swift`로 분리하고 `LumaProjectExport.swift`를 1,333줄로 줄였다. writer는 Luma 전용 error 계약 때문에 Beta/Export 경계에 유지했고, 0바이트/Unicode entry 직접 테스트를 추가해 ZIP byte integrity proof를 보강했다.
    - 2026-06-16 Dex Luma actor-boundary pass에서 기존 프로젝트 inspect/inject와 새 `.lfpackage` 생성 파일 IO를 `ContentViewModel` actor 밖 `nonisolated` helper로 분리했다. Luma preparation task owner와 exit cleanup을 추가하고 ZIP writer CRC/payload loop에는 cancellation checkpoint를 넣어 대용량 Luma 패키징 중 UI freeze와 temp leak 리스크를 줄였다.
    - 2026-06-16 Dex subtitle video export buffer split에서 `CVPixelBufferPool` attribute / pixel buffer clear / bitmap context 생성 owner를 `SubtitleVideoExportRenderBuffers.swift`로 분리했다. `SubtitleVideoExportRenderer.swift`는 1,355줄로 감소했고, 테스트 stub을 유지한 채 opt-in 1프레임 실제 render path proof를 추가했다.
    - 2026-06-16 Dex waveform cancellation pass에서 waveform peak / speech-region memoizer의 in-flight shared extraction에 waiter token을 추가했다. 외부 loader task가 cancel되면 해당 waiter를 해제하고 마지막 waiter가 사라진 shared task를 cancel해, 취소된 waveform/VAD 결과가 cache에 저장되는 경로를 차단했다.
    - 2026-06-16 Dex waveform/export cleanup follow-up에서 waiter-token memoizer 전환 뒤 남은 `storeCachedWaveform` / `storeCachedSpeechRegions` dead helper를 제거했다. FCPXML include-video packaging의 중첩 `Task.detached`도 `nonisolated` helper로 옮겨 파일 패키징은 MainActor 밖에 두면서 VM export task cancellation chain은 보존한다.
    - 2026-06-16 Dex subtitle video export task cleanup에서 `ContentViewModel+ExportVideo`의 중첩 `Task.detached` 래퍼를 제거했다. `SubtitleVideoExportRenderer.renderSync`와 `BurnedSubtitleVideoExportRenderer.prepareAndRender`가 이미 `nonisolated async`라, VM의 `subtitleVideoExportTask.cancel()` cancellation chain을 끊지 않도록 직접 await한다.
    - 2026-06-16 Dex voice script pass에서 녹음 mixdown export의 deprecated `exportAsynchronously` / `status` / 동기 `asset.duration` 접근을 iOS 18 async export 및 `asset.load(.duration)`로 교체했고, export 실패/cancellation 시 output directory 또는 partial mixdown 파일을 정리하도록 했다.
    - 2026-06-16 Dex video metadata pass에서 `VideoFileMetadata`의 deprecated `asset.metadata(forFormat:)`와 `AVMetadataItem` 동기 value 접근을 async `loadMetadata(for:)` / `AVMetadataItem.load(...)` 경로로 교체했다. 카메라/위치/녹화일/timecode 추출은 기존 태그 필터 뒤에 값 로드를 수행해 import responsiveness를 유지한다.
    - 2026-06-16 Dex burned subtitle export pass에서 `BurnedSubtitleVideoExportRenderer`의 deprecated track/asset sync property 접근과 callback export wrapper를 `AVAssetTrack.load(...)`, `AVAsset.load(.duration)`, `AVAssetExportSession.states(updateInterval:)`, `export(to:as:)`로 교체했다.
    - 2026-06-16 Dex export feasibility pass에서 `AVAssetExportSessionFeasibility`와 `AVAssetWriterFeasibility`의 probe export wrapper / track geometry sync 접근을 async API로 교체했고, `exportCompatibilityProof`의 non-throwing report 계약은 `do/catch`로 보존했다. beta export AVFoundation deprecation warning은 source-level로 제거했다.
    - 2026-06-16 Dex speech permission pass에서 iOS/iPadOS 18 target에 맞춰 `AppleSpeechAutoCaptionPlan`의 legacy `AVAudioSession.recordPermission/requestRecordPermission` fallback을 제거하고 `AVAudioApplication`만 사용하도록 정리했다.
    - 2026-06-16 Dex UI deprecation pass에서 hidden `MPVolumeView` bridge의 deprecated `showsRouteButton` 설정과 orientation policy의 deprecated `attemptRotationToDeviceOrientation()` fallback을 제거했다. current generic build 기준 app-source warnings는 보이지 않고, residual warning owner는 GoogleMobileAds framework umbrella header 쪽이다.
    - 2026-06-16 Dex voice recording export lifecycle pass에서 SRT 저장 직후 음성 스크립트 녹음 복사/mixdown을 fire-and-forget `Task.detached`로 방치하지 않고 `ContentViewModel.voiceScriptRecordingExportTask`로 추적/취소하도록 정리했다. 새 저장 또는 ViewModel deinit에서 이전 background file work를 cancel하고, cancellation은 실패 로그로 남기지 않는다.
    - 2026-06-16 Dex test-warning pass에서 async AdMob test probes의 직접 `NSLock.lock/unlock`을 scoped locking으로 바꾸고, `LightweightPlayerLayerView` 테스트의 항상 참인 layer type assertion을 실제 backing layer 검증으로 교체했다. focused test warning slice는 통과했고, changed test files의 warning/error는 없다.
    - 2026-06-16 Dex subtitle frame track pass에서 body-drag/long-press move가 비활성화된 현재 release UX에 맞춰 `SubtitleFrameTrackView`가 세그먼트마다 불필요한 move callback closure를 조립하지 않도록 정리했다. whole-segment move owner는 boundary-arrow hold 경로로 유지하고, edit-mode segment surface pan은 그대로 보존했다.
    - 2026-06-16 Dex keyboard overlay cleanup에서 현재 `keyboardNavigationOverlay`가 `EmptyView`로 빠져 있는 release UX에 맞춰 미사용 `FloatingKeyboardNavigationOverlayView` / `KeyboardNavigationWindowBridge` / `PassThroughWindow` 830줄을 제거했다. 커서 이동은 현행 특수 버튼과 text input navigation controller 경로로만 유지한다.
    - 2026-06-16 Dex input/layout isolation pass에서 `KeyboardNavigationOverlayPolicy`, `EditorWidgetLayout`, `EditorCanvasDebugOverrides`, `HomeBannerAdStandardSize`의 순수 값 타입/정책 namespace를 `nonisolated`로 명시해 Swift 6 test macro가 키보드/레이아웃 비교를 main actor conformance warning으로 만들지 않도록 경계를 정리했다.
    - 2026-06-16 Dex export/logging isolation pass에서 `AutomationLogValue`, `ExportStateModel` 계열 DTO, `AdMobAdapterRequest` 계열 광고 adapter value, `VideoSourceTimecode`, FCPXML export value, Luma layout snapshot 계열 pure metadata/value를 `nonisolated`로 명시해 export state / automation log / timecode/export tests의 Swift 6 actor-isolation warning source를 줄였다.
    - 2026-06-16 Dex subtitle model isolation pass에서 `SubtitleSegment`와 `SubtitleSegmentIndexing` 계열 core model value를 `nonisolated`로 명시해 SRT/parser/formatter/indexing tests의 Swift 6 actor-isolation warning source를 줄였다.
    - 2026-06-16 Dex touch/keyboard UX policy isolation pass에서 trackpad gesture, subtitle tap/slice, boundary handle visual, trackpad surface layout 계열 pure policy/value를 `nonisolated`로 명시해 터치/키 입력 정책 테스트의 Swift 6 actor-isolation warning source를 줄였다.
    - 2026-06-16 Dex report/result DTO isolation pass에서 voice script export, beta export feasibility, project SRT sidecar/save/load, waveform async result 및 의존 schema/placement/waveform overlay/touch selection/boundary key/perf config value 계열 pure report/result/metadata value를 `nonisolated`로 명시해 background export / waveform / project IO / playhead placement / touch-selection tests의 Swift 6 actor-isolation warning source를 줄였다.
    - 2026-06-16 Dex touchpad/voice menu warning pass에서 `TrackpadSpecialTouchMode`, `TouchWidgetDraftDismissTarget`, `VoiceInputEntryAction` 및 관련 pure resolver state를 `nonisolated`로 명시해 special touch area / voice input menu tests의 Swift 6 actor-isolation warning source를 줄였다.
    - 2026-06-16 Dex recent project DTO warning pass에서 `RecentProjectEntry`를 `nonisolated` value로 명시하고 `RecentProjectStore`의 `UserDefaults` owner는 그대로 유지해 recent-project tests의 Swift 6 actor-isolation warning source를 줄였다.
    - 2026-06-16 Dex subtitle editor scroll/slice policy warning pass에서 `SubtitleEditorVisibleTargetRequest`, `SubtitleEditorSelectionFollowBehavior`, `SubtitleTextSliceParts` 및 순수 follow/slice resolver를 `nonisolated`로 명시해 editor scroll-follow / split-slice tests의 Swift 6 actor-isolation warning source를 줄였다.
    - 2026-06-16 Dex export fixture warning pass에서 AVFoundation tiny-video writer/input/adaptor를 `@Sendable` 테스트 클로저에서 직접 캡처하지 않도록 writer context로 감싸고 Luma project test의 불필요한 `await`를 제거해 export feasibility test warning source를 줄였다.
    - 2026-06-16 Dex waveform low-res benchmark warning pass에서 Void 반환 benchmark mode wrapper 호출의 불필요한 `_ =`를 제거해 `WaveformLowResolutionCacheTests` warning source를 줄였다.
    - 2026-06-16 Dex voice/monetization test warning pass에서 `VoiceScriptAuthoringState`를 pure `nonisolated` value로 명시하고, launch-ad probe 및 voice recording export tests의 redundant/unused-result assertions를 정리했다.
    - 2026-06-16 Dex orientation policy lifetime pass에서 `TaptionOrientationPolicy`를 pure `nonisolated` policy namespace로 명시하고, hardware-keyboard orientation observer 해제 경로를 `TaptionAppDelegate.deinit`에 추가했다.
    - 2026-06-16 Dex home banner lifetime pass에서 `HomeBannerAdSizing`을 pure `nonisolated` sizing policy로 명시하고, rootViewController retry work item을 `LiveAdaptiveBannerContainerView.Coordinator.deinit`에서 해제하도록 수명 경계를 닫았다.
    - 2026-06-16 Dex AV1 ViewModel lifetime pass에서 `ContentViewModel.deinit`이 active AV1 transcode task/service 및 partial output까지 직접 닫도록 수명 누락을 보강했다.
    - 2026-06-16 Dex editor canvas input lifetime pass에서 `EditorCanvasView` disappear 시 deferred subtitle text-focus task, forced focus target, keyboard-hide pending bit, text input navigation controller state/callbacks를 함께 닫아 화면 재생성/전환 뒤 stale focus callback이 남지 않도록 했다.
    - 2026-06-16 Dex global keyboard shortcut lifetime pass에서 `GlobalKeyboardShortcutResponder`가 window에서 빠지거나 SwiftUI dismantle될 때 arrow-key repeat timer와 shortcut callbacks를 닫도록 해 외부 키보드 반복 입력이 stale view/callback으로 흘러가지 않게 했다.
    - 2026-06-16 Dex touch widget repeat lifecycle pass에서 `RepeatingStepperButton`의 repeat-start delay를 cancellable `DispatchWorkItem`으로 바꿔 popup dismiss/손떼기 이후 지연 예약이 action closure나 timer를 붙잡지 않게 했다.
    - 2026-06-16 Dex subtitle text input lifecycle pass에서 `SubtitleMultilineTextInputView`의 focus retry를 coordinator-owned cancellable work item으로 바꾸고, dismantle 시 `SubtitleMultilineUITextView` keyboard callbacks를 제거해 stale text view가 새 편집 세션을 건드리지 않게 했다.
    - 2026-06-16 Dex boundary handle lifecycle pass에서 `TimelineDiamondHandleView`의 arrow/diamond handle이 disappear될 때 long-press work item, release-grace token, local touch state를 닫아 사라진 handle의 stale touch feedback이나 moving-mode callback이 남지 않게 했다.
    - 2026-06-16 Dex viewport scrub lifecycle pass에서 `TimelineViewportScrubTouchOverlay` dismantle/window detach 시 active touch, playhead long-press work item, scrub callbacks를 정리해 사라진 viewport host가 stale scrub/long-press callback을 남기지 않게 했다.
    - 2026-06-18 Dex `01.00.10` pass에서 iPad 실기 로그 기반 keyboard hide 재등장 문제를 explicit hide intent / queued consume / refocus suppression 경로로 정리했다. 편집 모드 메인 플레이 위젯을 유지하고, 가로 키보드 편집 모드에서는 playback transport를 키보드 바로 위에 고정했으며, 비디오 탭 재생/정지를 edit mode에서도 유지하도록 수정했다.
    - 2026-06-19 Dex `01.00.11` pass에서 `.landscapeEditing` 전용 frame-host lane을 유지한 채 `EditorUIMode`를 순수 파생 enum으로 정리하고, keyboard hide 이후 landscape normal 복귀 정책을 owner seam으로 되돌렸다. 동시에 landscape editing 비디오 resize `ㄴ` 핸들 owner를 단일화하고, 비디오 폭 변화 시 timeline/editor 확장 계약과 orange/purple/green 앱 아이콘 refresh까지 release truth로 동기화했다.
  - 남은 일:
    1. [완료] findings를 `release-critical now / release-safe later / post-release` 문서 truth로 동기화 (`docs/old/RELEASE_CRITICAL_REFINDINGS.md`, historical reference)
    2. [완료] 현재 long-file seam 정리 1차 진행 (`AV1HEVCTranscodingService` lifecycle/failure context + `LumaProjectExport.swift` streaming package writer split)
    3. [분리 완료] clean build residual warning owner는 GoogleMobileAds framework umbrella header warning으로 확인했다. 앱 소스 suppress 대신 SDK 업데이트 추적 대상으로 유지한다.
    4. [완료] `AV1HEVCTranscodingService.swift`에서 ImageGenerator / VLC engine과 C callback context, AVFoundation export support 분리 완료
    5. [완료] `01.00.10 (45)` release closeout final code review / focused proof / TestFlight evidence를 묶음
    6. [완료] TestFlight upload evidence는 `01.00.10 (45)` 기준 `VALID` / `INTERNAL_ONLY`, delivery UUID `1e2f9233-0180-4972-8aeb-eb2a9afefb32`로 갱신함.
    7. [완료] `01.00.11 (46)` release closeout에서 `.landscapeEditing` frame-host lane / keyboard-dismiss policy owner / single `ㄴ` handle owner / app icon refresh를 version/docs/proof와 함께 동기화함.
    8. [완료] TestFlight upload evidence는 `01.00.11 (46)` 기준 `VALID` / `INTERNAL_ONLY`, delivery UUID `d7e8cf10-eca6-49ea-bd48-516d48285787`로 갱신함.
  - owner focus:
    - `Taption/UI/Release/ContentViewModel.swift`
    - `Taption/UI/Release/VideoTimelinePanels.swift`
    - `Taption/UI/Release/EditorCanvasView.swift`
    - `docs/HANDOFF.md`

- `VAD waveform speech-region highlight`를 first release 범위로 완성
  - 목적:
    - media load 이후 waveform lane 위에 speech-region highlight가 안정적으로 보이게 한다.
    - desktop benchmark와 현재 코드/테스트 evidence를 우선 truth로 유지하고, archived `docs/old/VAD_WAVEFORM_RELEASE_BRIEF.md`는 historical context로만 마지막 순위 참고한다.
  - 현재 상태:
    - speech-region extractor, async loader, cache, in-flight dedupe, overlay wiring까지 구현돼 있다.
    - `detectorSamples` 전체 PCM 누적은 제거됐고, energy refinement는 frame amplitude summary 기반으로 줄였다.
    - synthetic acceptance는 `flat tone does not flood full lane`, `noisy bed keeps short speech burst bounded`까지 잠겼다.
    - real fixture acceptance는 `repo no-audio fixture returns empty`, `local bench clip does not flood whole lane`까지 잠겼다.
    - cancel / reload stale-cache 쪽은 `stale request result ignored`, `settings-change latest-only deferred start` 회귀 테스트로 proof를 추가했다.
  - 남은 일:
    1. current focused proof를 release-closeout evidence에 묶기
    2. 실제 noisy fixture가 더 필요하면 acceptance clip만 추가
    3. license/runtime note를 release closeout wording으로 압축
  - owner focus:
    - `Taption/Core/Release/Media/AudioSpeechRegionExtractor.swift`
    - `Taption/Core/Release/Media/WaveformSpeechRegionAsyncLoader.swift`
    - `Taption/UI/Release/ContentViewModel.swift`
    - `Taption/UI/Release/VideoTimelinePanels.swift`
    - `docs/old/VAD_WAVEFORM_RELEASE_BRIEF.md` (historical / last-priority reference)
    - `docs/VAD_LICENSE_REVIEW.md`

- `first-release feature gating / internal-vs-release surface`를 실제 출시 기준으로 확정
  - 목적:
    - 첫 릴리즈 포함 / 제외 / 보류 기능을 runtime surface 기준으로 확정한다.
    - internal build와 release build가 서로 오염되지 않게 한다.
  - 현재 상태:
    - 문서 기준 cutline은 정리돼 있다.
    - runtime gating proof는 focused tests로 다시 확인했고, final wording proof는 release-closeout 기준으로 다시 묶어야 한다.
  - 남은 일:
    1. hidden / disabled / upsell surface proof 정리
    2. Help / App Store / popup wording 충돌 재점검
    3. `Settings > Internal` 기준과 release surface 기준을 다시 대조
  - owner focus:
    - `Taption/Core/Common/Monetization/*`
    - `Taption/UI/Release/ContentViewModel.swift`
    - `Taption/UI/Release/EditorCanvasView.swift`
    - `Taption/Core/Common/Help/HelpContent.swift`
    - `Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift`

- `release monetization proof`를 현재 release gate로 유지
  - 목적:
    - free path 광고 정책과 paid path 광고 제거 정책을 release 기준으로 증명한다.
    - same Apple account iPad purchase / restore proof를 current gate로 유지한다.
  - 현재 상태:
    - 정책/문서/코드 쪽 정리와 focused tests는 통과했지만, real-device proof는 여전히 weak evidence가 남아 있다.
    - AdMob top banner는 console/read-only 및 code-path proof까지는 확인했고, live serving proof는 여전히 부족하다.
  - 남은 일:
    1. connected iPad 기준 purchase / restore current-gate proof
    2. free banner / paid hidden-banner physical evidence 정리
    3. no-fill / review-pending / code-path 문제를 최종 분리
  - owner focus:
    - `Taption/Core/Common/Monetization/*`
    - `Taption/UI/Release/AdMobHomeBannerView.swift`
    - `Taption/UI/Release/ContentViewModel.swift`
    - `Reports/ReleaseGates/premium_cross_device_purchase_restore_2026-06-02.md`

- `release closeout` 준비
  - 목적:
    - 첫 공개 릴리즈에 필요한 focused evidence, version truth, iPad-only truth, commit/push 상태를 묶는다.
  - 현재 상태:
    - 앱 version/build truth는 `01.00.11 (46)` 기준으로 동기화됐고, TestFlight build 46은 App Store Connect에서 `VALID` / `INTERNAL_ONLY`로 확인됐다.
    - `iPad landscape + iPad portrait integrated edit mode` truth는 코드/문서에 반영돼 있다.
    - 남은 closeout risk는 `실기기 monetization evidence`다.
  - 남은 일:
    1. 변경 owner 중심 focused proof 다시 정리
    2. release notes / TestFlight / App Store metadata current truth 점검
    3. final code review 반영 후 release commit/push closeout
  - owner focus:
    - `Taption/Core/Common/AppVersion.swift`
    - `ios/taption.xcodeproj/project.pbxproj`
    - `Taption/Info.plist`
    - `docs/old/TESTFLIGHT_SETUP.md` (historical / last-priority reference)
    - `docs/HANDOFF.md`

### P1. Release-Adjacent But Not Launch Blockers

- `Luma / FCPXML / VLLO / video+subtitles export`는 release1 productization 대상에서 제외 유지
  - 목적:
    - 첫 릴리즈를 흔들지 않도록 post-release 또는 gated backlog로 남긴다.
    - 지금은 owner seam, gating, proof order만 정리하고 launch blocker로 취급하지 않는다.
  - 남은 일:
    1. release 이후 reopen 순서 유지
    2. wide move 없이 owner boundary와 proof order만 보존
    3. FCPXML/Luma 내보내기 기능은 베타 기능이므로 12번 도움말 설명에서도 제외하고 post-release 액션아이템으로 이관하여 추적 관리
    4. Luma `.lfpackage` 패키징은 스트리밍 ZIP writer로 안정화했지만, release1 UI 노출은 계속 `.hidden`/gated 상태로 유지
  - owner focus:
    - `Taption/Core/Export/*`
    - `Taption/UI/Common/SharedEditorViews.swift`
    - `Taption/UI/Release/ContentViewModel.swift`

### P2. Post-Release Next Roadmap

- `Mozilla RNNoise audio noise reduction integration`
  - 목적:
    - 이미 저장된 비디오 파일의 오디오 소음(Hum, Background noise 등)을 제거하는 오프라인 노이즈 리덕션 기능을 탑재한다.
    - C 기반 RNNoise 모델을 iOS Swift 프로젝트에 브릿징 연동하여 동작하도록 구현한다.
  - 남은 일:
    1. RNNoise C 소스 코드 및 모델 가속 가중치 파일 임포트
    2. Objective-C 브릿징 헤더 (`RNNoiseBridge.h`) 및 Swift 래퍼 (`RNNoiseDenoiser.swift`) 작성
    3. `AVAssetReader` / `AVAssetWriter` 파이프라인과 연동하여 비디오 오디오 디노이징 서비스 (`VideoAudioDenoiseService.swift`) 구현
    4. 비디오 수출(Export) 화면에 소음 제거 토글 옵션 UI 추가 및 연동
  - owner focus:
    - `Taption/Core/Audio/*`
    - `Taption/UI/Release/SubtitleStylePanelView.swift`
    - `Taption/UI/Release/ContentViewModel.swift`

- `shared portrait/iPhone strategy`를 다음 배치의 최우선 후속으로 유지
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
    - `Taption/UX/Common/EditorWidgetLayout.swift`
    - `Taption/UI/Release/EditorCanvasView.swift`
    - `Taption/UI/Release/TimelineViewportCanvas.swift`
    - `Taption/UI/Release/VideoTimelinePanels.swift`
    - `Taption/ContentView.swift`
    - `Taption/UI/Common/SharedEditorViews.swift`
    - `Taption/UI/Release/Pad/PadBottomMenuBarView.swift`
    - `Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift`
    - `Taption/Core/Common/Utilities/TaptionOrientationPolicy.swift`

## 우선순위 기준

- 로드맵 기준 1순위:
  - `first public release`를 닫는 증거와 코드 정리
- 로드맵 기준 2순위:
  - `release surface`와 `internal surface`의 gating 안정화
- 로드맵 기준 3순위:
  - `iPad portrait integrated edit mode` proof와 shared portrait architecture refinement
- 로드맵 기준 4순위:
  - `iPhone support`
- 로드맵 기준 5순위:
  - `Luma / VLLO / FCPXML / advanced export` 재오픈

## Hotfix Memo
- touch-widget completion / sensitivity / edge drag focus
- waveform / ruler direct scrub
- paired video + subtitle import recovery
- voice retry suppression
- split subtitle preview parity
- undo / redo focus follow
- subtitle boundary drag playhead snapping
