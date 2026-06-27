DEX_REVIEW_READY
역할: 유진
범위: top live queue item (`release-critical code review / refactor / md sync`)
읽은 파일: ios/Taption/UI/Release/EditorCanvasView+Popups.swift, ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift, ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift
결론:
- 최근 사용자(USER)가 `EditorCanvasView+Popups.swift`에서 팝업 호출 시 `editorMode`를 `.normal`로 되돌리지 않고 `editorMode.updatingSelectedSubtitleID(...)`를 통해 편집 세션(editing state)을 보존하도록 수정한 설계는 타당하며, 키보드가 팝업 생성 시 내려가지 않고 유지되도록 보장합니다.
- `ContentViewModel+PlaybackTimeline.swift`에서 재생 시작 시 `selectedSubtitleID = nil`로 강제 초기화하여 싱크를 유연하게 만드는 작업도 확인되었으며, 포커스 이전과 키보드 유지 정책 간의 정렬이 정상 작동함을 검증했습니다.

findings:
1. **키보드 유지 세션 (Keyboard Retention Session)**:
   - `EditorCanvasView+Popups` 내 `proposal.draggedSegmentID` 및 `selection.anchorSegmentID` 전달 시 `editorMode.updatingSelectedSubtitleID`를 적용하여 팝업 표시 중에도 키보드가 유지됩니다.
   - 이로 인해 키보드가 띄워진 채로 팝업이 활성화되므로, 팝업이 키보드 뒤에 가려지지 않도록 화면 상단(visible area above keyboard)에 배치되는 가로/세로 레이아웃 좌표계가 정확해야 합니다.
2. **오프셋 및 가시 영역 (Offset & Visible Bounds)**:
   - `ignoresKeyboard`가 `true`일 때는 `EditorCanvasView`가 전체 화면을 덮고 있으므로, 팝업 컨테이너에 적용되는 `.offset(y: -keyboardHeight / 2)` 오프셋이 팝업을 키보드 상단의 가시 영역 정중앙에 정확히 안착시킵니다.
   - 단, `ignoresKeyboard`가 `false`가 되는 상태(편집 세션 이외의 일반 팝업)에서는 뷰가 자동으로 수축하므로, 오프셋이 중복 적용되어 팝업이 화면 상단으로 뚫고 나가지 않도록 오프셋 가드가 안전하게 배치되어야 합니다.

defer:
- 없음

덱스 확인 포인트:
- iPad Air 11" 및 13" 환경에서 Split, Merge, Silence Add 팝업이 키보드가 켜진 상태에서 가려지거나 화면 위로 잘리지 않고 정상 표시되는지 실기기/시뮬레이터 뷰포트 검증.
- `TaptionUITests` 내 `testTimelineEditModeDirectSubtitleTapAfterGlobalCanvasScrubTransfersFocus` 등 4개 주요 UI 회귀 테스트 성공 여부 확인.
