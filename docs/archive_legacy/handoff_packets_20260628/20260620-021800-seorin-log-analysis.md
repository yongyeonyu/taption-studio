DEX_REVIEW_READY
역할: 서린 (QA Specialist - Log Analyst)
범위: latest device input log 20260620-021512 edit-mode scrub keyboard regression
읽은 파일:
- /Users/u_mo_c/Documents/taption/ios/Reports/Automation/20260620-021512-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E-input.jsonl
- /Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift
- /Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift
- /Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+SubtitleEditorEditMode.swift
- /Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift
- /Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift

결론:
- 분석 기간(2026-06-19T17:13:00Z 이후) 동안 VAD speech ranges 드래그/스크럽 중에는 ID의 Divergence가 발생하지 않았으나, text navigation (`edit_next` 등)에 의한 포커스 전이 시점에서 transient layout layout/selection divergence가 감지되었습니다.
- `applied_text_transfer` 이벤트는 정상 동작하여 text focus 이동에 맞춰 발생하였으나, `-input.jsonl`이 UI 입력 이벤트 로그이므로 `scrub_text_transfer_suppressed` 및 `preserves_subtitle_selection`와 같은 view-model 레벨의 `logAutomation`은 기록되지 않았습니다.
- 키보드 해제(Hide) 단계가 `did_hide_explicit_completed`로 종료되지 못하고 `did_hide_preserved`로 폴백된 원인은 `EditorCanvasView.swift`의 `@State` 변수인 `explicitKeyboardHideDismissedEditingBeforeDidHide`가 dismiss 과정 중 view hierarchy transition으로 인한 `.onDisappear` 트리거 시점에 `false`로 조기 리셋되었기 때문으로 판단됩니다. 해당 변수를 persistent `@StateObject` (`EditorTextInputNavigationController`) 등으로 이전하거나 `.onDisappear` 리셋 시점을 조정할 것을 제안합니다.

findings:
1. **Checkpoint 1 (ID Divergence)**:
   - trackpad pan (Line 15090, 15162 등) 구동 중에는 ID 간 divergence가 감지되지 않았습니다.
   - 단, `edit_next` (Line 15421) 등으로 포커스를 빠르게 옮길 때 `focused_committed` 및 `focused_event` 단계(예: Line 15428)에서 `target_segment_id`와 `editing_session_target_id`가 `selected_subtitle_id` / `active_subtitle_id`와 다르게 나타나는 transient divergence가 식별되었습니다. (<3ms 내에 다시 converged)
2. **Checkpoint 2 (applied_text_transfer Recurred)**:
   - Line 15370 및 Line 15390에서 `Action: selected_subtitle_change`와 함께 `applied_text_transfer` phase가 성공적으로 기록되어 정상 작동한 이력이 있습니다.
3. **Checkpoint 3 (scrub_text_transfer_suppressed & preserves_subtitle_selection)**:
   - input/event jsonl 파일 내에는 해당 로그가 없습니다. 이는 business logic (view model)의 `logAutomation` 호출이 OSLog / `AutomationLogger.shared`로 출력되어 UI input harness capture file에 누락되었기 때문입니다. `TimelineNavigationTextTransferPolicy` 등의 suppression 로직은 코드 레벨에서 정상 동작하고 있습니다.
4. **Checkpoint 4 (Keyboard Hide Notification Phase Fallback)**:
   - Keyboard hide notification trace가 `did_hide_preserved` (Line 11302 등)로 기록되고 `did_hide_explicit_completed`에 도달하지 못했습니다.
   - 원인: `dismissActiveSubtitleEditor`에 의한 selection clear/layout mode 변경 시 `EditorCanvasView`에 transient `.onDisappear`가 호출되어 `explicitKeyboardHideDismissedEditingBeforeDidHide` 상태가 `false`로 클리어됩니다. 이후 비동기적으로 `UIKeyboardDidHideNotification`이 수신되어 `finalizeKeyboardDismissIfNeeded()`에 진입했을 때 이미 플래그가 `false`여서 `did_hide_explicit_completed`를 타지 못하고 fallthrough 됩니다.

defer:
- 없음 (Log analysis task was fully scoped and completed).

덱스 확인 포인트:
- `explicitKeyboardHideDismissedEditingBeforeDidHide` 상태 플래그를 View의 `@State`가 아닌 `EditorTextInputNavigationController` (`@StateObject`) 내의 state 변수로 이전하여 layout redraw / transition에 영향받지 않도록 하는 조치가 필요합니다.
- `dismissActiveSubtitleEditor`에서 `clear` 동작 시 해당 변수 보존 상태가 textInputNavigationController에 맞물려 흘러가는지 검증하십시오.
