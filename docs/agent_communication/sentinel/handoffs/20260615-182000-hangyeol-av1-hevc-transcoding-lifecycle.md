DEX_REVIEW_READY
역할: 한결
범위: AV1HEVCTranscodingService lifecycle review
읽은 파일:
- [AV1HEVCTranscodingService.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/AV1HEVCTranscodingService.swift)

결론:
`AV1HEVCTranscodingService`에 대한 생명주기 및 리스크 분석 결과, 1~2단계(AVFoundation Export)를 넘어선 3~5단계 소프트웨어 폴백 트랜스코더 작동 시 취소(cancellation) 신호가 유실되거나 전파되지 못해 무한 루프가 돌 수 있는 심각한 백그라운드 누수 취약점을 발견하였습니다.

findings:
1. **소프트웨어 폴백 단계에서의 취소(Cancellation) 유실 Bug**:
   - `AV1HEVCTranscodingService.cancel()`이 오직 `activeExportSession?.cancelExport()`만 호출하고 있어, 3단계 이후인 `.assetReaderWriter`, `.imageGenerator`, `.vlcFrameStream` 작동 시에는 취소 요청이 원천 무시됩니다.
   - `imageGenerator` 및 `vlcFrameStream` 호출 시 `Task.detached` 블록을 생성해 분리된 컨텍스트를 실행하므로, 부모 Task가 취소되더라도 자식 Task로 취소 전파(Cancellation Propagation)가 일어나지 않아 `throwIfCancelled()` 내부의 `Task.isCancelled`가 절대로 `true`로 감지되지 않습니다.
2. **Temp Workspace & Copy Lifecycle**:
   - `withAV1TranscodeSourceFileURL` 내에서 `.sourceURL` 및 `.asset` 타입에 따라 `startAccessingSecurityScopedResource()` 및 임시 URL 복사(`copyItem`)를 수행한 뒤, `defer` 블록에서 `removeItem(at:)` 및 `stopAccessingSecurityScopedResource()`를 호출하여 파일/샌드박스 토큰 누수 없이 매우 안전하게 관리하고 있습니다.
3. **Deprecated AVFoundation APIs & Warnings**:
   - `load(.tracks)`, `load(.duration)`, `loadTracks(withMediaType:)` 등 iOS 16+ 비동기 API가 철저하게 준수되어 동기 API의 컴파일러 warning risk는 낮습니다. 다만, `CLibVLC` 연동부의 Darwin C-pointer (`vlc_frame_stream`) 사용 시 Swift Concurrency @Sendable / Data Race 경고 유발 seam이 존재합니다.

제안사항:
- `AV1HEVCTranscodingService` 내부에 `activeTranscodeTask: Task<Void, Error>?` 레퍼런스를 보유하게 하고, `cancel()` 호출 시 이 task를 직접 `cancel()` 하도록 수정해야 합니다.
- `Task.detached` 대신 구조화된 동시성(`withThrowingTaskGroup` 등)이나 캡처된 Task 컨텍스트를 활용하여 취소 상태가 트랜스코더 루프 안으로 물리 전파되도록 보정해야 합니다.

defer:
- VLC C-callback (`vlc_vmem_stream`)에 대한 unsafe pointer memory-barrier alignment 가속 튜닝은 하드웨어 호환성 단계인 post-release로 이관(defer).

덱스 확인 포인트:
- 소프트웨어 폴백 트랜스코더 단계로 넘어갔을 때 사용자가 백그라운드 내보내기를 취소하면, `activeTranscodeTask`가 중단되지 않고 스레드가 계속 도는 성능 누수 현상에 대해 `cancel()` 파이프라인의 보강 설계를 검토해 주십시오.
