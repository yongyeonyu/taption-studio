DEX_REVIEW_READY
역할: 유진 (editor workflow / interaction clarity)
범위: project browser delete and filename-dedup behavior
읽은 파일:
- [ios/Taption/UI/Common/SharedEditorHomeViews.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Common/SharedEditorHomeViews.swift)
- [ios/Taption/UI/Release/ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)

결론:
대표님이 추가로 요청하신 **프로젝트 목록 브라우저 내의 스와이프 삭제 시퀀스(Swipe to Delete)**와, **최근 열어본 프로젝트(중복 허용) vs 물리 프로젝트 파일 목록(파일명 디듀플리케이션 적용)의 상태 분리 및 정렬 정책**을 수립하고 XCTest 검증 영향성을 검토했습니다.

findings:
1. **Swipe to Delete (오른쪽 스와이프 시 왼쪽 휴지통) UI 설계**
   - **위치**: `SharedEditorHomeViews.swift` 의 `ProjectBrowserView` 리스트 행 `ForEach` 스코프 내부.
   - **동작**: SwiftUI의 `.swipeActions(edge: .leading, allowsFullSwipe: false)` 수식어를 단추에 바인딩하여, 유저가 리스트 행을 오른쪽으로 스와이프하면 왼쪽에 Destructive 빨간 휴지통 버튼이 렌더링되게 합니다.
   - **Draft Code**:
     ```swift
     ForEach(entries) { entry in
         Button {
             onOpenProject(entry)
         } label: {
             // 기존 HStack 레이아웃
         }
         .swipeActions(edge: .leading, allowsFullSwipe: false) {
             Button(role: .destructive) {
                 onDeleteProject(entry)
             } label: {
                 Label("Delete", systemName: "trash")
             }
         }
     }
     ```

2. **최근 프로젝트 히스토리 vs 물리 파일 목록 상태 분리 및 중복 제거(Dedup)**
   - **Recent Project Store (히스토리 목록)**:
     - 중복을 허용하여 동일 파일이더라도 열람한 일시(`lastOpenedAt`) 순서대로 타임라인 히스토리에 여러 레코드로 중복 나열됩니다.
   - **Local AISS Project Store (실제 디렉토리 파일 목록)**:
     - 디바이스 샌드박스 폴더에 실제 존재하는 물리 자막 프로젝트 파일(`.aissproj`) 목록을 스캔하여 반환하므로, 동일 파일명에 대해 중복 레코드가 생기지 않도록 `displayName` 또는 `filePath` 해시를 기준으로 유니크 필터링(Deduplication)을 적용합니다.
     - **Draft Code**:
       ```swift
       var filteredEntries: [RecentProjectEntry] {
           var seen = Set<String>()
           return rawEntries.filter { seen.insert($0.displayName).inserted }
       }
       ```

3. **단위 테스트 영향도 (XCTest Impact)**
   - **RecentProjectStoreTests.swift**:
     - 동일 프로젝트 중복 추가 시 최근 순 정렬 및 레코드 보존 여부 검증이 추가되어야 합니다.
   - **LocalAISSProjectStoreTests.swift**:
     - 중복 파일 경로가 스토어에 전달되었을 때, 뷰 모델의 `projectBrowserEntries`가 이를 유니크 필터링하는지 검사하는 Assert 로직을 보강해야 합니다.
   - **ContentViewModelTests.swift**:
     - `testDeleteManagedProjectRemovesProjectFileAssetsAndRecentEntry` 테스트 내에서 삭제 액션 콜백이 호출될 때 물리 디렉토리 삭제와 `RecentStore` cascading delete(연쇄 삭제)가 일치하여 동기화되는지 검증을 고정해야 합니다.

defer:
- 스와이프 제스처 외에 팝업 우측 상단에 "Edit" 편집 모드 토글 버튼을 추가하여 다중 체크박스로 일괄 삭제하는 기능은 v1 범위에서 제외하고 스와이프 단건 삭제로 한정하여 보류(defer)합니다.

덱스 확인 포인트:
- **물리 파일 연쇄 삭제 경고**: 스와이프 삭제 시 별도 확인 알림창(Confirmation Alert) 없이 즉각 물리 파일을 지울 것인지, 혹은 "정말 삭제하시겠습니까?" 컨펌 시트를 띄울 것인지 결정 필요.
