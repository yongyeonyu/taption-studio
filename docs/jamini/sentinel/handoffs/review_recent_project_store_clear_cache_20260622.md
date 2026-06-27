DEX_REVIEW_READY
역할: 서린 (QA / False-Confidence / Fixture Truth)
범위: RecentProjectStore temp-workspace storage and cache clear
읽은 파일:
- [RecentProjectStore.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Project/RecentProjectStore.swift)
- [TaptionTemporaryWorkspace.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Diagnostics/TaptionTemporaryWorkspace.swift)
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
- [RecentProjectStoreTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/Core/RecentProjectStoreTests.swift)
- [ContentViewModelTests+Import.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+Import.swift)

결론:
- `RecentProjectStore`의 데이터 저장소를 기존 `UserDefaults.standard`에서 `TaptionTemporaryWorkspace` 하위의 파일(`recent_projects.json`)로 이전함으로써, 요구사항인 "최근 프로젝트 저장 위치 임시폴더 이전" 및 "Clear Cache(임시폴더 일괄 삭제) 클릭 시 최근 프로젝트 목록도 동시 제거"를 우아하게 해결할 수 있습니다.
- 단, OS 수준의 강제 임시 디렉토리 소거 동작으로 인한 유실 위험, 다운그레이드 시 이전 버전과의 호환성 문제(Rollback Risk), 그리고 테스트 격리 방안을 사전에 대비해야 합니다.

findings:
1. **UserDefaults 마이그레이션 및 하위 호환성 (Compatibility)**
   - `RecentProjectStore.load()` 호출 시, 최초 1회 기존 `UserDefaults`에 보관되어 있던 `easy_caption.recent_projects.v1` 데이터를 읽어와 `recent_projects.json` 파일에 써주고 `UserDefaults`에서 데이터를 삭제하는 Migration 로직을 제공해야 합니다.
   - 단, 사용자가 구버전으로 다운그레이드하는 상황을 대비한다면 `UserDefaults` 데이터를 삭제하지 않고 유지하거나 클리어 버튼 동작 때만 양쪽을 명시적으로 비워주는 형태도 대안이 될 수 있습니다.
2. **TaptionTemporaryWorkspace.clear의 영향**
   - `TaptionTemporaryWorkspace.clear()`는 `TaptionTemporaryWorkspace` 폴더 전체를 물리적으로 삭제(`removeItem(at:)`)합니다.
   - 따라서 이 폴더 하위에 JSON 파일로 저장하면 Clear Cache 버튼(메인 VM의 `clearTemporaryWorkspace()`)을 누를 때 별도 작업 없이 파일이 소거되며, 다음 `load()` 호출 시 빈 배열 `[]`을 온전히 반환합니다.
   - 단, UI 상에서 `ContentViewModel.recentProjects` 바인딩이 Clear 즉시 갱신되도록, `clearTemporaryWorkspace()` 함수에서 최근 프로젝트 로드 메서드(`loadRecentProjects()` 등)를 명시적으로 트리거해 뷰모델 상태를 동기화해주어야 합니다.
3. **OS 수준의 임시 폴더 삭제 및 데이터 유실 리스크 (Temporary Storage Lifetime)**
   - `TaptionTemporaryWorkspace`는 `FileManager.default.temporaryDirectory` (`tmp/`) 산하에 위치합니다. iOS는 기기 재부팅 또는 디스크 공간 부족 상태 시 `tmp/` 영역의 파일들을 경고 없이 회수할 수 있습니다.
   - 최근 프로젝트 목록이 간헐적으로 유실되어도 무방한 캐시성 데이터라면 현재 설계가 이상적이나, 유실되면 안 되는 중요 데이터일 경우 `Application Support` 또는 `Documents` 내의 Taption 전용 데이터베이스/저장소 영역에 저장한 후 `clear` 시점에 직접 경로를 타겟팅해 지워야 안전합니다.
4. **테스트(Tests) 코드 격리 영향**
   - `RecentProjectStoreTests`와 `ContentViewModelTests+Import`에서는 테스트 격리를 위해 `UserDefaults(suiteName: UUID().uuidString)`를 사용하고 테스트 종료 시 tearDown을 수행하고 있었습니다.
   - 파일 기반 저장소로 이관 시, `RecentProjectStore`에 저장 폴더 주입 경로(`baseDirectoryURL: URL?`)를 옵셔널하게 오픈해두어야 합니다. 테스트 스위트에서는 이를 활용해 격리된 UUID 임시 폴더를 주입해 병렬 테스트 격리를 보장할 수 있습니다.

defer:
- (없음) 구현은 하지 않고 리포트만 안전하게 보관.

덱스 확인 포인트:
- 최근 프로젝트 정보가 OS 디스크 정리 정책에 의해 정리(유실)될 가능성을 감수하고 `TaptionTemporaryWorkspace` (`tmp/` 하위)에 계속 보관할 것인지 확인이 필요합니다. (그렇지 않다면 `Application Support` 하위가 권장됩니다.)
- 다운그레이드/롤백 시 구버전이 이 변경사항을 알지 못하므로, 데이터를 미러링(Dual-write) 형태로 UserDefaults에도 계속 적어둘 것인지, 아니면 과감히 단방향 마이그레이션 후 UserDefaults를 정리할 것인지 판정이 필요합니다.
