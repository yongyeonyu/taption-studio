DEX_REVIEW_READY
역할: 한결
범위: next patch from latest iPad log: stale timeline_navigation_focus_frame remains after explicit keyboard hide normal-mode transition
읽은 파일:
- [EditorCanvasView+SubtitleEditorEditMode.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+SubtitleEditorEditMode.swift)
- [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)

결론:
- 명시적 키보드 숨김(explicit keyboard hide) 및 dismissActiveSubtitleEditor 호출 시점에 `timelineNavigationFocusFrame`과 `timelineSelectionFocusToken`을 명시적으로 `nil`로 리셋하여 stale focus 찌꺼기를 클리어하는 가장 좁은 패치 제안 도출.

findings:
1. **버그 현상 및 분석**:
   - 최신 iPad 로그(`/Reports/Automation/20260621-173220-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E-input.jsonl`) 및 d85428f25 체크아웃 기준 코드 분석.
   - 키보드가 명시적으로 숨겨지고 일반 모드로 전이된 이후에도, `timelineNavigationFocusFrame`이 `455`로, `timelineSelectionFocusToken`이 존재(`timeline_selection_focus_token_present = true`)한 상태로 계속 남아서 플레이헤드와 포커스 오염 유발.
2. **원인**:
   - `EditorCanvasView+SubtitleEditorEditMode.swift` 내 `dismissActiveSubtitleEditor()` 함수에서 편집 모드를 해제할 때 `editorMode = .normal(selectedID: selectedSubtitleID)` 등으로 전이하지만, 기존에 설정되었던 뷰포트/플레이헤드 포커싱 상태인 `timelineNavigationFocusFrame`과 `timelineSelectionFocusToken`을 정리해 주는 로직이 누락되어 stale 상태가 잔존함.

제안 패치 (Proposed Patch):
- `EditorCanvasView+SubtitleEditorEditMode.swift`의 `dismissActiveSubtitleEditor()` 내에서 두 상태 프로퍼티를 동기적으로 `nil` 클리어:
```diff
    func dismissActiveSubtitleEditor() {
        cancelDeferredSubtitleEditTextFocus()
        suppressTimelineInlineTextFocusDuringUserNavigation = false
        subtitleEditTextFocusTargetID = nil
        keyboardWasVisibleDuringTextEditingSession = false
        textInputNavigationController.clear(
            preservingExplicitKeyboardHide: textInputNavigationController.hasPendingExplicitKeyboardHide
        )
        editorMode = .normal(selectedID: selectedSubtitleID)
+       timelineNavigationFocusFrame = nil
+       timelineSelectionFocusToken = nil
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
```

defer: (none)

덱스 확인 포인트:
- `ContentViewModelTests` 또는 `EditorFrameLayoutTests` 에서 편집 해제 시 stale focus frame 및 token이 null로 정리되는지 단언문 추가 및 확인.
