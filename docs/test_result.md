# test_result.md

이 문서는 **최신 useful verification snapshot만** 남긴다. 오래된 상세 이력은 `Reports/Logs/`, `Reports/Snapshots/`, git history에 맡긴다.

## Current Verification Snapshot
- date: `2026-06-21`
- branch: `main`
- release target: `01.00.12 build 47 iPad keyboard-hide stabilization`
- workspace: latest connected-iPad log pass keeps keyboard-retention navigation behavior, but blocks stale retention, focus shields, and stale focused-text flags while an explicit software-keyboard hide is in progress.

## Focused Proof Already Collected
- 01.00.12 keyboard-hide stabilization release closeout
  - `TaptionTests.swift` release checkpoint assertion updated to `01.00.12`
  - focused keyboard hide policy/controller slices passed:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests -only-testing:TaptionTests/EditorTextInputNavigationControllerTests -only-testing:TaptionTests/KeyboardNavigationOverlayPolicyTests -quiet`
  - version validation passed:
    `Scripts/validate_version.sh`
  - generic iOS build passed:
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - connected iPad install/launch passed:
    `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh`
  - TestFlight build 47 archive/export/upload passed:
    `ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.12-47.xcarchive" ALLOW_PROVISIONING_UPDATES=1 Scripts/archive_testflight.sh`,
    `ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.12-47.xcarchive" EXPORT_PATH="$PWD/Reports/TestFlightExport/01.00.12-47" ALLOW_PROVISIONING_UPDATES=1 Scripts/export_testflight_ipa.sh`,
    `IPA_PATH="$PWD/Reports/TestFlightExport/01.00.12-47/Taption.ipa" Scripts/upload_testflight.sh`
  - App Store Connect result: `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`, `BUNDLE-VERSION: 47`, `BUILD-AUDIENCE-TYPE: INTERNAL_ONLY`, delivery UUID `bd84107a-fd57-40da-bc25-ed33c6a199d2`
- 01.00.11 landscape-editing frame-lane / mode-policy release closeout
  - `TaptionTests.swift` release checkpoint assertion updated to `01.00.11`
  - focused frame-layout and mode-policy slices passed:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests -only-testing:TaptionTests/EditorFrameLayoutTests -only-testing:TaptionTests/EditorUIModeTests -only-testing:TaptionTests/KeyboardNavigationOverlayPolicyTests -quiet`
  - focused layout regression slices passed:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/EditorWidgetLayoutTests -only-testing:TaptionTests/TimelineTrackpadSurfaceLayoutTests -quiet`
  - focused landscape UI smoke passed:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelineEditModeLandscapeKeyboardHideDismissesEditMode -only-testing:TaptionUITests/TaptionUITests/testTimelineEditModeLandscapeKeepsZoomWidgetBesideVideoRail -quiet`
  - version validation passed:
    `Scripts/validate_version.sh`
  - generic iOS build passed:
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - connected iPad install/launch passed:
    `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh`
  - TestFlight build 46 archive/export/upload passed:
    `ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.11-46.xcarchive" ALLOW_PROVISIONING_UPDATES=1 Scripts/archive_testflight.sh`,
    `ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.11-46.xcarchive" EXPORT_PATH="$PWD/Reports/TestFlightExport/01.00.11-46" ALLOW_PROVISIONING_UPDATES=1 Scripts/export_testflight_ipa.sh`,
    `IPA_PATH="$PWD/Reports/TestFlightExport/01.00.11-46/Taption.ipa" Scripts/upload_testflight.sh`
  - App Store Connect result: `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`, `BUNDLE-VERSION: 46`, `BUILD-AUDIENCE-TYPE: INTERNAL_ONLY`, delivery UUID `d7e8cf10-eca6-49ea-bd48-516d48285787`
