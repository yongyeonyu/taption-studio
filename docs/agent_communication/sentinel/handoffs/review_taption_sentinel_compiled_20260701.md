# Sentinel Compiled Review: Taption Systems & QA Codebase Audits

## Observation
1. **NLE/STT Parallel Architecture**: Under current architecture, Whisper STT progressive drafts, playhead updates, and timeline redraws are bound to the `@MainActor`. Concurrent background STT events and AVPlayer periodic ticks conflict, triggering synchronous timeline recalculations (renumbering, overlap corrections, sound/silence rows compilation) on the MainActor, resulting in micro-hitches and rendering latency.
2. **Large STT Model Lifecycle**: Model downloads are triggered whenever `installedWhisperMenuModelURL` returns `nil`. The installation state is evaluated based on the presence of `MelSpectrogram.mlmodelc` within the model folder. If the download or model compilation was interrupted, an incomplete directory structure causes a recurring download loop. The Medium multilingual model is currently locked because `isRuntimeDownloadSupported` is set to `false`.
3. **STT Medium Stuck Delete/Install State**: During deletion of Whisper models, the Hugging Face cache files (such as `.cache/huggingface/download/openai_whisper-medium` under directory cache depths) escape cleanup because `fileManager.enumerator` skips hidden dot-directories (via `.skipsHiddenFiles`). Additionally, only the lowest variant folder is deleted, leaving empty parent directories (like `models/<repo_owner>/<repo_name>/`) intact on disk. Interrupted migrations also leak double files, and temporary `CFNetworkDownload_*.tmp` files lack model tokens and escape deletion search patterns.
4. **Large File Refactoring Splitting Plan**: Seven Swift files in the codebase exceed the 2,000-line threshold. A structured splitting plan is needed to organize files into functional domains (`Core/Release`, `UI/Release`, and `test/Tests/UITests`) without modifying user-visible UI/UX or business policies.
5. **SubtitleFrameTrackView Splitting Design Draft**: `SubtitleFrameTrackView.swift` (2,073 lines) has been selected as the first candidate for splitting to prevent merge conflicts. The plan partitions the large file into 4 distinct roles (Cache, Subviews, Helpers, and Main View) while keeping private interaction scopes bound safely using internal visibilities.

## Logic Chain
- **MainActor Churn**: `applyWhisperProgressiveSnapshot` performs merging and sorting of subtitles synchronously on `@MainActor`. Since `timelineCache` is invalidated on every update, any playhead time update immediately triggers expensive derived state calculations synchronously on the MainActor.
- **Async Task Overhead**: `onTimeUpdate` observer uses nested `Task { @MainActor }` calls, leading to thread hops and playhead jitter.
- **Model Re-download Root Cause**: The helper method `isCompleteWhisperMenuModelDirectory` only validates the existence of the compiled `MelSpectrogram.mlmodelc` folder. Interrupted compilation results in a directory where the model binary might exist but the compiled spectrogram does not, forcing the runtime to discard the path and execute another download.
- **Medium Model Gate**: Medium multilingual model usage is constrained by `WhisperRecognitionModelExpansionGate.decision(for: .mediumMultilingual)`. This requires a signed local manifest (`WhisperRecognitionModelManifest`) and download proof (`WhisperRecognitionModelDownloadProof`) validating the hash to unlock execution.
- **Medium Stuck State Reasons**:
  - `fileManager.enumerator` uses `.skipsHiddenFiles`, causing the `.cache` dot-folder of Hugging Face to be skipped during directory-scanning deletion.
  - Deletion targets only `<variant>` folder. Parents `<repo_name>` and `<repo_owner>` are not pruned when empty.
  - Temporary files created during download (`CFNetworkDownload_*.tmp`) don't contain the token `openaiwhispermedium` or `mediummultilingual` and are skipped by token-matching scans.
- **SubtitleFrameTrackView Division**:
  - `SubtitleFrameTrackView+Cache.swift`: Extracts cache window resolutions and layouts (`SubtitleSegmentRetainedRenderWindowCache`, `SubtitleTimelineDisplayLineCache`, etc.).
  - `SubtitleFrameTrackView+Subviews.swift`: Extracts rendering overlay components (`SubtitleFrameTrackDynamicOverlayLayer`, `SubtitleFrameTrackLocalizedPlaybackVisualLayer`, etc.).
  - `SubtitleFrameTrackView+Helpers.swift`: Extracts computation helpers (`recordStaticRenderSurfaceRebuildIfNeeded`, `resolvedLongPressSelectionIDs`, layout rules).
  - `SubtitleFrameTrackView.swift`: Preserves main struct definitions, gestures, and `@StateObject` configurations (reducing to ~600 lines).

## Caveats
- Shifting `subtitles` to `SubtitleRepositoryActor` will require refactoring SwiftUI views that bind directly to `@Published var subtitles` to consume immutable cache snapshots.
- Concurrency and Sendable safety must be verified for all fields in `TimelineCache`, `FrameClockSegmentIndex`, and `PlaybackBoundarySnapshot` when crossing actor boundaries.
- Offline storage rules and iCloud exclusions must be applied to model paths so that OS low-disk-space cleanups do not delete downloaded files.
- Modifying deletion parameters to include hidden files must not delete unrelated app configuration or document files.
- Changing visibilities of extracted components from `private`/`fileprivate` to `internal` must be managed carefully within custom subfolders to prevent unintended namespace leakage.

## Conclusion

