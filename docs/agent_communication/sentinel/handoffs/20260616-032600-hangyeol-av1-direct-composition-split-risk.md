# Handoff Report — AV1HEVCTranscodingService direct/composition split risk

DEX_REVIEW_READY

역할: 한결
범위: AV1HEVCTranscodingService direct/composition split risk
읽은 파일: [AV1HEVCTranscodingService.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/AV1HEVCTranscodingService.swift)
결론: AVFoundation direct/composition export helper들을 별도 파일로 분리할 경우, 비동기 상태 격리(MainActor/TranscodingService 내 activeExportSession 동기화), 취소(cancellation) 신호 유실, 에러 상태 기록(failure context) 동기화 오류 및 임시 파일 누수(temp output leak) 관점에서 설계상 중대한 위험이 존재합니다. 분리 시 단순 코드 이동을 넘어 상태 위임 계약을 명확히 해야 합니다.

findings:
- **Visibility (가시성) & State Delegation**:
  - `performAV1HEVCExport`, `makeAV1HEVCExportSession`, `AV1TranscodeVideoProfile`, `AV1HEVCExportSessionConfiguration` 등의 `private`/`fileprivate` 요소들이 파일 분리 시 `internal`로 노출되어야 합니다.
  - 이때 `AV1HEVCTranscodingService`가 관리하는 `activeExportSession`과 `activeOutputURL` 상태의 write access가 헬퍼에 위임되어야 하므로, 캡슐화 약화 및 상태 레이스 컨디션 리스크가 발생합니다.
- **Cancellation (취소) Chain Leak**:
  - `AV1HEVCTranscodingService.cancel()`은 `activeExportSession?.cancelExport()`를 직접 제어하고 있습니다.
  - 헬퍼가 별도 파일로 빠질 때, 현재 내보내기 중인 `AVAssetExportSession`에 대한 약한 참조(weak reference)를 즉시 서비스 인스턴스에 바인딩 및 해제하는 lifecycle callback이나 pointer mapping이 설계되지 않으면, 사용자가 UI에서 취소를 눌러도 VLC/AVFoundation Export가 중단되지 않고 background에서 계속 진행되는 취소 유실(Cancellation leak)이 발생합니다.
- **Failure Context De-synchronization**:
  - 내보내기 에러 발생 시 `recordFailureContext`를 통해 `lastFailureContext`에 에러를 기록하는 로직이 서비스 내부 상태에 귀속되어 있습니다.
  - 분리 시 에러 rethrow 패턴이 정상 작동하더라도 원래 에러 도메인과 고유한 에러 코드가 generic wrapper 에러로 변환/누락되거나 `lastFailureContext` 기록 타이밍이 어긋나 telemetry 정보 정밀도가 하락할 수 있습니다.
- **Temp Output Lifecycle & File Leakage**:
  - `makeAV1HEVCExportSession`에서 고유 UUID를 기반으로 임시 `outputURL`을 할당합니다.
  - 헬퍼가 에러로 빠져나갈 때, `AV1HEVCTranscodingService`의 `prepareRetry` 호출 및 `discardActiveOutputFile()`이 정상적으로 트리거되지 않고 중간에서 raw error throw만 발생한다면, 재시도 루프마다 임시 파일들이 로컬 임시 스토리지에 남아 스토리지 누수(temp file leakage)를 초래할 수 있습니다.

defer:
- 구현부 패치 및 리팩토링 기능 적용은 진행하지 않고, dirty worktree가 없는 상태로 유지함.

덱스 확인 포인트:
- `performAV1HEVCExport`를 뺄 때 서비스 내부의 `activeExportSession`에 임시 exportSession을 등록하는 setter 메서드(`setActiveTranscodeState(outputURL:exportSession:)`)의 호출 계약이 헬퍼에서 완벽히 보장되어야 취소 신호가 유실되지 않습니다.
- 헬퍼에서 발생하는 모든 `throw error` 경로에서 생성된 임시 파일이 rethrow 전에 삭제되거나, 서비스의 `defer { clearActiveTranscodeState() }` 흐름에서 반드시 GC 처리될 수 있는 lifecycle 계약 구조를 확인해야 합니다.