- 01.00.10 keyboard/playback/layout release closeout
  - `TaptionTests.swift` release checkpoint assertion updated to `01.00.10`
  - focused keyboard hide and navigation policy slices passed:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -packageAuthorizationProvider netrc -only-testing:TaptionTests/EditorTextInputNavigationControllerTests -only-testing:TaptionTests/KeyboardNavigationOverlayPolicyTests -only-testing:TaptionTests/SubtitleEditModeCoordinatorTests -quiet`
  - focused edit-mode playback/widget layout slice passed:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -packageAuthorizationProvider netrc -only-testing:TaptionTests/EditorWidgetLayoutTests -quiet`
  - version validation passed:
    `Scripts/validate_version.sh`
  - generic iOS build passed:
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -packageAuthorizationProvider netrc build -quiet`
  - TestFlight build 45 archive/export/upload passed:
    `ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.10-45.xcarchive" ALLOW_PROVISIONING_UPDATES=1 Scripts/archive_testflight.sh`,
    `ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.10-45.xcarchive" EXPORT_PATH="$PWD/Reports/TestFlightExport/01.00.10-45" ALLOW_PROVISIONING_UPDATES=1 Scripts/export_testflight_ipa.sh`,
    `IPA_PATH="$PWD/Reports/TestFlightExport/01.00.10-45/Taption.ipa" Scripts/upload_testflight.sh`
  - App Store Connect result: `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`, `BUNDLE-VERSION: 45`, `BUILD-AUDIENCE-TYPE: INTERNAL_ONLY`, delivery UUID `1e2f9233-0180-4972-8aeb-eb2a9afefb32`
- 01.00.09 release & compiler timeout follow-up
  - `TaptionTests.swift` release checkpoint assertion updated to `01.00.09`
  - `SubtitleSegmentDragPreviewPolicyTests.bodyMovePreviewReordersNeighborBeforeCommit` targetStartFrame adjusted to 95 to verify drag reordering under `rightMoveInsertionCountsByEndFrame: true`
  - SwiftUI sub-expressions in `SubtitleFrameTrackView.swift` extracted to local constants to resolve Swift compiler type-check timeout
  - main app simulator build passed:
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' build -quiet`
  - TaptionTests simulator unit tests passed (100% green):
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests -quiet`
- June 17 iPad log keyboard/focus/widget follow-up
  - focused policy tests passed:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -packageAuthorizationProvider netrc -only-testing:TaptionTests/TimelineTrackpadSurfaceLayoutTests -only-testing:TaptionTests/TaptionOrientationPolicyTests -only-testing:TaptionTests/KeyboardNavigationOverlayPolicyTests -quiet`
  - portrait-integrated control-column geometry and `input_trackpad_control_layout` UI diagnostics smoke passed:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -packageAuthorizationProvider netrc -only-testing:TaptionUITests/TaptionUITests/testPortraitTimelineEditModeMatchesNormalSpecialWidgetGeometryAndLogsLayout -parallel-testing-enabled NO -quiet`
  - landscape zoom-widget UI smoke passed:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -packageAuthorizationProvider netrc -only-testing:TaptionUITests/TaptionUITests/testTimelineEditModeLandscapeKeepsZoomWidgetOnRight -parallel-testing-enabled NO -quiet`
  - keyboard-retention UI audit passed:
    `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -packageAuthorizationProvider netrc -only-testing:TaptionUITests/TaptionUITests/testTimelineEditModeKeyboardAuditKeepsKeyboardAfterNextBurstThenGlobalCanvasScrub -parallel-testing-enabled NO -quiet`
  - generic iOS build passed:
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -packageAuthorizationProvider netrc build -quiet`
  - TestFlight build 44 archive/export/upload passed:
    `ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.09-44.xcarchive" ALLOW_PROVISIONING_UPDATES=1 Scripts/archive_testflight.sh`,
    `ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.09-44.xcarchive" EXPORT_PATH="$PWD/Reports/TestFlightExport/01.00.09-44" ALLOW_PROVISIONING_UPDATES=1 Scripts/export_testflight_ipa.sh`,
    `IPA_PATH="$PWD/Reports/TestFlightExport/01.00.09-44/Taption.ipa" Scripts/upload_testflight.sh`
  - App Store Connect result: `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`, `BUNDLE-VERSION: 44`, `BUILD-AUDIENCE-TYPE: INTERNAL_ONLY`, delivery UUID `37d276c8-a6b1-4c35-8bbd-8dea095135a4`
