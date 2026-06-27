DEX_REVIEW_READY
역할: 한결
범위: latest iPad log analysis: edit-mode subtitle segment length drag hides/reopens keyboard
읽은 파일:
- ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift
- ios/Taption/UI/Release/EditorCanvasView+SubtitleEditorEditMode.swift
- ios/Taption/UI/Release/SubtitleFrameTrackView.swift
- ios/Taption/UI/Release/TimelineDiamondHandleView.swift
- ios/Taption/UX/Release/EditorTextInputNavigationController.swift
결론:
- 자막 조정 드래그 시 자막이 최소 길이로 쪼그라드는 원인은 SwiftUI 리플로우 시 DiamondHandleView의 identity가 유실되어 dragTouchOffsetX가 nil로 초기화되어 targetFrame이 튀는 구조적 유실 및 오프셋 미복원 때문임.
- 키보드가 나왔다 들어왔다 하는 루프의 원인은 focusAcquisitionShieldSegmentID가 활성화되어 있어 isBlockingFocusAcquisitionForKeyboardHide가 true로 묶이고, 이로 인해 explicit hide 시에도 키보드 닫기가 무시되어(dismissEditing이 false로 유지됨) 텍스트 뷰가 키보드를 강제 re-focus하기 때문임.
findings:
- Automation Log `/Users/u_mo_c/Documents/taption/ios/Reports/Automation/20260621-173817-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E-input.jsonl` 분석 결과:
  1. `fast_focus_acquisition_prepared` 호출 후 `focus_acquisition_shield_id` 가 채워지면서 `blocking_focus_acquisition_for_keyboard_hide=True` 로 세팅됨.
  2. 이후 `blurred_event`가 오면서 `blur_preserved_acquisition_shield` 분기로 진입하여 텍스트 포커스 유실은 막았으나, `isBlockingFocusAcquisitionForKeyboardHide`가 True여서 키보드 hide 노티 발생 시 일반 모드로 전환하는 `dismissEditingForKeyboardFrameHideIfNeeded`의 동작이 차단됨.
  3. 이로 인해 키보드 프레임 hide(height <= 80)를 소화하지 못하고 re-focus loop를 타서 가상 키보드가 다시 열리고 닫히는 현상(reflow loop)이 무한히 발생함.
- current dirty files 검토 결과:
  - `TimelineDiamondHandleView.swift`의 dragGesture 내 onChanged에서 dragTouchOffsetX = nil인 경우 translation을 사용한 오프셋 역산 복구 처리가 누락됨.
  - `SubtitleFrameTrackView.swift`에서 handle view들에 SwiftUI .id() identity가 누락되어 뷰의 structural identity가 유실되기 쉬움.
  - `EditorTextInputNavigationController.swift`에서 isBlockingFocusAcquisitionForKeyboardHide의 shield 조건이 과도하게 유지됨.
  - `EditorCanvasView+Keyboard.swift`에서 updateKeyboardHeight 내부 preserveKeyboardForLockedEditingIfNeeded() 호출 시 pending explicit keyboard hide에 대한 가드 조건이 누락됨.
defer:
- 실기기 iPad 연결 설치 검증은 유저 명시적인 요청에 따라 본 배치에서는 제외하고, 시뮬레이터 유닛 테스트 검증으로 대체함.
- actual target file list: Taption/UI/Release/SubtitleFrameTrackView.swift, Taption/UI/Release/TimelineDiamondHandleView.swift, Taption/UX/Release/EditorTextInputNavigationController.swift, Taption/UI/Release/EditorCanvasView+Keyboard.swift, Taption/UI/Release/EditorCanvasView+SubtitleEditorEditMode.swift
덱스 확인 포인트:
- DiamondHandleView와 SubtitleBoundaryArrowHandleView에 segment ID 및 edge를 결합한 고유 .id() 모디파이어를 부여하여 identity가 보존되는지 확인.
- dragTouchOffsetX = nil 복구 클로저에서 `dragTouchOffsetX = value.location.x - (originX + value.translation.width)` 로 올바른 부호로 복원하는지 확인.
- isBlockingFocusAcquisitionForKeyboardHide에서 focusAcquisitionShieldSegmentID 조건을 제외하여 hide intent를 정상적으로 소화하는지 검증.
- `dismissActiveSubtitleEditor()` 호출 시 timelineNavigationFocusFrame 및 timelineSelectionFocusToken의 stale focus 누수를 nil 대입으로 완벽히 청소하는지 확인.
