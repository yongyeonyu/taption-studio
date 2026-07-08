DEX_REVIEW_READY
역할: 한결 (Architecture / Rollback / State Ownership)
범위: AV1 cancellation cleanup proof
읽은 파일:
- [AV1HEVCTranscodingService.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/AV1HEVCTranscodingService.swift)
- [AV1VLCVideoOnlyHEVCTranscoder.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/AV1VLCVideoOnlyHEVCTranscoder.swift)
- [ContentViewModel+AV1Transcoding.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift)
- [TaptionTemporaryWorkspace.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Diagnostics/TaptionTemporaryWorkspace.swift)
- [ContentView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/ContentView.swift)
- [EditorCanvasView+Popups.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Popups.swift)
- [BetaDeviceTestRunner.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/test/BetaDeviceTestRunner.swift)

결론:
AV1 호환 변환 과정 중 사용자의 명시적 중단(Cancel) 요청 시 발생하는 API/UI 제어 흐름과 임시 파일 및 시스템 리소스(libVLC 인스턴스, CVPixelBufferPool) 정리 소유권을 명확히 규명했습니다. 또한, 실제 iPad 기기에서 취소 동작의 완전성을 증명하기 위한 베타 테스트 훅 후보군과 "거짓 신뢰(False-Confidence)" 검증 위험 요소를 정리했습니다.