- voice retry suppression
  - `ContentViewModelTests` 145 passed
- paired video + subtitle import recovery
  - `PairedFileResolverTests` + `ContentViewModelTests` 163 passed
  - `2026-05-31` decorated subtitle companion lookup now prefers the plain canonical MP4 over derived `_자막입힘` / `_자막소스` video variants
  - `2026-05-31` device logs confirmed iOS granted MP4 scope only; folder-scope fallback now re-presents the picker and reloads the matching SRT after access is granted
- touch-widget completion / sensitivity / viewport behavior
  - `TimelineTrackpadCompletionPolicyTests` / `TimelineTrackpadGesturePolicyTests` / `TimelineViewportStateTests` 40 passed
  - UI smoke `testTrackpadDragKeepsMovedFrameAfterRelease` 1 passed
  - `2026-05-31` playback-centered drag-start jump hotfix: generic iOS app build + generic iOS test build passed without simulator
  - release 직전 connected iPad install succeeded; launch retry was blocked because the physical device was locked
- split subtitle preview parity + boundary/playhead snap
  - `SubtitleTimelineRowsTests` 67 passed
- subtitle move / single-gap close hardening
  - `SubtitleFrameTrackGestureManagerTests` passed
  - `ContentViewModelTests` passed
  - `SubtitleTimelineRowsTests` passed
  - `Scripts/validate_version.sh` passed for `01.00.05 (30)`
  - generic iOS build passed with `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - connected iPad build/install/launch passed via `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ios/Scripts/install_connected_device.sh`
- 01.00.08 release closeout
  - `Scripts/validate_version.sh` passed for `01.00.08 (40)` before archive/upload
  - `git diff --check` passed
  - build 40 focused keyboard/lock regression slice passed:
    `EditorTextInputNavigationControllerTests`,
    `KeyboardNavigationOverlayPolicyTests`
  - focused release/lifecycle slice passed:
    `TaptionTests`, `SubtitleMultilineTextInputViewTests`,
    `EditorTextInputNavigationControllerTests`,
    `SubtitleBoundaryHandleVisualPolicyTests`,
    `TimelineViewportLayoutTests`
  - generic iOS build passed:
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - TestFlight upload succeeded for `01.00.08 (40)`:
    delivery UUID `96ce3554-f22e-43a4-aeff-5e285f8c5c5a`,
    build status `VALID`, import status `VALID`, audience `INTERNAL_ONLY`
- 01.00.08 build 41 keyboard/layout follow-up
  - focused keyboard/layout slice passed:
    `TimelineTrackpadSurfaceLayoutTests`,
    `EditorWidgetLayoutTests`
  - generic iOS build passed:
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- AV1 retry cleanup follow-up
  - `git diff --check` passed
  - focused AV1-adjacent slice passed:
    `VideoPlaybackCodecRegistrationTests`,
    `BurnedSubtitleVideoEncodingPolicyTests`,
    `ContentViewModelTests`
  - generic iOS build passed:
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- AV1 engine split follow-up
  - profile/config DTO moved to `AV1HEVCTranscodeConfigurations.swift`
  - ReaderWriter fallback moved to `AV1ReaderWriterHEVCTranscoder.swift`
  - ImageGenerator fallback moved to `AV1ImageGeneratorHEVCTranscoder.swift`
  - VLC frame-stream engine and C callback/frame-writer context moved to `AV1VLCVideoOnlyHEVCTranscoder.swift`
  - AVFoundation export configuration/progress/runner/preset/file-extension support moved to `AV1HEVCAVFoundationExportSupport.swift`
  - `AV1HEVCTranscodingService.swift` reduced from 2,179 to 964 lines
  - `git diff --check` passed
  - focused AV1-adjacent slice passed:
    `VideoPlaybackCodecRegistrationTests`,
    `BurnedSubtitleVideoEncodingPolicyTests`,
    `ContentViewModelTests`
  - generic iOS build passed:
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Luma package writer split follow-up
  - streaming ZIP writer moved to `LumaStoreZipWriter.swift`
  - `LumaProjectExport.swift` reduced from 1,603 to 1,333 lines
  - zero-byte and Unicode ZIP entry byte-integrity coverage added
  - `git diff --check` passed
  - focused Luma slice passed:
    `LumaProjectExportLayoutTests`
  - generic iOS build passed:
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Subtitle video export render buffer split follow-up
  - CVPixelBuffer attribute / clear / bitmap context ownership moved to `SubtitleVideoExportRenderBuffers.swift`
  - `SubtitleVideoExportRenderer.swift` reduced from 1,415 to 1,355 lines
  - buffer helper direct coverage and opt-in one-frame actual encoder path coverage added
  - `git diff --check` passed
  - focused subtitle video export slice passed:
    `SubtitleVideoExportRendererTests`
- Waveform shared extraction cancellation follow-up
  - waveform peak and speech-region memoizers now release cancelled waiters before shared extraction results can populate cache
  - cancelled in-flight retry cache-pollution coverage added for waveform and VAD speech regions
  - removed unused cache-store helpers left over after waiter-token memoizer ownership moved into the shared loaders
  - focused waveform slice passed:
    `WaveformAsyncLoaderTests`,
    `WaveformSpeechRegionAsyncLoaderTests`
  - generic iOS build passed:
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- FCPXML include-video packaging cancellation cleanup
  - moved relative-video copy/XML packaging out of nested `Task.detached` and into a `nonisolated` helper so file work stays off MainActor while parent export task cancellation remains structured
  - focused FCPXML slice passed:
    `FinalCutProjectExportTests`,
    `ContentViewModelTests/premiumFCPXMLIncludeVideoReportsInProgressStateBeforePickerPresentation`,
    `ContentViewModelTests/premiumFCPXMLExportExcludeVideoPreparesSubtitleOnlyProjectAutomatically`
  - generic iOS build passed:
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - version validation passed:
    `ios/Scripts/validate_version.sh`
- Luma project IO actor-boundary cleanup
  - moved existing-project inspect/inject and new `.lfpackage` creation out of the view-model actor via `nonisolated` helpers
  - added a tracked Luma preparation task owner, editor-exit cleanup, and ZIP writer cancellation checkpoints before write, central directory, CRC, and payload chunk loops
  - focused Luma slice passed:
    `ContentViewModelTests/premiumLumaNewProjectPreparesPackageAutomatically`,
    `ContentViewModelTests/exitEditorSessionClearsLoadedWorkspaceState`,
    `LumaProjectExportLayoutTests`,
    `LumaProjectRefactorTests`
  - generic iOS build passed:
    `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - version validation passed:
    `ios/Scripts/validate_version.sh`
