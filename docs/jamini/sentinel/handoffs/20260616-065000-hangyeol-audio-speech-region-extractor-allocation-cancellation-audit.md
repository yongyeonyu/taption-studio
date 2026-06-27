DEX_REVIEW_READY
역할: 한결
범위: ios/Taption/Core/Release/Media/AudioSpeechRegionExtractor.swift (Allocation, Cancellation & UI Responsiveness Audit)
읽은 파일:
- [AudioSpeechRegionExtractor.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/AudioSpeechRegionExtractor.swift)

결론:
`AudioSpeechRegionExtractor`의 내부 오디오 디코딩 및 VAD 연산 흐름(`sampleBuffer -> prepared.samples -> energyFrameAccumulator/detector`)을 정적 분석한 결과, 디코더 설정과 동일함에도 매 버퍼 루프마다 불필요한 PCM 배열 복사(힙 할당)가 발생하는 구조적 문제, 루프 후처리 및 동기 함수 내의 취소(Cancellation) 체크포인트 누락 리스크, 그리고 무거운 동기 디코딩 연산이 MainActor 컨텍스트를 침범하여 메인 스레드를 블로킹할 수 있는 P0급 UI 반응성 병목을 식별했습니다.

findings:
### 1. 불필요한 PCM 배열 복사 (Heap Allocation Overhead)
- **현상**: `prepareDetectorSamples` (line 577) 내부에서 `CMSampleBuffer` 데이터 포인터를 `downmixInterleavedInt16ToMono`로 전달할 때, 채널 개수가 1(Mono)인 경우에도 `Array(samples)`를 반환하여 불필요한 배열 할당 복사가 일어납니다.
  ```swift
  // line 194
  guard resolvedChannelCount > 1 else {
      return Array(samples) // 1채널일 때 매 루프마다 신규 힙 할당 복사
  }
  ```
- **영향**: `speechPCMOutputSettings()` (line 410)에서 이미 디코더 출력을 `preferredSampleRate` (16kHz) 및 `channels` (1채널 Mono)로 고정하여 디코딩 요청을 하고 있으므로, 대부분의 오디오 버퍼는 이미 1채널 16kHz 상태입니다. 그럼에도 매 루프마다 PCM 데이터 복사가 일어나 대규모 GC/Memory 단편화 유발 및 성능 저하가 발생합니다.
- **개선 Seam**: 채널이 1이고 샘플레이트가 16kHz인 경우 복사 없이 `UnsafeBufferPointer` 또는 `CMSampleBuffer` 내부 포인터에 직접 리드온리(Read-Only) VAD/Energy 연산을 바인딩할 수 있도록 구조를 개선해야 합니다.

### 2. Cancellation Checkpoint 누락으로 인한 백그라운드 리소스 낭비
- **현상 1 (루프 후처리)**: `readSpeechRanges` (line 293)에서 `copyNextSampleBuffer` 루프가 끝난 직후, `Task.isCancelled` 분기 처리가 있으나, 취소되지 않은 일반 종료 경로에서는 `detector.finalize`, `normalizeSpeechRanges`, `detectEnergySpeechRanges`, `refineSpeechRanges` 등 무거운 연산을 연속으로 수행합니다. 그러나 루프가 완료된 시점에 이미 Task가 취소 상태일 경우에도 무조건 후처리 CPU 바운드 연산이 전부 실행되는 누수 지점이 있습니다.
- **현상 2 (동기 PCM 입력 VAD)**: `detectSpeechRanges(fromMonoPCMInt16:...)` (line 133) 함수는 순수 동기 함수로 작성되어 연산 도중 Task의 취소 상태를 점검하는 체크포인트가 단 하나도 존재하지 않습니다. 이로 인해 호출 Task가 중간에 취소되더라도 CPU 연산이 중단되지 않고 끝까지 실행됩니다.
- **개선 Seam**: 루프 완료 직후 및 동기 연산의 핵심 단계마다 `try Task.checkCancellation()` 또는 `Task.isCancelled` 조기 반환 분기를 삽입해야 합니다.

### 3. UI 반응성 (MainActor Thread Blocking) 리스크 [P0]
- **현상**: `load(from asset:...)` (line 98)는 `async` 함수이지만, 내부의 무거운 AVAssetReader 루프와 VAD/RMS 계산을 담당하는 `readSpeechRanges` 동기 함수를 await 격리 장치 없이 동기적으로 직접 호출합니다.
- **영향**: 호출자가 MainActor-isolated 컨텍스트(예: `ContentViewModel`)에서 이 비동기 `load` 함수를 await 호출하면, 비동기 홉(hop)이 발생하지 않고 메인 스레드 위에서 동기식 AVAssetReader 루프(I/O 및 CPU 연산)가 그대로 실행됩니다. 이는 긴 비디오 임포트 시 메인 스레드 락과 Watchdog Crash(UI Freeze)를 일으키는 직접적인 원인이 됩니다.
- **개선 Seam**: `load` 내부에서 `readSpeechRanges`를 호출할 때 `Task.detached` 또는 `withUnsafeCurrentTask` 등으로 백그라운드 cooperative thread pool로 격리(nonisolated context 전이)하거나, `readSpeechRanges`를 `nonisolated`로 실행하도록 분리해야 합니다.

defer:
- `AudioSpeechRegionExtractor` 내부를 실제 수정 및 리팩토링하는 작업은 덱스(Codex)의 지시에 따라 본 세션의 범위 밖으로 유보(Defer)합니다.

덱스 확인 포인트:
1. `downmixInterleavedInt16ToMono` 내 1채널 감지 시 무복사 `UnsafeBufferPointer` 뷰를 VAD 엔진에 직접 파이프라인으로 연결할 수 있는 C++ WebRTC VAD 래퍼 인터페이스 확장 여부.
2. `load(from:...)` 호출 컨텍스트가 `ContentViewModel` 등 메인 액터 측에서 메인 스레드 블로킹 없이 온전히 백그라운드 격리 스레드에서 돌아가도록 보장하는 비동기 격리 Seam 설계 확인.
