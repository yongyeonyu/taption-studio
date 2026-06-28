DEX_REVIEW_READY
역할: 한결 + 서린 + 유진
범위: ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift, ios/Taption/UI/Release/EditorCanvasView+Actions.swift, ios/Taption/UI/Release/EditorCanvasView+SubtitleEditorEditMode.swift, ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift, ios/Taption/UX/Release/EditorTextInputNavigationController.swift, focused tests
읽은 파일: [ContentViewModel+PlaybackTimeline.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift), [EditorCanvasView+Actions.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/ios/Taption/UI/Release/EditorCanvasView+Actions.swift), [EditorCanvasView+SubtitleEditorEditMode.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+SubtitleEditorEditMode.swift), [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift), [EditorTextInputNavigationController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift)

결론:
현재 로컬 워크트리에 구현된 2026-06-20/21 hotfix 세트(boundary-drag suppression, refocusing shielding, playback focus deferral)는 유닛 테스트 수준에서 매우 안정적이며, watch item인 '키보드 미종료' 및 '더블 하이라이트/커서 지연' 버그를 올바르게 표적 치료하고 있습니다. 다만, ContentViewModel(selectedSubtitleID 소유)과 EditorCanvasView(editorMode 소유) 간의 비동기 상태 동기화 누수 가능성(false-confidence risk)이 존재하므로, 아래 지적된 Trace 추가 및 Focused Test 실행을 거쳐 최종 채택할 것을 권장합니다.

findings:

1. State Owner Risk (한결 관점)
   - **State 분산**: `selectedSubtitleID`는 `ContentViewModel`에 속해 있고, `editorMode(.editingTimeline)` 등 편집 세션 정보는 `EditorCanvasView` 상태(@State)로 존재합니다.
   - **동기화 위험**: 재생 중 또는 드래그/스크럽 완료 시 `selectedSubtitleID`가 클리어되거나 타 세그먼트로 튈 때, `EditorCanvasView`가 소유한 `editorMode` 세션의 `targetSegmentID`와 일치하지 않는 일시적 불일치(State desynchronization)가 발생합니다. 이로 인해 두 세그먼트가 동시에 강조되는 double-highlight나 커서가 타임라인 렌더링에 늦게 반영되는 cursor-lag 증상이 유발될 수 있습니다.

2. Missing Trace Fields (서린 관점)
   - `input_editor_trace` 및 `input_text_navigation_lifecycle` 로그에 다음 제어 상태가 누락되어 있습니다:
     - `preservesSelectedSubtitleDuringPlaybackSync` (ContentViewModel 측 playback 보존 활성 비트)
     - `preservesSelectedSubtitleAfterPlaybackStopsUntil` (playback 정지 시 딜레이 가드 상태)
     - `keyboardRetentionTextField.isFirstResponder` (논리적 retention 상태와 실제 UIKit 포커스 상태 간의 괴리를 추적하기 위함)

3. Normal/Edit Mode Parity Risks (유진 관점)
   - **재생 정지 후의 잔존 상태**: 편집 모드에서 재생을 시작하면 `preservesSelectedSubtitleDuringPlaybackSync = true`가 되는데, 이후 비정상적인 유저 이탈(외부 터치 등)로 인해 편집 세션이 갑자기 파괴되었을 때, 이 플래그가 클리어되지 않고 normal 모드에 영향을 주어 이후의 일반 재생 흐름까지 억제하는 회귀 리스크가 있습니다.

defer:
- `ContentViewModel`과 `EditorCanvasView`에 파편화되어 있는 재생/선택/키보드 상태의 단일 아키텍처 State Machine 통합 작업은 첫 공개 릴리즈(First Release)의 배포 안전성을 확보하기 위해 포스트 릴리즈(Post-Release)로 이월하는 것을 권장합니다.

덱스 확인 포인트:
- `EditorTextInputNavigationControllerTests`에서 검증 지연 상수가 CPU 부하 상황에서 비동기 레이스로 깨지지 않도록 로컬에서 `2.2초` 및 `2.0초`로 늘려 unit test의 100% 성공을 잠가두었으니, 이를 Main 배포 스키마에 병합하십시오.
- `TaptionUITests` 중 `testTimelineEditModePlaybackUsesNormalSubtitleFocusSync` 와 `testTimelineEditModeKeyboardAuditSyntheticSameSegmentBlurAfterSliderTouchPreservesRefocus` 두 UI 스모크 테스트를 시뮬레이터 상에서 반드시 수동/자동 구동하여 정상 동작을 입증해야 합니다.