- Test stdout cleanup follow-up
  - assertion-free localization bundle debug print test removed
  - optional Luma manual-config test no longer prints skipped/config/generated path logs
  - focused test-log cleanup slice passed:
    `AppUILocalizationTests`,
    `LumaProjectRefactorTests`
- Subtitle video export task cancellation cleanup
  - removed nested `Task.detached` wrappers around nonisolated async subtitle-video render calls
  - focused export slice passed:
    `SubtitleVideoExportRendererTests`,
    `BurnedSubtitleVideoEncodingPolicyTests`,
    `ExportStateModelTests`
- undo / redo focus-to-change
  - `ContentViewModelTests` + `SubtitleEditHistoryFocusResolverTests` 150 passed
- current identity/build proof
  - `2026-06-04` generic iOS build passed with `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build CODE_SIGNING_ALLOWED=NO`
  - `2026-06-04` live docs/helper scripts realigned to `taption.xcodeproj` / `Taption` / `com.taption.app`
  - `2026-06-04` test target filenames/classes realigned to `TaptionTests` / `TaptionUITests`

## Device / Runtime Notes
- connected iPad install 및 launch는 `2026-06-14` 기준으로 성공적으로 완료되었습니다. 최신 장치 identity는 `소설가유모씨의 iPad` / `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`입니다.
- **[2026-06-13 P0/P1 및 사용자 패치 반영]**
  - `PhotoLibraryVideoPlaybackPipeline.swift`에서 사진첩 비디오 에셋 로드 시 비동기 `continuation`이 `isDegraded == true` 상태에서 중복 호출되어 `fatalError` 크래시를 유발할 수 있는 결함을 수정하였습니다.
  - `EditorCanvasView.swift`에서 하드웨어 키보드 연결 시 소프트웨어 키보드 비노출로 인해 `keyboardDidHideNotification`이 수신되지 않아 자막 에디터가 편집 모드에 갇히는(Focus Trap) 문제를 해결하기 위해 `isKeyboardRetentionActive` 해제 시 `keyboardHeight <= 80`이면 직접 `finalizeKeyboardDismissIfNeeded()`를 호출하도록 수정하였습니다.
  - **[사용자 반영]** `EditorCanvasView.swift`에서 텍스트 편집 중(`editorMode.isEditing == true`)에 `onMoveUp` 및 `onMoveDown` 액션 시 단순 이전/다음 자막 선택이 아닌 `moveKeyboardNavigationUp()` 및 `moveKeyboardNavigationDown()`을 호출하여 활성 키보드 포커스 네비게이션이 동작하도록 교정하였습니다.
  - `DoubleTapLocationFilter.swift`의 `SharedDoubleTapLocationFilterStore`에 `@MainActor` 격리 조치를 완료하였습니다.
  - `VoiceInputLiveVADCapture.swift`에서 AVAudioEngine 백그라운드 오디오 스레드 탭 콜백의 `capture` 호출을 `Task { @MainActor in ... }`으로 안전하게 래핑하여 데이터 레이스 위험을 방지하였습니다.
  - `SubtitleFrameTrackGestureManager+Drag.swift`에서 단일 경계 화살표 기반의 전체 이동(`.singleEdgeMove`) 모드 시 옐로우 삽입 커서(`segmentMoveInsertionCursorFrame`) 계산에 드래그 방향 판단을 추가하여, 왼쪽 드래그 시 왼쪽 시작점, 오른쪽 드래그 시 오른쪽 끝점에 커서 앵커가 올바르게 맞춰지도록 수정하였습니다.
  - 위 수정 사항 및 유저 수정 사항들을 실기기(소설가유모씨의 iPad)에 다시 배포하여 정상 빌드 및 설치/자동 실행을 확인하였습니다.
- connected iPad에서 `TimelineViewportStateTests`만 직접 실행하려 하면 현재 `com.taption.appUITests.xctrunner` provisioning 부재 때문에 스킴 빌드 단계에서 중단됩니다.
- `TaptionTests` 타깃 단독 build failure note is historical reference only and should be rechecked live before acting on it.
- `2026-06-13` batch는 실기기 설치 및 실행 검증을 포함하여 성공적으로 확인되었습니다.

## Useful Artifacts
- latest morning report: `Reports/Morning/latest.md`
- latest generic snapshots:
  - `Reports/Snapshots/latest.png`
  - `Reports/Snapshots/latest_app.png`
- latest touch-widget drag smoke log:
  - `Reports/Logs/ui-test-trackpad-edge-drag-release.log`
- split preview proof:
  - `Reports/Snapshots/split-popup-preview-final.png`
- device logs:
  - `Reports/Logs/device-build.log`
  - `Reports/Logs/device-install.log`
  - `Reports/Logs/device-launch.log`

## Current Gap
- 남은 큰 제품 결정은 웨이브폼 amplitude 표시 정책이며, Swift 6/AVFoundation warning 잔량은 future cleanup batch로 분리 관리하는 편이 안전하다.
