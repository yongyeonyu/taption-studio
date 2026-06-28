DEX_REVIEW_READY
역할: 서린
범위: edit-mode subtitle widget focus near ruler
읽은 파일:
- [SubtitleEditorScrollFollowPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleEditorScrollFollowPolicy.swift)
- [SubtitleEditorPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleEditorPanelView.swift)
- [SubtitleEditorScrollFollowPolicyTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/SubtitleEditorScrollFollowPolicyTests.swift)

결론:
편집모드 자막 에디터 진입 시 포커스된 행이 뷰포트의 정중앙(`.center`) 대신 룰러 바로 위 하단 영역(`.bottom` 혹은 하단 패딩 정렬)으로 자리잡게 만들기 위해 수정해야 할 소유자(Owner) 파일과 최소 회귀 테스트 후보를 식별하였습니다.

findings:
1. **수정 대상 소유자(Owner) 파일 및 위치**
   - **[SubtitleEditorScrollFollowPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleEditorScrollFollowPolicy.swift)**:
     - **목적**: 뷰포트 정렬 위치 결정을 담당하는 핵심 비즈니스 로직.
     - **수정안**: `SubtitleEditorSelectionFollowBehavior` 열거형에 `.bottom` (또는 하단 마진을 고려한 `.bottomAlign(padding: CGFloat)`) 케이스를 신설합니다.
     - **정책 적용**: `selectionFollowBehavior(source:)`에서 `.editorSelection` (혹은 편집모드 진입/포커스 변경 시의 특정 소스) 조건에 대해 `.bottom`을 반환하도록 분기를 변경합니다.
     - **오프셋 헬퍼 설계**: 타겟 행의 하단 경계(`rowMaxY`)를 기준으로 뷰포트의 유효 하단 경계(`currentTop + viewportHeight - margin`)에 정렬되게 만드는 오프셋 계산 로직(`bottomAlignTargetOffset`)을 설계하여 뷰포트가 과도하게 내려가거나 잘리지 않도록 안전 오프셋을 반환합니다.
   - **[SubtitleEditorPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleEditorPanelView.swift)**:
     - **목적**: `ScrollView`와 `ScrollViewReader`를 통해 물리적 스크롤 액션을 직접 수행하는 뷰 레이어.
     - **수정안**: `scrollTo(id:animated:source:proxy:)` 내부의 `switch` 분기문에서 새롭게 추가된 `.bottom` 케이스를 처리하도록 연동합니다. SwiftUI의 `ScrollPosition(id: id, anchor: .bottom)`을 설정하거나, 계산된 하단 오프셋을 `scrollToContentOffset`으로 전달합니다.

2. **최소 회귀 테스트 후보 (TaptionTests)**
   - **[SubtitleEditorScrollFollowPolicyTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/SubtitleEditorScrollFollowPolicyTests.swift)**:
     - 신규 추가된 `selectionFollowBehavior` 정책이 특정 포커스/에디터 선택 소스에서 `.bottom` 혹은 `.bottomAlign`을 정상적으로 도출하는지 Assert 검증하는 테스트 케이스를 신설합니다.
     - `.bottom`용 오프셋 연산 헬퍼가 뷰포트 경계값 및 패딩 파라미터를 입력받았을 때 기대하는 정확한 contentOffset을 계산하는지 다양한 뷰포트 높이 시나리오로 단위 테스트를 작성합니다.
     - **핵심 회귀 예방**: 재생 중 자동 스크롤(`.timelineTrackpad`) 시 적용되는 기존의 `.keepVisible(padding:)` 정책 및 픽셀 보존성이 오염되어 다른 모드에서 스크롤이 요동치는 일이 없도록 기존 `trackpadSelectionFollowUsesKeepVisibleViewportRule` 등의 테스트 리그를 보존하며 동시 검증합니다.

defer: none

덱스 확인 포인트:
- 소프트웨어 키보드가 올라왔을 때와 외장 키보드가 연결되어 닫혀있을 때의 `viewportHeight` 동적 프레임 차이를 고려하여 하단 오프셋 마진을 동적으로 산출하지 않으면, 가상 키보드가 자막 마지막 줄을 가려 포커스된 행이 눈에 보이지 않게 되는 UI 교착(Occlusion) 리스크가 존재하므로 이에 대한 가상 키보드 가시 높이 감산 로직 연동 확인이 필요합니다.
