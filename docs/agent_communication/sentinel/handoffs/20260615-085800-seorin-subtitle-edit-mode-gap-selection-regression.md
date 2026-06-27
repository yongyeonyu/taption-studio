DEX_REVIEW_READY
역할: 서린
범위: subtitle edit-mode gap selection regression
읽은 파일:
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
- [EditorTextInputNavigationController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift)

결론:
- 무음세그먼트(gap) 선택 시 편집모드가 강제 해제되는 원인은 gap row 클릭 직후 포커스 전이 타겟이 즉시 소멸하여 이전 텍스트 뷰의 비동기 blur 이벤트를 방어해줄 보존막이 사라지기 때문입니다.
- 이 종료를 유발하는 정확한 조건문 위치와 owner 후보 함수, 그리고 이로 인한 거짓 신뢰 위험(False-Confidence Risks)을 정리하여 보고합니다.

---

## findings:

### 1. Owner 함수 후보 및 Exact Place (종료 유발 조건)
- **소유 파일**: [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
- **오너 후보 함수**: `beginSubtitleTextEditingCommon`
- **정확한 코드 지점 (L127-130)**:
  ```swift
  let isGap = editorSubtitles.first(where: { $0.id == segmentID })?.isGap == true
  if isGap {
      textInputNavigationController.completeSubtitleEditorTransferIfNeeded(focusedSegmentID: segmentID)
  }
  ```

### 2. 편집모드 종료 상세 메커니즘
1. 사용자가 무음 영역(gap row)을 선택하면 `beginSubtitleTextEditingCommon`이 구동됩니다.
2. 타겟 segment가 gap이므로 위 `isGap` 가드가 참이 되어 즉시 `completeSubtitleEditorTransferIfNeeded(focusedSegmentID: gapID)`가 실행됩니다.
3. 이 호출로 인해 `EditorTextInputNavigationController` 내부의 `pendingSubtitleEditorTransferTargetID`가 `nil`로 리셋되고 키보드 보존 전이가 완전 종료 처리됩니다.
4. gap row는 텍스트 입력창이 없으므로 `becomeFirstResponder()`를 통해 포커스를 재수립하지 못합니다.
5. 이 상태에서 이전 텍스트 뷰가 비동기로 blur 처리되며 `handleTextFocusChanged(focused: false)`가 유입될 때, 보존 상태(`pendingSubtitleEditorTransferTargetID`, `isKeyboardRetentionActive`)가 모두 파괴되어 있으므로 아래 분기를 타고 `editorMode = .normal`로 완전히 복귀(종료)합니다.
   ```swift
   } else if isEditingTextInputMode(mode, segmentID: segmentID) {
       editorMode = .normal(selectedID: selectedSubtitleID)
   }
   ```

### 3. False-Confidence Risks (거짓 신뢰 위험)
- **단위 테스트 통과로 인한 착시**:
  - `ContentViewModelTests`나 `EditorTextInputNavigationControllerTests`는 가상 데이터와 동기식 mock 호출을 위주로 검증하므로, 실제 비동기 blur 전이 및 gap 텍스트 뷰 부재로 인해 발생하는 런타임 편집창 해제 상태를 탐지하지 못합니다.
  - 이로 인해 "테스트 스위트가 모두 Pass되므로 편집 모드가 정상 작동할 것이다"라는 거짓 신뢰를 주지만, 실제 실기기 조작 시에는 gap을 선택할 때마다 키보드가 닫히고 에디터 편집 모드가 강제 해출되는 regression이 방치되는 결과를 낳습니다.

---

## defer:
- `isGap`인 경우 강제 complete 처리를 제거하고, gap row를 타겟으로 삼았을 때에도 가상의 `pendingSubtitleEditorTransferTargetID`를 전이 완료 시까지 보존할 수 있도록 예외 분기 처리를 구현해야 합니다.

## 덱스 확인 포인트:
- `isGap` 일 때 complete를 동기적으로 부르게 한 설계가 의도된 UX(무음 클릭 시 강제로 키보드를 내리는 의도 등)였는지 덱스의 확인이 필요합니다.
