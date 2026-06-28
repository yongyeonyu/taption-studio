DEX_REVIEW_READY
역할: 한결
범위: next patch: stale boundary-drag release task cancellation/sequence guard
읽은 파일:
- ios/Taption/UX/Release/EditorTextInputNavigationController.swift
결론:
- 자막 경계 드래그를 빠르게 반복할 때, 이전 드래그의 비동기 릴리즈 딜레이 태스크(old release task)가 새로운 활성 드래그(new active drag)의 `isBoundaryDragActive` 상태를 임의로 덮어쓰고 해제해버리는 교착/리셋 레이스를 예방하기 위해, **Task Cancellation** 및 **UUID Sequence Token** 검증을 도입하는 설계를 제안하고 검토함.
findings:
1. **교착/리셋 레이스 시나리오**:
   - 드래그 A 종료 시: 비동기 `Task.sleep`을 동반한 릴리즈 태스크 A가 예약됨.
   - 드래그 B 즉시 시작: `isBoundaryDragActive`가 `true`로 설정됨.
   - 릴리즈 태스크 A의 sleep 만료 및 실행: `isBoundaryDragActive = false` 대입. 이로 인해 진행 중인 드래그 B의 가드가 비정상적으로 해제됨.
2. **Durable Guard 설계 추천**:
   - **Cancellation Pointer**:
     - `private var pendingBoundaryDragReleaseTask: Task<Void, Never>?`
     - 드래그가 시작되거나 새로운 릴리즈 스케줄링 시점에 `pendingBoundaryDragReleaseTask?.cancel()`을 명시적으로 실행하여 기존 예약을 파괴.
   - **Sequence Token Validation**:
     - `private var boundaryDragReleaseToken = UUID()`
     - 릴리즈 스케줄링 시점에 로컬 토큰 생성 및 저장: `let token = UUID(); boundaryDragReleaseToken = token`
     - 비동기 태스크 내부에서 sleep 종료 후: `guard self.boundaryDragReleaseToken == token else { return }` 가드를 실행하여 토큰 불일치 시 deactivation 동작을 조기에 안전하게 무시.
3. **Focused Tests 설계 추천**:
   - `EditorTextInputNavigationControllerTests.swift`에 다음 두 케이스 추가 설계:
     - `testBoundaryDragRapidReentryCancelsStaleReleaseTask()`: 드래그 종료 직후 재진입 시 기존 릴리즈 태스크가 정상적으로 취소(cancel)되는지 상태 검증.
     - `testBoundaryDragReleaseTokenSequenceMismatchSuppressesDeactivation()`: 릴리즈 태스크가 대기하는 도중 토큰이 갱신되었을 때, 구버전 태스크가 깨어나도 활성 드래그 상태를 해제하지 않고 무시되는지 검증.
defer:
- 계약 규칙에 따라 실제 Swift 코드 패치는 수행하지 않으며, 이 설계 분석 내용만 덱스에게 handoff함.
덱스 확인 포인트:
- `boundaryDragReleaseToken` 갱신이 `@MainActor` 스레드 상에서 완전히 원자적(atomic)으로 보장되는 구조인지, `Task.sleep` 이후 메인 액터 격리가 풀리지 않는지 덱스에서 2차 검증 필요.
