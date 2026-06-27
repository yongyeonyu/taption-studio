# Handoff Report — Waveform async loader cancellation/in-flight memoizer

DEX_REVIEW_READY

역할: 한결
범위: Waveform async loader cancellation/in-flight memoizer
읽은 파일:
- [WaveformAsyncLoader.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/WaveformAsyncLoader.swift)
- [WaveformSpeechRegionAsyncLoader.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/WaveformSpeechRegionAsyncLoader.swift)

결론: `WaveformAsyncLoader`와 `WaveformSpeechRegionAsyncLoader`는 비정형(unstructured) `Task.detached` 및 내부 Shared Task 방식을 혼용하여 캐시 동기화를 처리하고 있습니다. 이로 인해 Outer Task 취소 시 실제 CPU를 점유하는 비동기 오디오 추출 연산 Task로 취소 신호가 전파되지 않아 자원 고갈 위험이 상존하며, 비정상 빈(empty) 결과에 대한 필터링 결여로 캐시 오염 리스크가 존재합니다.

findings:
- **Cancellation Propagation Loss (취소 전파 유실)**:
  - `load`가 반환하는 외부 `Task.detached`가 취소되더라도, 메모이저의 `extractionTask(for:create:)`를 통해 생성된 실제 연산 태스크(`sharedTask.task`)는 별개로 생성된 비정형(unstructured) `Task`입니다.
  - Swift Concurrency 명세상 부모 Task의 취소는 비정형 자식 Task로 전달되지 않으므로, 플레이어가 미디어를 빠르게 전환하여 외부 Task를 취소해도 실제 오디오 파싱/VAD 연산은 백그라운드 스레드를 계속 점유하며 끝까지 실행(Resource starvation risk)되는 문제가 있습니다.
- **Cache Pollution Risk (캐시 오염 위험)**:
  - 오디오 파싱 실패, 파일 오류, 혹은 연산 오류로 인해 추출기가 비어있는 `WaveformPeakResult` 또는 `AudioSpeechRegionExtractionResult`(예: 0초짜리 빈 ranges)를 반환하더라도, 이를 필터링 없이 그대로 `store`에 캐싱합니다.
  - 이로 인해 이후 요청 시 잘못된 빈(empty) 데이터가 캐시로부터 반환되어 UI에 웨이브폼이 그려지지 않는 캐시 오염이 발생합니다. 빈 결과물에 대한 validation guard가 메모이저 적재 단계에 보강되어야 합니다.
- **Thread Leak Test Gap**:
  - 현재 단위 테스트 스위트에는 `cancelledResult` 반환 검증은 존재하나, 실제 비동기 공유 연산이 완료되거나 취소되었을 때 스레드/태스크 누수(thread leak) 및 자원 고갈 상태를 진증하는 동시성 스트레스 테스트 커버리지가 부재합니다.

defer:
- 소스코드 수정이나 Concurrency 아키텍처 개편 없이 정적 리스크 진단 상태로 dirty worktree를 깨끗하게 보존함.

덱스 확인 포인트:
- Outer Task 취소 시 `inFlight` 테이블에 등록된 해당 `sharedTask.task`도 함께 `cancel()`해 주도록 바인딩하는 제어 Seam 설계가 필요합니다.
- `AudioWaveformExtractor.load` 및 VAD 연산 내부 루프에서 `Task.isCancelled`를 주기적으로 검사하여 무의미한 CPU/IO 작업을 즉시 탈출(early exit)하도록 보장해야 합니다.
