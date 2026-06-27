DEX_REVIEW_READY
역할: 한결
범위: AV1HEVCTranscodingService lifecycle review
읽은 파일:
- [AV1HEVCTranscodingService.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/AV1HEVCTranscodingService.swift)

결론:
`AV1HEVCTranscodingService` 내의 core 상태 변수(activeExportSession, activeOutputURL, lastFailureContext)들의 생명주기 관리 누수, 임시 비디오 파일(videoOnlyOutputURL)의 cleanup 실패 조건, 그리고 Task.detached 사용에 따른 소프트웨어 폴백 취소 유실과 Progress 업데이트 오버헤드를 동반한 Concurrency 리스크 분석 보고서입니다.

findings:
1. **activeExportSession & cancel() 무력화**:
   - `cancel()` 메서드는 오직 `activeExportSession?.cancelExport()`만 실행하고 있습니다.
   - 그러나 3단계 이후의 소프트웨어 폴백 단계(`assetReaderWriter`, `imageGenerator`, `vlcFrameStream`)가 작동할 때는 `activeExportSession`이 `nil`로 설정되므로, 이 시점에 사용자가 취소를 요청해도 물리적으로 진행 중인 트랜스코딩을 중단시킬 수 없습니다.
2. **activeOutputURL & lastFailureContext의 Lifecycle 불완전성**:
   - 트랜스코드 실패/취소로 인한 최종 종료 시 `activeOutputURL` 및 `activeExportSession` 레퍼런스가 적절히 `nil`로 리셋되지 않아 stale 상태로 잔존할 가능성이 존재합니다.
   - `lastFailureContext`는 `captureFailureContext()`를 통해 `AVAssetExportSession` 상태만 캡처하도록 구현되어 있어, 3단계 이후 소프트웨어 폴백 단계에서의 상세 에러(예: AVAssetReader/Writer의 실제 `NSError`)를 캡처하지 못하고 누락시킵니다.
3. **오류/취소 시 Temp Output Cleanup 누수**:
   - VLC 및 ImageGenerator 단계의 `finalizeAV1VideoOnlyOutputIfNeeded()` 실행 중 throw가 발생하거나, `AV1VLCVideoOnlyHEVCTranscoder` 동작 도중 예외가 발생하면 중간 생성된 임시 비디오 파일(`videoOnlyOutputURL`)이 삭제되지 않고 Temp 디렉토리에 고아 상태로 잔적하여 디스크 공간 누수를 유발합니다.
4. **Task.detached 사용에 따른 취소 전파 단절**:
   - VLC 및 ImageGenerator 단계에서 트랜스코딩 호출 시 `Task.detached` 블록 내에서 실행하고 있습니다.
   - 이로 인해 호출하는 부모 Task의 취소 신호가 전파되지 않아 내부의 `try throwIfCancelled()`(`Task.isCancelled` 체크)가 항상 `false`로 유지되어, 취소 후에도 인코딩 루프가 끝까지 도는 심각한 CPU/GPU 리소스 낭비가 초래됩니다.
5. **Progress Updates의 Out-of-Order 및 Flooding 리스크**:
   - `appendDecodedPixelBuffer`에서 매 프레임마다 unstructured `Task { await progressHandler(...) }`를 생성해 전송하고 있어, (1) 비동기 스케줄링에 의해 progress 수치가 out-of-order로 UI에 반영되는 미세 떨림 현상, (2) 고프레임 비디오 시 초당 수십 회의 actor-hop과 task spawning으로 인한 UI 스레드 과부하 병목 위험이 잔존합니다.

defer:
- VLC C-callback의 unsafe pointer data-race 경고 튜닝 및 AVFoundation composition direct 프레임 스냅 정밀 보정은 post-release 로드맵으로 이관(defer).

덱스 확인 포인트:
- `cancel()` 호출 시 소프트웨어 폴백 프로세스(Task/Writer/Reader/VLC Player)를 명시적으로 중단할 수 있도록 `activeTranscodeTask`를 보존 및 취소하는 설계와, `Task.detached`를 구조화된 Task 또는 부모 Task context를 전달받는 block으로 교체하여 `throwIfCancelled()`가 물리 작동할 수 있도록 보강하는 파이프라인 수정을 검토해 주십시오.