DEX_REVIEW_READY
역할: 센티널 (Sentinel Compiled Report v3)
범위: Taption parallel NLE/STT, Large STT lifecycle, Medium stuck state, Large file refactoring, SubtitleFrameTrackView split
읽은 파일:
- ios/Taption/UI/Release/ContentViewModel.swift
- ios/Taption/UI/Release/ContentViewModel+Playback.swift
- ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift
- ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift
- ios/Taption/Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift
- ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift
- ios/Taption/UX/Release/SubtitleTimelineRows.swift
- ios/Taption/UX/Release/VideoPlaybackUXController.swift
- ios/Taption/Core/Common/Utilities/DeviceResourceManager.swift
- ios/Taption/UX/Release/PlaybackPerformanceMonitor.swift
- ios/Taption/Core/Common/Diagnostics/PlaybackResourceSampler.swift
- ios/TaptionTests/UI/ContentViewModelTests.swift
- ios/Taption/test/BetaDeviceTestRunner.swift
- ios/Taption/UI/Release/SubtitleFrameTrackView.swift
- ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift
- ios/TaptionTests/UI/ContentViewModelTests+Edit.swift
- ios/TaptionUITests/TaptionUITests.swift

결론:
- **NLE/STT 병렬 구조**: Monolithic @MainActor 결합을 해제하기 위한 3계층 아키텍처(STTWorkerActor, SubtitleRepositoryActor, Playback/UI Coordinator) 및 dynamic resource governor 도입이 권장됩니다.
- **Large STT 생명주기**: 컴파일 실패 시 `MelSpectrogram.mlmodelc` 부재로 인해 재다운로드 루프가 발생하며, Medium 모델은 로컬 서명 매니페스트 및 DownloadProof 검증이 필요합니다.
- **Medium stuck 삭제 문제**: `fileManager.enumerator`가 `.skipsHiddenFiles` 옵션으로 작동하여 `.cache` dot-directory 내 찌꺼기가 잔류하며, 리프 폴더만 지워지고 상위 빈 폴더가 방치됩니다. 임시 `CFNetwork` 다운로드 파일은 토큰 매칭이 불가능합니다.
- **대형 파일 분할 계획**: 2,000라인을 초과하는 7개 스펙 파일의 점진적/안전한 분할 우선순위를 식별했으며, `WhisperRecognitionSkeleton.swift`와 `ContentViewModel+WhisperProgressiveRecognition.swift`를 1순위로 리팩토링합니다.
- **SubtitleFrameTrackView 분할**: 2,073라인의 대형 뷰 소스 파일을 Cache, Subviews, Helpers, Main View의 4개 파일로 역할 분담하는 최적화 분할 설계안을 수립했습니다.

findings:
1. **메인 액터 독점 및 렉**:
   - `applyWhisperProgressiveSnapshot`에서 병합/renumbering 연산이 메인 스레드 점유.
   - 재생 중 `timelineCache` 무효화 시 derived state 동기 계산 병목 및 AVPlayer observer 내 Task 스케줄링 홉으로 지터 유발.
2. **STT 모델 재다운로드 원인**:
   - `isCompleteWhisperMenuModelDirectory`가 `MelSpectrogram.mlmodelc` 폴더 존재 여부만 검사하여, 미완성 상태의 폴더 유입 시 반복적인 다운로드 강제 유발.
3. **Medium stuck 삭제 누락**:
   - `whisperMenuRecursiveDeleteCandidateURLs` 내 숨김 파일 스킵 옵션으로 인한 `.cache/huggingface` 청소 누락.
   - 부모 폴더 `<repo_owner>/<repo_name>` 디렉토리 미정리 및 `CFNetworkDownload_*.tmp` 임시 파일 감지 누락.
4. **SubtitleFrameTrackView 쪼개기 구성**:
   - `SubtitleFrameTrackView+Cache.swift`로 캐시/해상도 윈도우 인스턴스 전담 격리.
   - `SubtitleFrameTrackView+Subviews.swift`로 하위 SwiftUI Overlay/Playback Visual Layer 격리.
   - `SubtitleFrameTrackView+Helpers.swift`로 성능 로깅 및 연산 헬퍼 격리.
   - `SubtitleFrameTrackView.swift` 본체는 메인 바디 렌더링 및 제스처 바인딩만 보존하여 ~600라인 수준으로 축소.

defer:
- OS 수준의 저장 공간 부족 알림 시점에서의 자동 클리닝 연동 설계.
- Apple SpeechAnalyzer 네이티브 API 적용 및 써드파티 Whisper 모델 하드코딩 변경.

덱스 확인 포인트:
- `SubtitleFrameTrackView` 분할 뷰들의 internal 가시성 조율 과정에서 외부 네임스페이스 오염 방지를 위한 하위 그룹 디렉토리 패키징 고려.
- 모델 삭제 시 숨김 폴더 탐색용 `.skipsHiddenFiles` 비활성화 및 상위 디렉토리 재귀적 정리 헬퍼 `pruneEmptyParentDirectories` 도입.
- `ContentViewModelTests.swift`에 숨김 캐시와 빈 상위 디렉토리 정리 검증용 단위 테스트 `testWhisperMenuDeleteCleansHiddenCacheAndEmptyParentDirs` 추가.
- 리팩토링 중 NLE 제스처 정밀도 회귀 여부를 감지하기 위한 `BetaDeviceTestRunner` 자동화 검증 병행 실행.

## Verification Method
1. Static boundary analysis: Verify actor isolation, task hopping, and `Sendable` conformance.
2. Deletion cleanliness validation: Check disk paths on device to confirm no empty `<repo_owner>` or hidden `.cache` folders remain post-delete.
3. Unit testing: Write and run `testWhisperMenuDeleteCleansHiddenCacheAndEmptyParentDirs` inside `ContentViewModelTests.swift`.
4. Splitting safety checks: Compare file checksums and compile logs post-refactoring to guarantee functional identity.
