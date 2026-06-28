# Static Review Report: Keyboard Explicit Hide & Timeline Chrome Policy Review

DEX_REVIEW_READY
역할: 서린
범위: keyboard explicit hide + timeline chrome active policy
읽은 파일:
- /Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift
- /Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+SubtitleEditorEditMode.swift
- /Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+SubtitleSegmentEditMode.swift
- /Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Actions.swift
- /Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift
- /Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift
- /Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift
- /Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift
- /Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineSubtitleSegmentVisuals.swift
- /Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift
- /Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift
- /Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineBlockView.swift
- /Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift
- /Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportGestureModifier.swift
- /Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift
- /Users/u_mo_c/Documents/taption/ios/Taption/UX/Common/PlayheadVisualState.swift
- /Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests.swift
- /Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+Edit.swift
- /Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/EditorModeTests.swift
- /Users/u_mo_c/Documents/taption/implementation_plan.md

결론:
- double-highlight 방지 정책인 `visibleActiveSubtitleID` 로직은 isPlaying + editingTimelineSubtitleID 분기를 타며 재생 중 playhead 세그먼트의 액티브 스타일을 null로 반환해 중복 하이라이트를 깨끗이 해결합니다.
- 그러나 재생 정지(pause) 시 `preservesSelectedSubtitleDuringPlaybackSync = false` 초기화와 AVPlayer의 마지막 잔여 프레임 콜백(racy sync update)이 겹쳐, `selectedSubtitleID`가 playhead 위치로 튀고(jump) 에디터 세션이 강제 이전/종료되는 심각한 논리적 격차(Regression)가 존재합니다. unit test는 isPlaying=true 상태만 mock하여 이를 통과시키는 false confidence 상태입니다.

findings:
1. Keyboard Dismiss & Resignation Flow:
   - `dismissActiveSubtitleEditor(clearSelection:)`은 텍스트 네비게이션 컨트롤러를 클리어하고 `editorMode = .normal`로 상태를 옮기며 `resignFirstResponder`를 전역 호출합니다.
   - timeline viewport drag/pinch 제스처(`TimelineViewportGestureModifier`)는 `handleTimelineUserNavigationStarted`를 호출해 재생을 정지하나, 키보드를 명시적으로 내리지 않고 기존 텍스트 입력 focus는 유지합니다.
   - `TimelineTrackpadGesturePolicy.shouldConsumeTouchForEditingDismiss`가 `false`를 리턴해 트랙패드나 비디오 위젯 터치만으로는 편집창이 닫히지 않습니다.
2. Edit-mode Playback Double Highlight Fix:
   - 재생 중일 때 (`isPlaying`=true) + 에디터 편집창이 열려 있을 때 (`editingSubtitleID`!=nil), `visibleActiveSubtitleID`가 `nil`을 반환하여 playhead 밑의 active highlight를 제거하고, 사용자가 현재 편집하고 있는 selectedSubtitle/editingSubtitle의 하이라이트만 타임라인 및 캔버스에 그립니다.
3. False-Confidence & Logic Gaps:
   - **재생 정지 시 포커스 튐 버그(Pause focus jump)**: `setPlaybackActive(false)` 호출 직후 `preservesSelectedSubtitleDuringPlaybackSync = false`가 적용되고, 그 직후 도착하는 playhead frame sync event에 의해 `selectedSubtitleID`가 편집 중인 세그먼트(A)가 아닌 playhead가 멈춘 세그먼트(B)로 덮어쓰여집니다. `EditorCanvasView.swift`는 `.onChange(of: selectedSubtitleID)`에서 이를 포커스 이동으로 간주하고 편집 세션을 옮깁니다.
   - **테스트 커버리지 왜곡**: `playbackSyncPreservesEditedSelectionWhileActiveSubtitleMoves`는 `isPlaying = true`와 `preservesSelectedSubtitleDuringPlaybackSync = true`를 하드코딩 주입하여 검증하므로, 실제 정지(pause) 시점의 상태 꼬임(race condition)을 검출할 수 없습니다.
   - **View 영역 검증 부재**: UI/View 영역(`EditorCanvasView+Keyboard.swift` 내 `.onChange` 및 알림 핸들러)은 unit test 범위에 속하지 않아 수동 검증과 smoke test 외에는 검증 게이트가 없습니다.
   - **물리 키보드 데드락**: 트랙패드/비디오 영역 터치로 텍스트 편집이 종료되지 않으므로, 화면에 소프트키 키보드가 없는 iPad 하드웨어 키보드 연결 환경에서 편집 모드 진입 시 명시적인 deselect 터치 영역(blank area)이 아니면 exit 경로를 찾기 어렵습니다.

defer:
- static review/analysis context이므로 직접적인 코드 패치 및 로컬 실기기/시뮬레이터 빌드/런타임 실행은 수행하지 않고 지원/분석에 그쳤습니다.

덱스 확인 포인트:
- `ContentViewModel+Playback.swift` 내 `setPlaybackActive(false)` 또는 `togglePlayback` 시, 바로 `preservesSelectedSubtitleDuringPlaybackSync`를 false로 초기화하지 말고, 에디터 세션 활성화 여부(`editingSubtitleID != nil`)를 함께 체크하여 정지 잔여 프레임 콜백이 편집 대상을 덮어쓰지 않도록 안정화 처리가 필요합니다.
- 물리 키보드 연결 시, 에디터 영역 밖 터치가 입력 해제(resign)를 유발하지 않는 정책이 실제 사용성 상 대안 exit 경로(예: ESC 키, 혹은 타임라인 백그라운드 터치)와 마찰이 없는지 검토해야 합니다.

DEX_REVIEW_READY
