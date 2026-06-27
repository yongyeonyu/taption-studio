DEX_REVIEW_READY
역할: 유진 (Interaction Clarity & Editor Workflow)
범위: 01.00.06 arrow behavior vs current timeline inline edit keyboard-retention seam review
읽은 파일:
- [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
- [EditorCanvasView+Actions.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Actions.swift)

결론:
- v01.00.06 에서 도입된 `prepareTextEditingTransferIfNeeded(to:)` 맹목적 호출과 키보드 Dismiss 판정 간략화(`pendingSubtitleEditorTransferTargetID == nil`)의 결합이 스크러빙 시 키보드 세션 고정(Hung)을 유발하는 근본 Regression Seam이다.

findings:
1. **Behavior Delta (동작 델타)**:
   - *v01.00.06 이전*: 키보드 WillHide/DidHide 수신 시 `KeyboardNavigationOverlayPolicy`를 경유하여 복잡한 세션 유지 조건(floating navigation interaction active 등)을 체크하고 dismiss를 수행함.
   - *v01.00.06 (현재)*: `pendingSubtitleEditorTransferTargetID == nil` 가드 조건 하나로 극도로 간소화됨. 동시에 `.onChange(of: selectedSubtitleID)` 내부에서 selection 변경 시 항상 `prepareTextEditingTransferIfNeeded(to: id)`가 호출되어 `pendingSubtitleEditorTransferTargetID` 가 강제 활성화됨.
   - *임팩트*: 스크러빙으로 selection이 강제 이동 시, target ID가 nil이 아니게 되어 `handleKeyboardWillHide` 및 `finalizeKeyboardDismissIfNeeded` 가 dismissActiveSubtitleEditor() 호출에 실패하고, 세션이 `.transferring` 상태로 먹통이 됨.
2. **Exact Owner Files / Functions**:
   - `EditorCanvasView.swift`
     - `.onChange(of: selectedSubtitleID)`
     - `handleKeyboardWillHide()`
     - `finalizeKeyboardDismissIfNeeded()`
   - `EditorCanvasView+Actions.swift`
     - `handleTimelineUserNavigationStarted()`
3. **Safest Current-Fix Direction**:
   - **조치 1**: `handleTimelineUserNavigationStarted()` 가 기동할 때 `textInputNavigationController.cancelPendingSubtitleEditorTransfer()`를 연계 호출하여 스크러빙 드래그 개시와 동시에 transfer 대기 상태를 안전하게 해제.
   - **조치 2**: `.onChange(of: selectedSubtitleID)` 가드 보강:
     ```swift
     if let id = newValue {
         let isScrubbing = subtitleEditorScrollFollowSource == .globalCanvas || subtitleEditorScrollFollowSource == .timelineTrackpad
         if !isScrubbing {
             prepareTextEditingTransferIfNeeded(to: id)
         }
     }
     ```
4. **Proof Risks**:
   - 스크러빙 가드 주입 시, 스페셜 화살표 버튼(`<<` / `>>`)을 탭하거나 키보드 단축키를 눌러 selectedSubtitleID가 바뀌는 정상 네비게이션 시나리오에서는 `prepareTextEditingTransferIfNeeded`가 누락되지 않도록 `subtitleEditorScrollFollowSource` 판단 정밀도를 검증해야 함.

defer:
- 01.00.06-era hard dismiss 로직을 굳이 이전의 복잡한 overlay policy 복구로 해결하려 하지 말고, 스크러빙 시점에 transfer target만 명시적으로 날리는 좁은 방향이 더 안전하므로 이를 추천함.

DEX 확인 포인트:
- **`handleTimelineUserNavigationStarted` 연계 지점**: 이 함수가 글로벌 캔버스 스크러빙 외에 트랙패드 드래그 시에도 올바르게 호출되는지 `EditorCanvasView+Actions.swift` 내의 모든 scrub/drag callback entry를 전수 체크할 필요가 있음.
