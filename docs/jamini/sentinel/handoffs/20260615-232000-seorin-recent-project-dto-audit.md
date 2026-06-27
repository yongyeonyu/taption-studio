DEX_REVIEW_READY
역할: 서린
범위: RecentProjectEntry Swift 6 test warning cleanup
읽은 파일:
- [RecentProjectStore.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Project/RecentProjectStore.swift)

결론:
`RecentProjectEntry`를 `nonisolated Sendable DTO`로 명시 및 전파하는 설계는 값 타입의 복사 안전성 덕분에 데이터 레이스 리스크가 전무하며, mutable UI state 격리 경계를 침범할 위험성도 없습니다. 다만, 프로젝트 접근 권한을 임시 점유하는 `ResolvedRecentProjectAccess` DTO의 Sandbox 보안 토큰 해제 생명주기 누수 리스크만 예방하면 안전합니다.

findings:
1. **RecentProjectEntry DTO의 Sendable 전파 안전성**:
   - `RecentProjectEntry`는 `Identifiable, Codable, Equatable, Sendable`을 채택한 pure struct입니다. 내부 멤버 변수들(String, Data?, Date)이 모두 Sendable 기본 타입들이므로 스레드 및 액터 경계를 안전하게 넘나들며 복사 전파가 가능하며, `nonisolated` 경계에서의 처리에 리스크가 없습니다.
2. **RecentProjectStore와 UI 가변 상태 격리 정합성**:
   - `RecentProjectStore`는 UserDefaults와 입출력하는 무상태(stateless) struct 헬퍼입니다.
   - 최근 프로젝트 UI 목록(`@MainActor var recentProjects: [RecentProjectEntry]`)은 `@MainActor` 뷰모델 내부에서 안전하게 관리되고 있으며, Store는 단지 파싱된 복사본 DTO 배열을 생성 및 반환할 뿐이므로 UI 가변 상태의 오염 리스크가 없습니다.
3. **ResolvedRecentProjectAccess의 Sandbox 보안 토큰 누수 리스크**:
   - `ResolvedRecentProjectAccess`는 `url.startAccessingSecurityScopedResource()`를 호출하여 Sandbox 보안 영역 내의 파일 접근 토큰을 점유합니다.
   - **리스크**: 이 접근 권한을 획득한 DTO 인스턴스가 nonisolated 비동기 스레드나 뷰모델 간 전달 과정에서 적절한 `stopAccessingIfNeeded()` 호출 없이 deinit되거나 유실되면, iOS Sandbox 커널 수준의 보안 scoped resource 토큰이 누출(leak)되어 추후 최근 프로젝트 파일 다시 열기가 거부되는 현상이 생길 수 있습니다.
   - **대책**: `ResolvedRecentProjectAccess`의 접근 및 해제 생명주기를 defer 블록이나 뷰모델 deinit과 결합하여 누락 없이 해제되도록 안전 Seam을 확보해야 합니다.

defer:
- 파일 북마크 데이터의 minimal vs security-scoped 이중 복원 방식 통합 및 다중 디렉토리 북마크 일괄 획득 최적화 설계는 v01.00.08 이후의 Sandbox Storage 리팩토링 단계로 이관(defer).

덱스 확인 포인트:
- `RecentProjectEntry`를 `nonisolated Sendable`로 안심하고 전파하되, `ContentViewModel+Import.swift` 내의 최근 파일 복원 구문(`ResolvedRecentProjectAccess`)에서 `stopAccessingIfNeeded`가 `defer` 구문 또는 롤백 시점에 누락 없이 호출되는지 최종 점검을 권장합니다.
