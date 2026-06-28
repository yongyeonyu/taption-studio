DEX_REVIEW_READY
역할: 한결
범위: overwrite keyboard focus plan
읽은 파일:
- [ContentViewModel+SubtitleMerge.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleMerge.swift)
- [EditorCanvasView+Popups.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Popups.swift)
- [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)
- [EditorTextInputNavigationController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift)
- [KeyboardNavigationOverlayPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift)
- [20260621-231134-ipad-overwrite-keyboard-focus-plan-input.jsonl](file:///Users/u_mo_c/Documents/taption/ios/Reports/Automation/20260621-231134-ipad-overwrite-keyboard-focus-plan-input.jsonl)
- [20260621-231134-ipad-overwrite-keyboard-focus-plan-latest.jsonl](file:///Users/u_mo_c/Documents/taption/ios/Reports/Automation/20260621-231134-ipad-overwrite-keyboard-focus-plan-latest.jsonl)

결론:
- 사용자가 덮어쓰기(overwrite)/병합(merge) 액션을 실행할 때 키보드가 닫혔다가 다시 열리는 깜빡임 Jitter가 발생하고 에디터 커서 포커스를 유실하는 오작동의 근본 원인을 규명함.
- 대규모 자막 배열 갱신(renumbering, 삭제 등)으로 인해 기존 텍스트 뷰가 소멸(dismantle)되면서 First Responder가 상실되고, 이에 따라 유입되는 `will_hide` 신호에 의해 키보드와 편집 세션이 강제 종료된 후 뒤늦게 포커스를 다시 잡으려다 발생한 레이아웃 깜빡임임.
- 덮어쓰기/병합 실행 시작 전 키보드 유지를 명시적으로 잠그는 **전용 키보드 보존 잠금(Overwrite/Merge Keyboard Preservation Guard)**을 도입하여 Jitter 및 강제 해제를 차단하는 구체적인 패치 계획을 도출함.

findings:
1. **오작동 인과 관계 (Cause & Mechanism)**:
   - `ContentViewModel+SubtitleMerge.swift` 의 `deleteCoveredSubtitleSegment` 또는 `mergeSubtitleSegments` 연산 수행 시 자막 리스트(`subtitles` 배열)가 통째로 교체 및 재번호 부여됨.
   - 포커스를 쥐고 있던 텍스트 뷰의 부모 Row 뷰가 SwiftUI 뷰 리프레시 과정에서 즉시 dismantle-unregister 되며 First Responder가 순간 상실됨.
   - 시스템으로부터 `keyboardWillHideNotification`(`will_hide`) 알림이 수신되는 시점에 `keyboard_retention_active` 가 `False` 여서 `policy_finalize` 조건에 의해 `dismissActiveSubtitleEditor()` 가 먼저 실행되어 버림.
   - 그 뒤 `selectedSubtitleID` didSet 갱신에 의해 뒤늦게 `becomeFirstResponder` 가 호출되면서 키보드가 다시 강제 상승하여 깜빡임 Jitter가 발생함.

제안하는 최소 패치 솔기 (Proposed Patch Seams):

### 1. `EditorTextInputNavigationController.swift`
- **[NEW] 덮어쓰기/병합 보존 상태 추가**:
  - `private(set) var overwriteMergeKeyboardPreservationSegmentID: UUID?`
  - `var isOverwriteMergeKeyboardPreservationActive: Bool { overwriteMergeKeyboardPreservationSegmentID != nil }`
- **[MODIFY] `isBlockingFocusAcquisitionForKeyboardHide` 및 `releaseTransientStateForNormalTimelineNavigation(reason:)`**:
  - `isOverwriteMergeKeyboardPreservationActive`가 `true`일 경우, `true`를 반환하고 일반 해제를 억제(suppress)하며 조기 리턴하도록 오어(`||`) 가드로 결합.
- **[NEW] `beginOverwriteMergeKeyboardPreservation(segmentID:)` 및 `endOverwriteMergeKeyboardPreservation(segmentID:)`**:
  - 액션 실행 직전에 잠금을 걸고 `activateKeyboardRetention()`을 호출하며, 액션 적용 완료 및 새로운 텍스트 뷰 포커스 획득 성공 통지 시점에 잠금을 풀도록 구현.

### 2. `EditorCanvasView+Popups.swift` & `EditorCanvasView.swift`
- **[MODIFY] 팝업 확정 콜백 (`confirmSubtitleOverwriteProposal()`, `confirmSubtitleMergeProposal()`)**:
  - 뷰 모델 액션을 호출하기 직전에 `textInputNavigationController.beginOverwriteMergeKeyboardPreservation(segmentID: proposal.keepSegmentID)`를 선제 호출하여 키보드 닫힘 신호를 선제 차단.
- **[MODIFY] 포커스 완료 핸들러 (`handleSubtitleEditorTextFocusChanged` 또는 `focus_acquired` 시점)**:
  - 덮어쓰기 완료 후 새 자막 ID가 텍스트 뷰의 First Responder를 안전하게 획득한 시점에 `textInputNavigationController.endOverwriteMergeKeyboardPreservation(segmentID: targetID)`를 호출해 잠금을 해제.

### 3. `KeyboardNavigationOverlayPolicy.swift`
- **[MODIFY] `shouldFinalizeEditingOnSoftwareKeyboardDidHide(...)`**:
  - `isOverwriteMergeKeyboardPreservationActive`가 `true`인 동안에는 시스템이 키보드를 닫으려고 하더라도 에디터를 강제 finalize하지 않도록 가드 추가.

concise risks:
- 액션 도중 에러가 나거나 비정상 리턴이 생겨 `endOverwriteMerge...` 가 호출되지 않을 경우 키보드가 닫히지 않는 누수(leak) 위험이 존재함. 반드시 `defer` 또는 `do-catch` 블록 등을 통해 안전하게 클리어되도록 조치해야 함.

덱스 확인 포인트:
- 덮어쓰기/병합 확정 직후 뷰포트 recenter 동기화와 키보드 유지 가드가 부드럽게 공조되어 플레이헤드 위치의 자막이 즉시 포커스 커서를 받는지 실기기 수동 Proof 시나리오 점검 필요.
