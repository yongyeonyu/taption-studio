DEX_REVIEW_READY
역할: 한결
범위: ios/Taption/UI/Release/ContentViewModel+Playback.swift, ios/Taption/UI/Release/EditorCanvasView+Actions.swift, ios/Taption/UI/Release/VideoTimelinePanels.swift, ios/Taption/UI/Release/ContentViewModel+Waveform.swift, ios/Taption/Core/Release/Media/WaveformAsyncLoader.swift, ios/Taption/Core/Release/Media/WaveformSpeechRegionAsyncLoader.swift, ios/Taption/Core/Release/Media/AudioWaveformExtractor.swift, ios/Taption/Core/Release/Media/AudioSpeechRegionExtractor.swift
읽은 파일:
- [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)
- [EditorCanvasView+Actions.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Actions.swift)
- [VideoTimelinePanels.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoTimelinePanels.swift)
- [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift)
- [AudioWaveformExtractor.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/AudioWaveformExtractor.swift)
- [AudioSpeechRegionExtractor.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/AudioSpeechRegionExtractor.swift)
- [WaveformAsyncLoader.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/WaveformAsyncLoader.swift)
- [WaveformSpeechRegionAsyncLoader.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/WaveformSpeechRegionAsyncLoader.swift)
결론: 일반 모드 재생 시 플레이헤드가 멈추는 오작동의 주요 원인은 스크러빙 제스처 완료 해제 시점의 lingering `activeTimelineScrubPreviewFrame` 상태 또는 버퍼 부족(0.1s 미만)에 의한 AVPlayer Stall 현상입니다. 대용량 미디어 로드 병목은 Waveform 로딩을 우선 완료하고, VAD 연산을 순차적/점진적(Sequential Progressive) 구간별 청크 단위로 오프로딩하여 해소하는 설계를 제안합니다.

findings:
### 1) Likely Owner Seam
- **플레이헤드 제어**: `ContentViewModel+Playback.swift` 내의 `syncPlaybackState(currentTime:)` 및 `TimelineViewportCanvas.swift` 내의 `TimelineViewportScrubModifier`의 제스처 완료 시점 콜백.
- **파형/VAD 로더**: `WaveformAsyncLoader.swift` 및 `WaveformSpeechRegionAsyncLoader.swift` 의 비동기 `Task` 팩토리 및 `AudioSpeechRegionExtractor.swift` 의 디코딩 루프.

### 2) Root-Cause 후보
- **플레이헤드 고정(Stuck) 현상**:
  - **가설 A (Lingering Scrub State)**: `TimelineViewportScrubModifier` 에서 제스처 조작(스크러빙)이 끝났음에도 `activeTimelineScrubPreviewFrame` 이 `nil`로 클리어되지 않아 `syncPlaybackState`가 실제 플레이어 재생 시간 대신 과거 스크러빙 프레임 값으로 뷰포트 상태를 강제 오버라이드하고 고정함.
  - **가설 B (AVPlayer Stall)**: high-tier의 `preferredForwardBufferDuration` 이 0.0초이고 `automaticallyWaitsToMinimizeStalling`이 `false`인 극한 상태에서 대용량 비디오 재생 시작 시, 디코더 버퍼링 부족으로 인해 재생이 실제로는 시작되지 못해 주기적 타이머(`periodicTimeObserver`) 이벤트가 메인 스레드로 발행되지 않음.
- **대용량 파일 로딩 랙**:
  - 파형(Waveform)과 VAD 데이터 전체를 한꺼번에 동기식 루프(`readPeaks`, `readSpeechRanges`)로 디코딩하므로 스레드 블로킹 및 엄청난 스케줄링 랙 유발.

### 3) 최소 수정 계획
- **재생 시 스크러빙 프리뷰 확실히 해제**:
  - `togglePlayback` 뿐만 아니라 일반 타임라인 재생 토글 진입 시점에 `activeTimelineScrubPreviewFrame = nil` 설정을 강제하고, 제스처가 취소되거나 완료될 때 예외 없이 스크러빙 상태를 릴리즈하는 가드 적용.
- **Waveform First / VAD Sequential Progressive 설계**:
  - **Waveform First**: 상대적으로 가벼운 Waveform 로딩을 최우선으로 완료해 즉시 타임라인 파형을 드로잉.
  - **Sequential Progressive VAD**: 오디오 VAD 추출 작업은 Waveform이 완성된 후에 연쇄적으로 트리거하되, 대용량 파일의 경우 전체 구간이 아닌 일정 청크 시간 단위(예: 2분)로 나누어 점진적으로 추출 결과를 노출하여 타임라인에 누적 렌더링.
  - **스레드 분리**: `AudioSpeechRegionExtractor.load` 내의 무거운 루프를 Waveform과 동일하게 `withCheckedThrowingContinuation` 및 백그라운드 큐로 감싸 메인 스레드 유휴성 보장.

### 4) Focused Tests/Checks
- `AudioSpeechRegionExtractorTests` 에서 Progressive Chunk VAD 동작 무결성 및 메모리 오버헤드 테스트.
- 스크러빙 제스처를 진행하다 재생을 누르는 엣지 케이스 자동화 스크립트 작성 및 `TimelineViewportLayoutTests` 검증.

defer: (none)
덱스 확인 포인트:
- `TimelineViewportScrubTouchOverlay` 와 `TimelineViewportScrubModifier` 의 동시 제스처 터치 릴리즈 시 `isPlayheadScrubbing = false`가 제대로 트리거되는지 덱스 기기 환경에서 direct trace 로그로 확인이 필요합니다.
