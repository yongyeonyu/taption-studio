DEX_REVIEW_READY
역할: 서린 (QA & Logging Coverage Auditor)
범위: Microscope interaction logging coverage review
읽은 파일:
- [InteractionDiagnosticsLogger.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Diagnostics/InteractionDiagnosticsLogger.swift)
- [AutomationLogger.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Diagnostics/AutomationLogger.swift)
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
- [EditorCanvasView+Popups.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Popups.swift)
- [EditorTextInputNavigationController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift)

결론:
- 로그만 보고 사용자의 모든 미세 제스처와 에디터 상태를 역추적(Microscope Replay)하려면, 기존에 단순히 뷰 상태(State Object) 변경 결과만 남기던 것에서 벗어나 **"상태 전이(State Transition)의 계기와 결과"**를 양방향으로 매칭할 수 있는 좁은 계측 지점의 보강이 필수적이다.

findings:
현미경 분석 복원을 위해 보강이 필요한 7대 중앙 이벤트 지점 및 계측 패치 설계 제안:

1. **텍스트 포커스 (Text Focus Transition)**:
   - *현황*: `handleTextFocusChanged` 에서 `editorMode` 변경 로그만 사후 처리됨.
   - *누수*: 포커스를 획득하려는 주체(UITextView)가 실제 UIKit First Responder를 획득한 시점과 유실한 시점이 로깅되지 않음.
   - *계측 제안*: `handleTextFocusChanged(segmentID:focused:mode:)` 진입부에 `"editor_text_focus_changed"` (fields: `focused`, `mode`, `segment_id`) 로그 주입.

2. **Special Navigation (Transfer Pipeline)**:
   - *현황*: `edit_next` 등 터치위젯 버튼 액션 로그만 기록됨.
   - *누수*: `EditorTextInputNavigationController` 내부의 focus transfer target 예약(`pendingSubtitleEditorTransferTargetID`), acquisition shield 설정, cancel 호출 등의 라이프사이클 징후가 부재함.
   - *계측 제안*: `prepareSubtitleEditorTransfer`, `completeSubtitleEditorTransferIfNeeded`, `cancelPendingSubtitleEditorTransfer` 함수 내에 각각 `"focus_transfer_prepared"`, `"focus_transfer_completed"`, `"focus_transfer_cancelled"` 로그 주입.

3. **Timeline Scrubbing (Scrub Progress)**:
   - *현황*: 스크러빙이 완전히 완료(`finished == true`)되었을 때만 `timeline_navigation_scrubbed`가 남음.
   - *누수*: 드래그가 시작된 시점(`finished == false`)과 드래그 중인 궤적 정보가 누락되어 뷰포트 이동 인과 추적이 어려움.
   - *계측 제안*: `scrubTimelineNavigation` 및 `scrubWaveform` 에서 `finished == false` 인 드래그 진행 중에도 `"timeline_scrub_progress"` (fields: `target_frame`, `finished`) 를 로깅.

4. **Popup Confirm/Cancel Actions**:
   - *현황*: merge proposal 팝업 요청 로그(`requested_merge_popup`)는 있으나, 팝업 소멸 결과의 로깅이 파편화됨.
   - *누수*: 사용자가 팝업에서 Confirm을 눌러 timing/split이 실제로 수락되었는지, Cancel을 눌러 기각했는지 명시적 추적이 안 됨.
   - *계측 제안*: `confirmSubtitleSplit`, `cancelSubtitleSplitPopup` 등 팝업 닫힘 관련 액션 콜백 내에 `"editor_popup_resolved"` (fields: `popup_type`, `action: "confirm"/"cancel"`) 공용 로그 추가.

5. **Selection & Editor Mode changes**:
   - *현황*: `selectedSubtitleID` 변경 시 `subtitle_row_selected`만 남음.
   - *누수*: 사용자가 강제로 모드를 닫았는지(Esc, Tap-dismiss), 혹은 selection 변경에 의해 간접적으로 `.normal` 모드로 강제 강등되었는지의 계기 구분이 불명확함.
   - *계측 제안*: `EditorCanvasView.swift` 의 `editorMode` `didSet` 이나 `.onChange(of: editorMode)` 시점에 `"editor_mode_changed"` (fields: `before`, `after`, `trigger`) 로그 기록.

6. **Keyboard Height & Visibility**:
   - *현황*: `updateKeyboardHeight` 에서 height 상태 갱신만 수행.
   - *누수*: 하드웨어 키보드 연결로 인해 높이가 0/80 이하로 떨어지는 현상과 소프트웨어 키보드 토글 시점의 구분이 모호함.
   - *계측 제안*: `updateKeyboardHeight` 에서 height 값 변화 발생 시 `"keyboard_visibility_changed"` (fields: `height`, `is_visible`) 로그 추가.

7. **Haptic & Snap Feedbacks (Drag/Move/Diamond)**:
   - *현황*: `TimelineDiamondHandleView` 에서 제스처 began/ended/reset 로그를 상세히 남김.
   - *누수*: 사용자가 경계를 드래그할 때 실제 마그넷 스냅이 걸려 햅틱 피드백이 나간 프레임 시점과의 연동 데이터가 없음.
   - *계측 제안*: `SubtitleBoundarySnapping` 또는 `SubtitleFrameTrackGestureManager` 에서 snap feedback이 반환되어 진동이 울리는 시점에 `"boundary_snap_triggered"` (fields: `segment_id`, `snap_frame`) 로깅.

defer:
- 신규 로깅 코드 주입 시, 성능 저하(Disk I/O 병목)를 방지하기 위해 `InteractionDiagnosticsLogger`의 파일 쓰기 버퍼링 메커니즘(`flushInterval = 1.0`, `lock`)을 그대로 차용해야 함.

DEX 확인 포인트:
- 계측 코드를 추가하더라도 사용자 미디어 컨텐츠 데이터나 텍스트 데이터의 유출이 없도록, `fields` 파라미터는 `AutomationLogValue` 타입의 primitive type으로 엄격하게 바운딩하여 string/int/double/bool 형태만 저장하는 구조를 유지해야 함.
