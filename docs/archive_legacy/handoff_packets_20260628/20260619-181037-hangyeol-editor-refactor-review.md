DEX_REVIEW_READY
역할: 한결 (Architecture & State Ownership Specialist)
범위: current dirty editor refactor set

결론:
  1. accept now 중 과도한 항목: EditorUIMode 내에 상세한 키보드 해제 감지 정책(shouldUseLandscapeNormalAfterKeyboardDismissal)이 직접 구현되어, 레이아웃 표현 모델이 컨트롤러 단의 비즈니스 로직과 과도하게 밀결합되었습니다.
  2. accept with edits 중 빠진 리스크: VideoPlayerPanelView.swift 내부와 EditorCanvasView+LandscapeEditingFrames.swift 양쪽에서 동일한 landscapeEditing 모드 시점에 각각 다른 리사이저 핸들을 그리며 뷰-모델 상태 불일치(activeEditorLayoutPreference vs activeLandscapeEditingVideoStartX)와 UI/제스처 충돌 버그를 유발합니다. 또한 키보드 해제 알림 시 포커스 딜레이 레이스 컨디션으로 인해 편집 모드가 억류(stuck)될 리스크가 존재합니다.
  3. release-critical closeout 전 defer가 맞는 항목: standard SwiftUI Button을 완전히 걷어내고 DragGesture(minimumDistance: 0)으로 버튼 입력을 가로채는 방식은 접근성 규격 파괴 및 터치 캔슬 간섭 등의 위험이 극도로 높아 보류(Defer) 또는 일반 포커스 보존 버튼으로의 리팩토링이 필요합니다.
  4. 다음 실제 실행 순서에서 owner가 먼저 건드리면 안 되는 파일/분기: VideoTimelinePanels.swift 내부에 남아 있는 중복 정적 헬퍼(usesLandscapeEditingControlColumn) 및 EditorWidgetLayoutBuilder.specs()의 전역 수정 분기는 건드리지 않아야 합니다.

findings:

  [H1] EditorUIMode 레이아웃 모델과 키보드 제어 정책의 과도한 밀결합 (HIGH):
    - `EditorUIMode.swift` 내에 `shouldUseLandscapeNormalAfterKeyboardDismissal` 메소드가 10개의 파라미터를 인풋으로 취하여 키보드 소멸 후 레이아웃 복귀 여부를 직접 판정하고 있습니다.
    - `EditorUIMode`는 화면 배치를 나타내는 순수 레이아웃 단위 구조체/enum이어야 함에도, 상세한 텍스트 입력 등록 여부(`hasActiveTextInputRegistration`), 키보드 홀딩 정책(`isKeyboardRetentionActive`) 등 컨트롤러 레이어의 상세 흐름 분기를 다수 의존하고 있습니다. 이 로직은 `EditorCanvasView+Mode.swift` 또는 `KeyboardNavigationOverlayPolicy` 등 상위 정책 결정 파일로 이관하고, `EditorUIMode`는 순수 전이 기능만 지녀야 합니다.

  [H2] 비디오 플레이어 리사이즈 핸들 이중화 및 상태 정합성 위반 (HIGH):
    - **상태 위반**: `EditorCanvasView+LandscapeEditingFrames`에 선언된 코너 핸들은 `activeLandscapeEditingVideoStartX`를 변경하여 `EditorFrameLayout`을 재계산합니다. 반면 `VideoPlayerPanelView` 내부의 핸들은 `activeEditorLayoutPreference`를 업데이트하여 `EditorPadLandscapeLayout`을 변경합니다.
    - **충돌 및 버그**: `landscapeEditing` 모드로 진입하면 두 핸들이 화면의 동일 위치(비디오 플레이어 좌하단)에 동시에 겹쳐서 렌더링(colliding/overlapping)되며, 후자 조작 시 편집 화면에서는 아무 반응도 일어나지 않는 먹통(Inert) 상태가 됩니다.
    - **해결책**: `VideoPlayerPanelView` 내부의 `landscapeEditing` 리사이즈 핸들 렌더링 오버레이 블록을 통째로 삭제하고, `EditorCanvasView` 단의 단일 코너 핸들로 수렴시켜야 합니다.

  [H3] 키보드 해제 감지 레이스 컨디션 및 Stuck 상태 리스크 (MEDIUM):
    - `KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide` 함수는 `isSubtitleEditorTextFocused || isTimelineSubtitleTextFocused`가 참일 경우 무조건 `false`를 리턴합니다.
    - 만약 UIKit의 포커스 소실 비동기 알림보다 키보드 축소 알림(`keyboardWillHide`)이 미세하게 먼저 들어올 경우, 포커스 상태가 아직 해제되지 않아 `dismissActiveSubtitleEditor()` 호출을 건너뛰게 됩니다. 이로 인해 키보드가 닫혔음에도 뷰 레이아웃은 여전히 편집 모드 구조를 유지하며 UI가 영구적으로 찌그러진(stuck/freeze) 상태에 머물 위험이 있습니다.

  [H4] Button 제스처 가로채기(DragGesture minimumDistance: 0) 보류 권고 (HIGH):
    - `SpecialTouchAreaKeyboardPreservingButton`에서 standard SwiftUI Button을 지우고 `DragGesture(minimumDistance: 0)`을 직접 걸어 탭을 검출하도록 수정한 것은 위험성이 큽니다.
    - 이 방식은 (1) 상위 스크롤 뷰나 타임라인 스크러빙 영역에서 터치 간섭(touch stealing) 오동작을 일으킬 확률이 매우 높고, (2) SwiftUI Accessibility API가 standard Button으로 인지하지 못해 접근성 레이블과 동작이 미작동할 수 있으며, (3) 일반적인 프레스 상태 하이라이트가 누락됩니다.
    - 키보드를 잃지 않기 위해 이렇듯 저수준 제스처를 조작하는 대신, UIKit의 터치 가로채기 방지 오버레이나 standard 버튼의 포커스 속성을 올바르게 보존하도록 리팩토링하기 전까지 이 변경은 **보류(Defer)**되어야 합니다.

  [H5] VideoTimelinePanels.swift 내 중복 Dead Code 방치 (LOW):
    - `VideoTimelinePanels+ModePresentation.swift`로 control column 유효성 판정 등을 위임하였으나, `VideoTimelinePanels.swift`의 1085라인 부근에 `usesLandscapeEditingControlColumn` 메소드가 그대로 남아 중복 선언되어 있습니다. 이 메소드는 현재 호출처가 없는 **Dead Code**이므로, 실행 전 안전한 제거가 필요합니다.

DEX_VERDICT: accept with edits (비디오 플레이어 중복 핸들 제거 및 DragGesture 우회 보류 필요)
