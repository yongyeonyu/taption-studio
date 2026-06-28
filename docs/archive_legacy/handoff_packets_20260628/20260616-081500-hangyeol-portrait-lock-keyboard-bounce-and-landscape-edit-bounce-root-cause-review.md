DEX_REVIEW_READY
역할: 한결
범위: portrait lock keyboard bounce + landscape edit bounce root-cause review
읽은 파일:
- `ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift`
- `ios/Taption/UX/Release/EditorTextInputNavigationController.swift`
- `ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift`
- `ios/Taption/UI/Release/VideoTimelinePanels.swift`
- `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
- `ios/Taption/UI/Release/EditorCanvasView+Widgets.swift`
- `docs/planning_queue/lesson_n_learned.md`

결론:
세로모드 LOCK ON(키보드 락 온) 상태에서 드래그 또는 << >> 이동 시 키보드가 바운싱(Resign 후 refocus)되는 원인과, 가로모드(Landscape) 편집 진입 시 화면이 튕기는(Layout Bounce) 원인을 상태전이 및 First Responder 생명주기 관점에서 진단하여 최소 패치 위치를 도출했습니다.

findings:

### 1. [세로모드] 드래그 / << >> 이동 시 키보드 바운싱 (Keyboard Bounce)
- **비동기 Blur 레이스 컨디션 (<< >> 이동 시)**:
  - 사용자가 `<<` 또는 `>>` 플로팅 내비게이션을 탭하면, `beginSubtitleTextEditingCommon`이 즉각 신규 세그먼트 ID(신규 ID)로 `editorMode`를 변경하고 focus transfer를 기동합니다.
  - 그 직후, 이전 세그먼트의 UITextView가 resignFirstResponder를 획득하면서 비동기적으로 Blur 노티피케이션이 `handleTextFocusChanged(segmentID: 이전 ID, focused: false, ...)`로 전달됩니다.
  - 이 메서드 내부에서 `keepsKeyboardLockedDuringTextEditing` 방어막을 태우기 위해 `isEditingTextInputMode(mode, segmentID: 이전 ID)`를 검사하지만, `editorMode`가 이미 신규 ID로 변경되어 있어 `false`를 반환합니다.
  - 결과적으로 방어막을 타지 못하고 `.normal` 분기로 빠져 `textInputNavigationController.cancelPendingSubtitleEditorTransfer()`가 기동하며 키보드 유지를 비활성화하고 resign을 호출하게 되어 키보드가 내려가다, 새 텍스트 필드의 포커스가 활성화되며 다시 올라오는 바운싱이 일어납니다.
  - **최소 패치 위치**:
    - `EditorCanvasView+Keyboard.swift` 내 `handleTextFocusChanged`에서 blur된 `segmentID`가 `pendingSubtitleEditorTransferTargetID`이거나 `isFastNavigationFocusTarget`에 걸려있는 등 전이 진행 중인 타겟 상태인 경우, stale blur로 간주하여 editorMode가 normal로 붕괴되거나 transfer가 취소되지 않도록 가드를 보강해야 합니다.
- **제스처 Resign Shield 누락 (자막 트랙 드래그 시)**:
  - 타임라인에서 자막 경계 화살표나 다이아몬드 핸들을 드래그할 때, `SubtitleFrameTrackView` 내의 드래그 및 탭 제스처 시작 시점에 키보드를 억제/유지하기 위한 `callbacks.onKeyboardNavigationTouchBegan()` / `onKeyboardNavigationTouchEnded()` 처리가 연동되지 않았습니다.
  - **최소 패치 위치**:
    - `SubtitleFrameTrackView.swift` 내부의 `DiamondHandleView` 및 `SubtitleBoundaryArrowHandleView`의 `onBeginDrag` / `onDragEnded` 체인에 `onKeyboardNavigationTouchBegan` 및 `onKeyboardNavigationTouchEnded`를 대칭적으로 삽입해 드래그 제스처 중 focus 유실을 방지합니다.

### 2. [가로모드] 편집 진입 시 화면 튕김 (Layout Bounce)
- **압축 프레임 계산과 리프팅 오프셋 간의 상충**:
  - 가로모드 키보드 팝업 시, `EditorWidgetLayoutBuilder`는 `containerHeight - keyboardHeight`로 가용한 높이(`availableHeight`)를 극적으로 깎아 상하 패널의 height를 압축 재분배합니다.
  - 동시에 `EditorCanvasView+Widgets.swift`의 `keyboardLiftedWidgetSpecs`에서는 `subtitleSegmentsKeyboardLiftedFrame`을 호출해 세그먼트 패널의 Y축 origin 좌표를 강제로 올리는(Lift) Offset 보정 계산을 이중으로 진행합니다.
  - 가로모드처럼 세로 영역이 협소한 뷰포트에서 이 두 계산(전체 Height 압축 vs 개별 Y Origin 리프팅)이 WillShow/DidShow 비동기 노티피케이션 전환 단계에서 엇박자로 갱신되며 화면이 널뛰는 레이아웃 튕김이 일어납니다.
  - **최소 패치 위치**:
    - `EditorWidgetLayoutBuilder` 내에서 키보드가 존재하는 레이아웃 Specs 계산 시, 개별 뷰가 사후 오프셋을 보정하도록 두지 않고 `EditorWidgetLayoutBuilder.keyboardEditingFrames` 안에서 세그먼트 패널의 최종 Y좌표와 Height를 절대 좌표로 일괄 결정하여 Specs를 한 번에 전달하도록 계산 경로를 통합해야 합니다.

### 3. Release / Common / Beta 경계 흐림 (Gating Risk)
- `AV1HEVCTranscodingService.swift` (Release 계층)가 `AVAssetExportSessionFeasibility.swift` (Beta/Export 계층)에 직접 의존하여 `makeExportComposition` 등의 로직을 사용하고 있습니다. 릴리즈 빌드 단계에서 Beta 모듈 배제 시 컴파일 브레이킹 리스크가 있으므로, 이 Composition helper 로직은 Common 혹은 Release 계층으로 이관되어야 합니다.

defer:
실제 코드 픽스는 이번 턴에서 진행하지 않으며, 향후 패치 적용 순서에 따라 덱스(Codex) 주도로 적용합니다.

덱스 확인 포인트:
- `handleTextFocusChanged` 내 blur 수신 시, pending transfer 타겟 세그먼트에 대한 stale blur 무시 분기가 `textInputNavigationController` 상태와 정확하게 매핑되는지 점검.
- `EditorWidgetLayoutBuilder`에서 리프팅 계산을 단일 절대 좌표 계산으로 통합 시, 패널 오버레이 뷰들의 geometry metrics가 꼬이지 않는지 검증.