findings:
### 1. 취소 트리거 API / UI 경로 (Cancel Trigger Path)
- **UI 진입점**: AV1 비디오 로드 시 `EditorCanvasView+Popups.swift` 내의 `isAV1TranscodingInProgress` 조건 분기 진입. 백그라운드 변환 팝업 내 `Button(action: onCancelAV1TranscodingActive)` (Cancel 버튼)을 사용자가 터치.
- **클라이언트 이벤트 바인딩**: `ContentView.swift`에서 `onCancelAV1TranscodingActive` 클로저를 수신하여 [ContentViewModel+AV1Transcoding.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift#L125)의 `cancelAV1TranscodingActive()` 메서드 호출.
- **취소 API 체인**:
  1. `activeAV1TranscodeTask?.cancel()`: 변환 실행을 관리하는 MainActor Task 취소.
  2. `activeAV1TranscodeService?.cancel()`: 서비스 인스턴스 내 `AVAssetExportSession` 취소.
  3. `isAV1TranscodingInProgress = false`, `av1TranscodingProgress = 0.0`.
  4. 뷰모델 레벨에서 `activeAV1TranscodeService?.activeOutputURL`에 잔류 중인 임시 파일 동기 삭제.

### 2. 임시 아티팩트 정리 소유권 (Temp Artifact Cleanup Owner)
- **최종 출력 임시 파일 (`activeOutputURL`)**:
  - 일차 소유자: `AV1HEVCTranscodingService.swift`
    - `transcode` 메서드 내부 `defer` 블록의 `discardActiveOutputFile()`을 통해 변환 실패/취소 시점에 동기적으로 해당 파일 삭제 처리.
  - 이차 소유자 (이중 방어): `ContentViewModel+AV1Transcoding.swift`
    - `cancelAV1TranscodingActive()`에서 UI 취소 응답 즉시 `activeOutputURL`을 직접 재검사 후 명시적으로 삭제.
- **비디오 전용 캐시 파일 (`videoOnlyOutputURL`)**:
  - 소유자: `AV1HEVCTranscodingService` 내 개별 Export 래퍼 (`performAV1HEVCVLCExport`, `performAV1HEVCImageGeneratorExport`).
  - `defer` 블록 내에서 `didFinalizeOutput` 플래그가 `false` 상태인 경우, VLC 디코더 단독 출력을 보관하던 `videoOnlyOutputURL`을 임시 디렉터리(`VideoCompatibility/`)에서 자동으로 삭제.
- **글로벌 스페이스 정리**:
  - `TaptionTemporaryWorkspace.clear()`를 호출할 경우 `/tmp/TaptionTemporaryWorkspace/` 전체가 소거되므로 앱 재시동/클린 세션 진입 단계에서 가비지 파일이 완전 소거됨.

### 3. 실기기 베타 테스트 훅 후보군 (Beta-Device Test Hook Candidates)
- **`cancelAV1TranscodingActive()` 직접 호출 훅**: UI 인터랙션 프레임워크를 거치지 않고, `BetaDeviceTestRunner` 내에서 `model.cancelAV1TranscodingActive()`를 트리거하여 상태 기계를 직접 취소 상태로 전이.
- **진척도 기반 지연 취소 훅 (`waitForBetaDeviceTestAV1TranscodeProgress`)**:
  ```swift
  private func waitForBetaDeviceTestAV1TranscodeProgress(target: Double, timeout: TimeInterval) async -> Bool {
      let deadline = ProcessInfo.processInfo.systemUptime + timeout
      while ProcessInfo.processInfo.systemUptime < deadline {
          if av1TranscodingProgress >= target { return true }
          try? await Task.sleep(nanoseconds: 100_000_000)
      }
      return false
  }
  ```
  이 훅을 사용하여 변환율이 실제 10%~50% 구간에 진입했을 때 중단을 유도하여 단순 래퍼 취소가 아닌 실제 트랜스코더 루프 동작 도중의 캔슬 동작을 검증.

### 4. 실 iPad 검증 시 "거짓 신뢰(False-Confidence)" 유발 위험 요소
- **I/O 지연에 따른 검사 타이밍 오류**:
  - 취소 직후 `FileManager.default.fileExists`를 즉시 검사해 파일 소멸을 성공으로 판정하나, 백그라운드 스레드에서 VLC 디코더가 파일 핸들을 쥐고 있어 지연 쓰기가 뒤늦게 발생해 파일이 재생성되는 현상을 놓칠 수 있음.
  - *대책*: 취소 시그널 전송 후 최소 0.5초 이상의 지연 대기 뒤 파일 소멸 상태를 어설션해야 함.
- **비동기 메모리 및 스레드 누수 탐지 불가**:
  - 임시 파일 삭제는 성공했으나 C-Level libVLC 스레드가 종료되지 않고 백그라운드에서 CPU를 좀먹거나 `CVPixelBufferPool` 리소스를 점유하고 있는 경우를 UI 검증 코드만으로는 감지하기 어려움.
  - *대책*: `mach_task_basic_info` 기반의 메모리 프로파일 틱을 수집하여 취소 전후의 힙 메모리 안정성 감사(C71 hot-path metrics와 연동) 필요.
- **극초기 취소 시의 데드락/오동작 검증 누락**:
  - 0.01% 시점에 극단적으로 빠르게 취소하는 시나리오의 경우, 디코더 엔진이 제대로 Open을 완료하기 전이므로 `waitForVLCQuiescence` 등의 해제 루틴 내부에서 교착 상태(Deadlock)에 빠질 수 있는 임계 영역이 검증되지 않음.
  - *대책*: 취소 유발 타이밍을 극초기(0.01%)와 진행 중(20% 이상) 두 갈래로 나누어 검증 시나리오로 편입해야 함.

defer:
### 차기 검증 구현 계획 (Next Slice Recommendation)
1. `BetaDeviceTestRunner.swift`에 `testAV1TranscodingCancellationRealiPad` 시나리오 신설.
2. 진척도 기반 지연 및 즉시 취소 분기를 훅으로 구현하여 실기기 자동화 로그에 `av1_transcode_cancellation_verified` 통과 메트릭 수집 연동.

덱스 확인 포인트:
- `AV1VLCVideoOnlyHEVCTranscoder.swift` 내의 `libvlc_media_player_stop_async` 호출 후 `waitForVLCQuiescence`가 실기기 스레드 스케줄링 상황에 따라 최대 1.5초를 다 채우고 리턴하는 블로킹 병목이 발생할 수 있는 구조적 한계.
