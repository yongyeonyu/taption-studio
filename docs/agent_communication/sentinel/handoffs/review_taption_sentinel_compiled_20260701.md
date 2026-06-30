# Sentinel Compiled Review: NLE/STT Parallel Architecture & Large STT Model Lifecycle

## Observation
1. **NLE/STT Parallel Architecture**: Under current architecture, Whisper STT progressive drafts, playhead updates, and timeline redraws are bound to the `@MainActor`. Concurrent background STT events and AVPlayer periodic ticks conflict, triggering synchronous timeline recalculations (renumbering, overlap corrections, sound/silence rows compilation) on the MainActor, resulting in micro-hitches and rendering latency.
2. **Large STT Model Lifecycle**: Model downloads are triggered whenever `installedWhisperMenuModelURL` returns `nil`. The installation state is evaluated based on the presence of `MelSpectrogram.mlmodelc` within the model folder. If the download or model compilation was interrupted, an incomplete directory structure causes a recurring download loop. The Medium multilingual model is currently locked because `isRuntimeDownloadSupported` is set to `false`.

## Logic Chain
- **MainActor Churn**: `applyWhisperProgressiveSnapshot` performs merging and sorting of subtitles synchronously on `@MainActor`. Since `timelineCache` is invalidated on every update, any playhead time update immediately triggers expensive derived state calculations synchronously on the MainActor.
- **Async Task Overhead**: `onTimeUpdate` observer uses nested `Task { @MainActor }` calls, leading to thread hops and playhead jitter.
- **Model Re-download Root Cause**: The helper method `isCompleteWhisperMenuModelDirectory` only validates the existence of the compiled `MelSpectrogram.mlmodelc` folder. Interrupted compilation results in a directory where the model binary might exist but the compiled spectrogram does not, forcing the runtime to discard the path and execute another download.
- **Medium Model Gate**: Medium multilingual model usage is constrained by `WhisperRecognitionModelExpansionGate.decision(for: .mediumMultilingual)`. This requires a signed local manifest (`WhisperRecognitionModelManifest`) and download proof (`WhisperRecognitionModelDownloadProof`) validating the hash to unlock execution.

## Caveats
- Shifting `subtitles` to `SubtitleRepositoryActor` will require refactoring SwiftUI views that bind directly to `@Published var subtitles` to consume immutable cache snapshots.
- Concurrency and Sendable safety must be verified for all fields in `TimelineCache`, `FrameClockSegmentIndex`, and `PlaybackBoundarySnapshot` when crossing actor boundaries.
- Offline storage rules and iCloud exclusions must be applied to model paths so that OS low-disk-space cleanups do not delete downloaded files.

## Conclusion

DEX_REVIEW_READY
역할: 센티널 (Sentinel Compiled Report)
범위: NLE/STT parallel architecture & Large STT model lifecycle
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

결론:
- Taption의 병렬 처리 구조는 메인 스레드 결합(monolithic view model)으로 인한 재생 hitch가 발생하고 있습니다. 백그라운드 Repository Actor 도입 및 재생 상태에 따라 Whisper Worker 동시성을 조절하는 Dynamic Resource Governor 도입이 권장됩니다.
- Whisper STT 모델의 재다운로드 루프는 `MelSpectrogram.mlmodelc` 누락으로 인해 발생하며, Medium 모델은 로컬 서명 매니페스트 및 download proof 검증을 통해서만 다운로드 권한이 해제됩니다.

findings:
1. **메인 액터 독점 및 결합 병목 (Monolithic @MainActor State)**:
   - `applyWhisperProgressiveSnapshot`에서 보호 자막 영역과 신규 영역 병합, 정렬, renumbering 연산이 메인 스레드에서 직접 일어남.
   - 재생 중 `timelineCache` 만료로 인한 derived state 동기 계산 병목 및 AVPlayer observer 내 불필요한 비동기 Task 스케줄링 홉으로 인한 지터.
2. **동적 리소스 제어 한계**:
   - `DeviceResourceManager`가 스펙별 Concurrency만 최초 1회 정적으로 결정하며, 재생 도중 thermal state 상승이나 dropped frames 발생 시 background worker에 대한 백프레셔(동시성 축소/중지) 피드백이 부재함.
3. **STT 모델 재다운로드 원인**:
   - `isCompleteWhisperMenuModelDirectory` 검사 시 컴파일 아티팩트인 `MelSpectrogram.mlmodelc` 디렉토리 존재 여부만 기준으로 판단하여, 비정상 종료 시 컴파일되지 않은 불완전 폴더로 인한 반복 재다운로드 유발.
4. **Medium STT Fallback 게이트**:
   - `mediumMultilingual`은 런타임 다운로드 지원 플래그(`isRuntimeDownloadSupported`)가 비활성화되어, 배포용 매니페스트 및 로컬 DownloadProof SHA-256 검증 구조가 확보된 경우에만 우회 허용됨.

defer:
- Apple SpeechAnalyzer 네이티브 API 마이크로 스파이크 적용 및 외부 패키지 실 기기 통합.
- 모델 오프라인 보호 플래그 설정 및 iCloud 백업 대상 제외 (Application Support 보존).
- Medium 모델용 매니페스트 배포 인프라 및 로컬 검증 체계 구현.

덱스 확인 포인트:
- `SubtitleRepositoryActor`와 SwiftUI 뷰 바인딩 및 기존 Undo/Redo 기록 구조 스레드 격리.
- `TimelineCache` 내부 데이터 구조(`FrameClockSegmentIndex`, `PlaybackBoundarySnapshot` 등)의 `Sendable` 준수 검증.
- `MelSpectrogram.mlmodelc` 폴더 검증 이외에 하위 구성 요소 손상을 감지할 validation 강화.
- `largeMultilingual` 모델 사용 시 Small pipeline proof 완료 상태와 UI 가이드라인 간 조율.

## Verification Method
1. Static boundary analysis: Verify actor isolation, task hopping, and `Sendable` warnings.
2. Log profiling: Monitor `whisper_menu_model_download_completed`, `whisper_menu_model_recognition_prepare_completed`, and `whisper_progressive_review_snapshot` on physical iPads.
3. Performance constraints validation: Benchmark timeline rendering FPS (target ≥ 110) and CPU p95 (target ≤ 65) under concurrent background STT tasks.
