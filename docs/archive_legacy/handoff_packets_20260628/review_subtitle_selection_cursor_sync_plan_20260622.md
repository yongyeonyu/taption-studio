DEX_REVIEW_READY
역할: 유진
범위: normal/edit subtitle selection cursor sync planning
읽은 파일:
- [EditorMode.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorMode.swift)
- [EditorTextInputNavigationController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift)
- [SubtitleEditModeCoordinator.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleEditModeCoordinator.swift)
- [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)

결론:
일반 모드에서 하이라이트된 `selectedSubtitleID` 상태로 편집 모드에 진입할 때 텍스트 커서와 키보드 탐색 대상 ID가 엇갈리는 현상을 방지하기 위해, 의존성 순환 우려가 있는 전역 싱크 Coordinator 방식 대신 상태 전이 시점(State Transition Seam)에서 ID 캐시를 일관적으로 동기화하는 구조 개선 계획을 마련했습니다.

findings:

1. **원인 분석 (Drift Cause)**:
   - `EditorTextInputNavigationController`는 `keyboardNavigationCurrentSegmentID(fallback:)`을 계산할 때, 이전에 실행되었던 잔여 상태인 `queuedVerticalNavigationTargetID`, `pendingSubtitleEditorTransferTargetID`, `keyboardNavigationInteractionSourceID`, `keyboardRetentionInputSegmentID`를 fallback ID(`selectedSubtitleID` 등)보다 우선적으로 탐색함.
   - 일반 모드에서 탭이나 재생 헤드 스크럽으로 하이라이트 대상(`selectedSubtitleID`)이 변경되었음에도 불구하고, 위 잔여 ID들이 클리어되거나 새 ID로 정렬되지 않고 그대로 유지되기 때문에 편집 모드 진입 시 엉뚱한 예전 세그먼트를 가리키며 엇갈림(Out-of-Sync)이 발생함.

2. **동기화 정책 (Sync Rule)**:
   - **단방향 상태 정렬**: 편집 대상 및 선택 하이라이트의 단일 원천(Source of Truth)은 `EditorMode`의 세션 세그먼트 ID로 일원화함.
   - **상태 전이 시점 동기화**: 일반 모드에서 선택 ID가 바뀌거나 편집 모드로 신규 진입할 때, `textInputNavigationController`에 동기화 명령을 수동 전달하여 내부 잔여 캐시 ID들을 하나의 대상 ID로 즉시 강제 통일(Override)하도록 함.

3. **안전한 최소 패치 Seam**:
   - **`EditorTextInputNavigationController.swift`**:
     - 이전 상태 잔류 ID들을 덮어쓰고 강제 정렬하는 `syncNavigationTarget(to segmentID: UUID?)` 함수 정의:
       ```swift
       func syncNavigationTarget(to segmentID: UUID?) {
           if let segmentID {
               activeSegmentID = segmentID
               keyboardRetentionInputSegmentID = segmentID
               keyboardNavigationInteractionSourceID = segmentID
               queuedVerticalNavigationTargetID = nil
               pendingSubtitleEditorTransferTargetID = nil
           } else {
               clear()
           }
       }
       ```
   - **`ContentViewModel.swift` 및 `ContentViewModel+Playback.swift`**:
     - `selectedSubtitleID`가 갱신되는 분기(예: `selectionIDForPlaybackSync` 등)마다 `textInputNavigationController.syncNavigationTarget(to: selectedSubtitleID)`을 호출하는 Seam 추가.
   - **`EditorCanvasView+SubtitleEditorEditMode.swift`**:
     - 사용자가 텍스트 행을 탭하여 편집 초점을 획득하거나 `beginNormalSubtitleEditTextFocus`를 시작할 때 즉시 `syncNavigationTarget(to: targetID)`를 명시적으로 실행하여 정렬 보장.

4. **검증 리스크**:
   - **포커스 획득 시점 레이스 컨디션**: 키보드 입력 레지스터 활성화(`becomeFirstResponder`) 시점에 텍스트 뷰가 윈도우에 부착되지 않아 포커스 획득이 실패하고, 그 상태에서 sync가 강제로 클리어되어 키보드가 닫히는 오작동 리스크 존재. (sync 정렬 시 `isFirstResponder` 및 윈도우 부착 여부를 보호하는 쉴드 로직과 연계 필요).

5. **테스트 포인트 (Test Verification)**:
   - 일반 모드에서 세그먼트를 탭하여 선택 후 재생을 진행하고(selected ID와 active ID가 다르게 교차되는 상황), 그 자리에서 편집 모드 진입 시 `keyboardNavigationCurrentSegmentID()`가 즉시 active/selected ID와 일치함을 단언하는 유닛 테스트 수립.
   - 위 상태에서 방향키 네비게이션(Up/Down) 작동 시 엇갈림 없이 바로 인접한 위/아래 행으로 정상 스크롤 탐색되는지 검증.

defer:
- 재생 중 자막 루프(Loop Playback) 모드 실행 상태에서 편집 모드로 들어왔을 때, 루프 구간과 텍스트 커서 동기화 정합성 확인.

덱스 확인 포인트:
- `SubtitleEditModeCoordinator.swift`에 정의된 `adjacentID(from:direction:)` 탐색 구조가 `syncNavigationTarget`으로 인해 ID가 변경되는 시점에 인덱스 리빌드가 정상적으로 이루어져 에러를 던지지 않는지 테스트 필요.
