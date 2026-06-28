DEX_REVIEW_READY
역할: 한결
범위: ios/Taption/Core/Release/Media/AV1HEVCTranscodingService.swift (State-Machine & Lifecycle Review)
읽은 파일:
- [AV1HEVCTranscodingService.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/AV1HEVCTranscodingService.swift)

결론:
`AV1HEVCTranscodingService`의 다단계 예외 복구(avFoundationDirect -> avFoundationComposition -> assetReaderWriter -> imageGenerator -> vlcFrameStream) 트랜스코딩 상태 기계와 생명주기를 전수 감사했습니다. 임시 파일 누적 리스크, 취소 시 Stale 상태 잔존 및 취소 전파(Join) 누락, 하위 에러 캡처 실패에 따른 Stale Context 전파 등의 P0/P1급 리스크 및 Dead Code 후보를 식별했습니다.

findings:
1. **임시 파일 생성 및 Editor Load/Sibling Copy 누수 리스크**:
   - VLC 및 ImageGenerator fallback 경로의 `withAV1TranscodeSourceFileURL` (642라인) 등에서 staged 파일(`av1_source_copy_UUID.mp4`)을 복사 생성하여 소모하지만, `finalizeAV1VideoOnlyOutputIfNeeded` 호출 단계 등에서 에러가 발생해 throw되거나 Task가 중도 취소될 시 intermediate asset 복사본들과 오디오 믹스다운용 임시 파일의 잔해(`videoOnlyOutputURL` 외의 임시 파일)가 Sandbox에 지워지지 않고 누수되는 리스크가 존재합니다.
2. **취소(Cancel) 시 Active State Cleanup 및 Cancellation Join 누락**:
   - `cancel()` 메서드 호출 시 단지 `activeExportSession?.cancelExport()`만 호출하고 `clearActiveTranscodeState()`를 해주지 않아, active 상태 변수들이 계속 Stale 상태로 메모리에 유지되는 리스크가 존재합니다.
   - 또한, `ReaderWriter` / `ImageGenerator` / `VLC` 트랜스코더는 `cancel()`이 호출되어도 `activeExportSession`이 nil이므로 명시적인 취소가 걸리지 않고 오직 `Task.isCancelled` 폴링에만 의존합니다. 만약 백그라운드 루프가 block 상태에 빠져 취소 폴링을 감지하지 못하면 스레드가 leak되는 구조적 취소 전파(Join) 누락이 감지됩니다.
3. **stale AVFoundation Error 전파 (Fallback Failure Context)**:
   - 다단계 fallback 재시도 시, `performAV1HEVCExport` 등에서 실패한 시점의 에러가 `prepareRetry`를 통해 `lastFailureContext`에 기록됩니다.
   - 그러나 최종적으로 하위 트랜스코더(ReaderWriter, VLC 등)의 demux/write 루프 내 low-level 에러가 아닌, direct/composition 단계에서 실패했던 stale한 상위 AVFoundation 에러가 최종 뷰모델에 에러 컨텍스트로 중복 전달되는 한계가 존재합니다.

defer:
- 트랜스코딩 완료 후 임시 파일을 에셋 저장소에 복사한 즉시 트랜스코더의 임시 Sandbox 루트 디렉토리를 일괄 소거하는 Cleanup 세이프티 가드 도입은 release 01.00.08 이후의 파일 매니저 동기화 단계로 이관(defer).

덱스 확인 포인트:
- `cancel()` 발생 시 `Task.isCancelled` 감지가 즉각 반응하지 않는 C-스레드(libVLC) 및 AVAssetReader 루프를 즉시 차단(break)시킬 수 있는 동기식 cancellation join Seam을 설계에 추가 반영할지 검토 바랍니다.
