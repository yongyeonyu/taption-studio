DEX_REVIEW_READY
역할: 서린 (QA & False Confidence Audit)
범위: iPad keyboard disappearance log root-cause timeline review
읽은 파일:
- [TimelineDiamondHandleView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineDiamondHandleView.swift)
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
- [latest.jsonl](file:///Users/u_mo_c/Documents/taption/ios/Reports/Automation/20260617-011410-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E-latest.jsonl)
- [input.jsonl](file:///Users/u_mo_c/Documents/taption/ios/Reports/Automation/20260617-011410-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E-input.jsonl)

결론:
- 키보드가 사라지고 에디터 세션이 붕괴된 근본 원인은 **"스크러빙에 의한 selectedSubtitleID 급격 이동 시, 기존의 pending transfer target 상태가 정리되지 않고 강제로 덮어써져 상태 불일치(State Desync)가 발생했기 때문"**이다.
- 대량의 `input_subtitle_boundary_handle` phase: "reset" (preserves_keyboard: false) 로그는 뷰포트 이탈로 인해 기존의 다이아몬드/화살표 핸들 뷰들이 **일제히 화면에서 소멸(onDisappear)되면서 남긴 사후 로그**일 뿐, 키보드를 죽인 직접적인 원인(Active Trigger)이 아니다.

findings:
1. **시간순 인과 분석**:
   - **[16:13:29.670Z]** `edit_next` 호출로 `5B3DCD07` (index 10) 세그먼트로의 transfer 예약.
   - **[16:13:29.909Z]** `video_panel_volume_slider` 개입.
   - **[16:13:30.171Z]** 스크러빙 조작으로 인해 플레이헤드가 frame 5211 (index 67, `38F12854-...`) 로 급격 이동 (`playback_active_subtitle_synced` 발생).
     - 이때 `onChange(of: selectedSubtitleID)` 에서 `editorMode.isEditing == true` 조건으로 인해 `prepareTextEditingTransferIfNeeded(to: 38F12854-...)` 가 호출되어 `pendingSubtitleEditorTransferTargetID` 가 index 67로 변경됨.
   - **[16:13:30.232Z - 16:13:30.238Z]** 뷰포트 이탈로 인해 index 3~10의 핸들 뷰들이 소멸하면서 `.onDisappear { resetInteractionState() }` 가 일제히 기동, 대량의 `reset` 로그 방출.
   - **[동시점]** 기존 활성 UITextView(index 9, `BDF5EC02`)가 dismantle 되며 `blur` 이벤트 도착.
     - 하지만 이미 `pendingSubtitleEditorTransferTargetID`가 index 67로 오염된 상태이므로, `handleTextFocusChanged` 에서 `pendingSubtitleEditorTransferTargetID != nil` 조건에 매칭되어 그냥 return 함. (정상 해제 파이프라인 누락)
   - **[16:13:31.706Z]** 키보드는 물리적으로 소멸했으나 상태는 `.transferring`에 굳어 있는 desync 누적 끝에 `editor_session_exited` 발생.

2. **가설 반증 (False-Confidence Audit)**:
   - *가설 A: 볼륨 슬라이더가 윈도우 오버레이를 건드려서 포커스가 해제되었다?*
     - **반증**: 볼륨 슬라이더가 해제된 16:13:29.951Z 이후에도 `playback_active_subtitle_synced`가 정상 수신되었으며, 에디터 세션 닫힘 시점(16:13:31.706Z)까지 세션이 유지되어 직접적 원인이 아님.
   - *가설 B: onDisappear reset 로그의 preserves_keyboard = false가 활성 키보드를 해제했다?*
     - **반증**: `resetInteractionState()`는 UI 제스처 상태만 리셋할 뿐 `resignFirstResponder()`를 부르지 않음. 즉, 이것은 소멸에 대한 결과 징후(Symptom)이지 원인(Trigger)이 아님.

defer:
- 해당 스크러빙/드래그 시점의 transfer 차단 로직 적용 후, 뷰포트 강제 이동 및 뷰 dismantle 시에 `pendingSubtitleEditorTransferTargetID`가 깔끔하게 `nil`로 떨어지는지 검증용 단위 테스트 보강이 권장됨.

덱스 확인 포인트:
- **스크러빙 시작 시점의 선제 차단**: 스크러빙(`onScrubToFrame` / `onTrackpadPlayheadScrubToFrame`)의 시작인 `handleTimelineUserNavigationStarted()` 시점에 반드시 `textInputNavigationController.cancelPendingSubtitleEditorTransfer()`를 호출해 예약을 사전에 파괴해야 함.
- **onChange Guard 조건**: `.onChange(of: selectedSubtitleID)` 내부에서 사용자 조작 경로가 텍스트 편집이 아닐 경우(예: 스크러빙 중인 경우)에는 `prepareTextEditingTransferIfNeeded`를 호출하지 않도록 가드해야 함.
