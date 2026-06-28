DEX_REVIEW_READY
역할: 유진
범위: portrait lock keyboard bounce and landscape edit bounce audit (EditorCanvasView+Keyboard.swift, EditorCanvasView+Widgets.swift, EditorCanvasView+SubtitleSegmentEditMode.swift, VideoPlayerPanelView.swift, TrackpadSpecialTouchAreaView.swift, KeyboardNavigationOverlayPolicy.swift, EditorWidgetLayoutTests.swift, KeyboardNavigationOverlayPolicyTests.swift)
읽은 파일:
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
- [EditorCanvasView+Widgets.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Widgets.swift)
- [EditorCanvasView+SubtitleSegmentEditMode.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+SubtitleSegmentEditMode.swift)
- [VideoPlayerPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoPlayerPanelView.swift)
- [TrackpadSpecialTouchAreaView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TrackpadSpecialTouchAreaView.swift)
- [KeyboardNavigationOverlayPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift)
- [EditorWidgetLayoutTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/EditorWidgetLayoutTests.swift)
- [KeyboardNavigationOverlayPolicyTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/KeyboardNavigationOverlayPolicyTests.swift)

결론:
세로모드 LOCK ON 편집 중 자막 드래그/이동 시 키보드가 비정상적으로 내려갔다 올라오는(Bounce) 원인이 비동기 `blur` 이벤트 처리 시의 `editorMode` 상태 검증 불일치 및 드래그 제스처 진입 시 무조건 `.normal` 모드로 전이시키는 코드 경로에 있음을 발견했습니다. 또한 가로모드(Landscape) 편집 진입 시의 화면 튕김 현상은 키보드 오버레이 스케일링 공식과 개별 패널의 리프팅(y-offset 조정) 계산이 충돌하며 발생하는 프레임 레이스 컨디션임을 식별했습니다.

findings:
### 1. 세로모드 LOCK ON 상태에서 키보드 Bounce 발생 경로
- **경로 1 (<< >> 이동 시 비동기 Blur 레이스)**:
  - `moveToPreviousSegment()` / `moveToNextSegment()` (line 153) 호출 시 `beginSubtitleTextEditingCommon`이 실행되어 `editorMode`가 새로운 segmentID로 즉시 변경됩니다.
  - 직후 기존 텍스트 필드의 포커스가 풀리면서 비동기적으로 `handleTextFocusChanged(focused: false)` (line 268)가 트리거됩니다.
  - 이때 `isEditingTextInputMode(mode, segmentID: segmentID)` (line 324) 함수는 **현재 변경 완료된 `editorMode` (신규 ID)**와 **스탈(stale)한 포커스 해제 이벤트의 ID (이전 ID)**를 비교하므로 `false`를 반환합니다.
  - 이로 인해 `keepsKeyboardLockedDuringTextEditing` 검증 분기(line 290)를 우회하게 되어 `preserveKeyboardForLockedEditingIfNeeded()`가 호출되지 않고 iOS 시스템 키보드가 일시적으로 내려갔다 올라오는 visual bounce가 유발됩니다.
- **경로 2 (드래그 진입 시 강제 모드 해제)**:
  - 타임라인 드래그나 세그먼트 터치 시 `touchSelectTimelineSubtitleSegment` (line 58) 등이 호출되어 `prepareForTimelineSubtitleSelection()` (line 45) 내에서 `editorMode = .normal`로 즉시 강제 전이됩니다.
  - 이 상태 업데이트로 인해 `keepsKeyboardLockedDuringTextEditing`가 즉각 `false`로 격하되며, 키보드 높이 감지 루프가 키보드를 완전히 숨기도록 작동합니다.

### 2. 가로모드(Landscape) 편집 진입 시 튕김/레이아웃 Bounce 발생 경로
- **원인 (압축 레이아웃과 개별 리프팅의 충돌)**:
  - 가로모드에서 키보드가 나타나면 `EditorWidgetLayoutBuilder.keyboardEditingFrames(...)`에 의해 전체 뷰 프레임(`specs`)이 압축 재계산됩니다.
  - 동시에 `EditorCanvasView+SubtitleSegmentEditMode.swift` 의 `subtitleSegmentsWidgetFrame` (line 101) 내부에서 `KeyboardNavigationOverlayPolicy.subtitleSegmentsKeyboardLiftedFrame`을 개별 호출하여 세그먼트 뷰의 y-offset을 `keyboardTopY - focusedHeight`로 한 번 더 올립니다.
  - 이 비동기 키보드 노티피케이션(`willShow` -> `didShow`) 수신 과정에서 **1) 전체 캔버스 압축**과 **2) 특정 위젯 개별 리프트**가 순차적/비동기적으로 엇갈려 레이아웃 프레임이 여러 번 튀면서 튕김(bounce) 현상이 발생합니다.

### 3. 검증용 Test Cases 설계 후보
- **Transfer Target ID 보존 검증**:
  - `moveToPreviousSegment` 시나리오를 모사하여, `editorMode`가 업데이트된 후 비동기로 이전 텍스트 필드의 blur가 도착하더라도 `keepsKeyboardLockedDuringTextEditing`가 여전히 활성으로 판정되어 `preserveKeyboard` 호출이 스킵되지 않는지 단언 검증하는 테스트.
- **가로모드 키보드 프레임 안정성 검증**:
  - 가로모드 상태에서 `keyboardHeight > 80` 환경으로 `subtitleSegmentsKeyboardLiftedFrame` 호출 시의 리턴 프레임이 전체 `keyboardEditingFrames` 내의 오프셋 범위를 넘어서 충돌하지 않는지 단언하는 테스트.

defer:
- 해당 키보드 유지 정책 및 가로모드 프레임 계산 방식의 구체적인 버그 픽스 코딩은 덱스(Codex)의 지시에 따라 본 세션의 범위 밖으로 유보(Defer)합니다.

덱스 확인 포인트:
1. `handleTextFocusChanged`에서 blur를 검사할 때, `pendingSubtitleEditorTransferTargetID` 및 `activeTextEditingTransferTargetID`를 조합하여 이전 포커스 해제 이벤트가 신규 포커스 획득으로 이어지는 전이 기간(transition gap) 동안은 락 해제를 원천 유예하는 구조적 패치 적용 여부.
2. 가로모드 편집 시 `subtitleSegments` 위젯에 대해 이중 리프팅 연산을 스킵하고, 순수하게 `keyboardEditingFrames` 압축 프레임만을 따르도록 단일 통합하는 방안의 타당성 검토.
