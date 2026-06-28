# Handoff Report — ContentViewModel+ExportThirdParty Luma packaging actor boundary

DEX_REVIEW_READY

역할: 한결
범위: ContentViewModel+ExportThirdParty Luma packaging actor boundary
읽은 파일: [ContentViewModel+ExportThirdParty.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Beta/ContentViewModel+ExportThirdParty.swift)

결론: `prepareLumaNewProjectExport` 내에서 호출되는 `LumaProjectExport.createNewProjectPackage`가 MainActor 격리를 상속받는 비정형 `Task` 컨텍스트 내에서 직접 실행되고 있습니다. 이로 인해 무거운 동기식 ZIP 패키징/CRC32 연산 중 메인 스레드가 블로킹되어 UI가 일시 동결되는 심각한 반응성 리스크가 있으며, 취소 신호가 없는 unreferenced Task의 유실로 인한 임시 파일 누수 위험이 있습니다. `Task.detached`를 활용해 메인 액터 스레드를 이탈시키는 리팩토링이 필요합니다.

findings:
- **MainActor Responsiveness Risk (메인 액터 반응성 리스크)**:
  - 뷰모델 클래스 자체가 `@MainActor`로 지정되어 있어, `Task { ... }` 블록은 메인 스레드 격리 컨텍스트를 그대로 상속합니다.
  - `createNewProjectPackage`는 비디오 복사, JSON 아카이빙, CRC32 바이트 체크, ZIP 쓰기 등 무거운 동기 IO를 수반하므로, 이 함수를 직접 동기식으로 호출하는 과정에서 메인 스레드가 수 초간 완전히 블로킹되어 UI freeze 및 OS Watchdog 크래시(0x8badf00d) 리스크를 유발합니다.
- **Cancellation & Cleanup Seam Deficit (취소 및 클린업 경계 유실)**:
  - `prepareLumaNewProjectExport` 내의 `Task`는 뷰모델의 멤버 변수에 참조되지 않는 unreferenced Task이므로 외부에서 중간 취소가 불가능합니다.
  - 또한 `createNewProjectPackage` 내부에 `Task.isCancelled` 체크가 없어, 도중에 뷰모델이 deinit 되거나 사용자가 이탈해도 백그라운드 지핑 연산은 멈추지 않고 끝까지 돌며 `/tmp` 하위에 임시 UUID 찌꺼기 폴더를 남겨 누수(temp file leak)를 발생시킵니다.
- **Nonisolated Helper Transition Feasibility (헬퍼 전환 타당성)**:
  - `LumaProjectExport.createNewProjectPackage`는 static nonisolated로 선언되어 있어 메인 스레드 이탈에 적합합니다.
  - 뷰모델 내에서 직접 호출하지 않고 `Task.detached(priority: .userInitiated)` 또는 `nonisolated` 헬퍼 메서드로 감싸 호출함으로써 메인 액터를 보호하는 아키텍처 Seam 설계가 필수적입니다.
- **Focused Test Candidates (집중 테스트 후보)**:
  - *Main Thread Block Time Test*: LumaFusion 패키지 내보내기 중 메인 스레드 락 시간 프로파일링 (16ms 이하 유지 검증).
  - *Leak Audit on Exit*: 내보내기 연산 중 유저 취소 또는 이탈 시, 완료되지 않은 패키지 및 임시 폴더의 GC 소멸 여부를 검증하는 파일시스템 클린업 통합 테스트.

defer:
- 소스코드 수정 없이 정적 리스크 분석 상태로 dirty worktree를 깨끗하게 보존함.

덱스 확인 포인트:
- `createNewProjectPackage` 호출부를 `Task.detached` 블록으로 이동하고, 내부 zlib CRC32 루프 내에 `try Task.checkCancellation()` 혹은 `Task.isCancelled` early exit Seam을 이관하여 백그라운드 스레드 및 스토리지 누수를 원천 차단해야 합니다.
