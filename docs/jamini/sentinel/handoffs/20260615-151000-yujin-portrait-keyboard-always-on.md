DEX_REVIEW_READY
역할: 유진
범위: portrait keyboard always-on with boundary handles
읽은 파일:
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [SubtitleSegmentEditingPresentationPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleSegmentEditingPresentationPolicy.swift)
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
- [EditorCanvasView+SubtitleEditorEditMode.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+SubtitleEditorEditMode.swift)
- [KeyboardNavigationOverlayPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift)
- [EditorTextInputNavigationController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift)
- [TimelineContexts.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineContexts.swift)

결론:
세로 통합 편집 모드(`keepsTouchWidgetVisibleDuringEditing == true`)에서는 키보드가 상시 켜진 단일 상태를 유지해야 하므로, (1) 키보드 dismiss/resign 흐름에서 세로 모드 분기 방어막(Shield)을 제공하고, (2) 편집 상태에서도 자막 세그먼트 핸들(화살표/다이아몬드)이 노출되어 interaction이 가능하도록 UI 조건 분기(`isEditing` 대신 `keepsTouchWidgetVisibleDuringEditing`)를 보정해야 합니다.

findings:
1. **위험한 blur/dismiss seam**:
   - `KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide`: 키보드가 내려갈 때 편집 해제 여부를 결정하는데, 세로 모드 분기가 없음. 세로 모드 시 항상 `false`를 리턴하도록 확장 필요.
   - `EditorCanvasView+Keyboard.swift` 내 `handleTextFocusChanged`: blur(`focused == false`) 시점 `editorMode`를 `.normal`로 강제 리셋함. 세로 통합 모드일 경우 이 전이를 차단해야 함.
   - `EditorTextInputNavigationController.deactivateKeyboardRetentionImmediately`: text focus를 잃거나 interaction이 끝날 때 `resignFirstResponder()`를 호출함. 세로 모드일 때는 retention 상태를 상시 활성화하여 키보드를 유지해야 함.
2. **경계 조정 핸들 노출 Seam**:
   - `SubtitleFrameTrackView.swift` 710라인/763라인: `context.editingSubtitleID == nil` 일 때만 다이아몬드/화살표 핸들을 그림. `context.keepsTouchWidgetVisibleDuringEditing`이 `true`이면 편집 중이더라도 핸들을 그리도록 조건을 우회해야 함.
   - `SubtitleSegmentEditingPresentationPolicy.showsBoundaryArrows`: `!isEditing`일 때만 arrows를 보여주는데, 세로 모드용 파라미터를 추가하거나 호출처에서 `isEditing`에 `!keepsTouchWidgetVisibleDuringEditing` 등을 매핑해 주어야 함.

defer:
- 세로 모드일 때 외부 기기(External Hardware Keyboard) 연결 감지 시에는 소프트웨어 키보드가 뜨지 않으므로, 이 경우에 대한 layout 깨짐 및 safeArea 영향 분석은 별도 롤백/예외 티켓으로 이관(defer).

덱스 확인 포인트:
- `keepsTouchWidgetVisibleDuringEditing` 플래그는 세로 모드(`isPortraitIntegratedEditMode`)와 동의어이므로, `SubtitleFrameTrackView` 및 `EditorCanvasView`에서 이 값을 기준으로 키보드 락 유지 및 핸들 조건 우회를 통합 제어하는 설계가 타당한지 확인 바랍니다.
