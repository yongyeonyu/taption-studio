# Handoff Report — ContentViewModel+ExportThirdParty Task.detached cancellation seam

DEX_REVIEW_READY

역할: 한결
범위: ContentViewModel+ExportThirdParty Task.detached cancellation seam
읽은 파일: [ContentViewModel+ExportThirdParty.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Beta/ContentViewModel+ExportThirdParty.swift)

결론: Luma/FCPXML 패키징 시 백그라운드 연산을 위해 적용된 `Task.detached` 구조는 MainActor 차단을 효과적으로 예방하고 있습니다. 단, 비정형(unstructured) Concurrency 특성상 Outer Task 취소 시 내부 비디오 복사/XML 쓰기 태스크로 취소 상태가 자동 전파되지 않아 자원 및 임시 파일 누수 위험이 있습니다. `Task.detached` 대신 `nonisolated` 헬퍼를 활용한 Structured Task로 교체하여 취소 체인을 통합하는 것이 안전합니다.

findings:
- **Direct Await Feasibility (직접 await 전환 타당성)**:
  - `FinalCutProjectExport` 및 `LumaProjectExport` 내부의 파일 IO/XML 패키징 함수들은 nonisolated static 메서드로 설계되어 있어 메인 액터 격리가 없습니다.
  - 따라서 `Task.detached`를 제거하고 직접 `try await`로 호출하는 구조로의 변경은 스펙상 즉시 가능합니다.
  - 다만 `ContentViewModel`이 `@MainActor`로 격리되어 있으므로, 뷰모델 내부에서 직접 호출 시 MainActor context를 상속받아 IO 작업 중 미세한 UI 렌더링 병목(main thread lag)이 우려됩니다. 안전한 비동기 백그라운드 실행을 유지하기 위해, 해당 연산들을 별도의 nonisolated 헬퍼 객체나 background dispatch queue 기반 structured task 레이어로 감싸서 호출해야 합니다.
- **Cancellation & Temp Cleanup Risks (취소 및 임시 파일 정리 위험)**:
  - 사용자가 UI에서 취소를 눌러 `subtitleVideoExportTask?.cancel()`이 실행되더라도, `Task.detached` 내부의 `copyVideoForRelativeExport`는 취소 신호를 받지 못하고 백그라운드에서 계속 진행됩니다.
  - 이로 인해 부분 복사되던 비디오 파일과 불완전한 XML이 임시 폴더에 그대로 잔존하며, `clearPreparedFCPXMLExport(removeFile:)`이 찌꺼기 파일에 접근하여 완전히 지우지 못하거나 GC 타이밍이 어긋나 스토리지 누수를 초래합니다.
- **Focused Test Candidates (집중 테스트 후보)**:
  - *Export Cancellation Test*: 내보내기 실행 직후 `cancel()`을 호출했을 때 백그라운드 태스크가 즉각 exit되고, 쓰다 만 임시 UUID 폴더가 디스크에서 완전히 삭제되는지 검증.
  - *Main Thread Lag Audit*: 대용량 비디오(1GB 이상) 내보내기 시 MainActor 스레드 차단 여부 및 UI 프레임 드롭(stutter) 유무 모니터링 테스트.

defer:
- 소스코드 수정 없이 정적 리스크 분석 상태로 dirty worktree를 깨끗하게 보존함.

덱스 확인 포인트:
- `copyVideoForRelativeExport`와 `writeTemporaryXML`이 부모 Task의 Cancellation 상태를 즉각 체크하여 early exit 하도록 `try Task.checkCancellation()`을 도입하거나, `Task.detached`를 structured `Task`로 변경할 때 발생할 수 있는 MainActor 스레드 병목 유발 여부를 프로파일러로 사전 점검해야 합니다.
