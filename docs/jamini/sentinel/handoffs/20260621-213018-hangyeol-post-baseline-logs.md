DEX_REVIEW_READY
역할: 한결
범위: post-baseline iPad edit-mode logs and IMG_9990 review
읽은 파일:
- [TouchWidgetPopupViews.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TouchWidgetPopupViews.swift)
- [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)
- [EditorTextInputNavigationController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift)
- [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)
- [IMG_9990.PNG](file:///Users/u_mo_c/Downloads/IMG_9990.PNG)
- [20260621-213018-ipad-edit-mode-post-baseline-input.jsonl](file:///Users/u_mo_c/Documents/taption/ios/Reports/Automation/20260621-213018-ipad-edit-mode-post-baseline-input.jsonl)

결론:
- 최신 iPad 실기기 로그와 스크린샷(`IMG_9990.PNG`)을 바탕으로 1) 화면 이탈 시 키보드 닫힘 오판정, 2) 덮어쓰기/병합 팝업 계층 및 외부 터치 취소 결여, 3) 자막 경계 재생 시 버벅임(hitch) 현상의 원인을 정밀 분석함.
- 세 가지 주요 문제에 대한 근본 원인(Cause), 최소 패치 솔기(Patch Point) 및 검증 방안(Test/Log Proof)을 정의하고 Concise Plan을 도출함. (Review-only이므로 코드 수정은 생략함)

findings:

### 1. 화면 이탈 시 키보드 닫힘 문제 (Keyboard Hide after Row goes Offscreen)
- **근본 원인 (Cause)**:
  - SwiftUI List/ScrollView 가 스크롤되며 현재 편집 중인 row가 화면 밖(offscreen)으로 나갈 때, 뷰의 `onDisappear`가 작동하여 `unregisterDismantledTextView` 또는 `unregister`가 호출됨.
  - 이때 후속 포커스 획득 대상(transfer target)이 뷰 계층 상에 아직 완전히 로드되지 않은 지연 상태이므로 `text_view_dismantled_unregistered` 분기를 타고 키보드가 해제(dismiss)됨.
  - 특히 좌우 이동 단축키(`<<`, `>>`)나 제스처 시 스크롤 애니메이션 레이턴시 때문에 이 오판정이 심화됨.
- **최소 패치 솔기 (Patch Point)**:
  - `EditorTextInputNavigationController.swift` (`unregister` / `unregisterDismantledTextView`):
    - 좌우 이동 네비게이션이 가동 중이거나(`isKeyboardNavigationInteractionActive` 가 참), 최근 키보드 유지 지연 시간 이내일 때는 unregister 시점에 무조건 `activateKeyboardRetention()`을 걸어 키보드 해제를 억제함.
  - `EditorCanvasView+Actions.swift` (좌우 이동 버튼 액션):
    - 좌우 네비게이션 시점에 **뷰포트 강제 최신화(viewport sync recenter/scroll follow)를 동기적으로 강제 수행(refresh)**하여 새로 갱신될 row의 가시화를 즉시 확보함.
- **검증 방안 (Test/Log Proof)**:
  - 로그 상 `phase = text_view_dismantled_preserved` 가 연속적으로 잡히고 `unregister_cleared` 분기가 타지 않는지 확인.
  - `KeyboardNavigationOverlayPolicyTests` 에 Row 이탈 시 키보드가 유지되는지 검증하는 단위 테스트 추가.

### 2. 덮어쓰기/병합 팝업 레이아웃 및 탭 취소 문제 (Overwrite/Merge Popup Placement & Outside-Tap)
- **근본 원인 (Cause)**:
  - `TouchWidgetEditPopupLayer`가 `TimelineLandscapeEditingFrameControls` 및 `VideoTimelinePanels` 등 타임라인 패널 하위 뷰 내부에 직접 삽입되어 있어 팝업 렌더링 영역이 타임라인 내부로 국한됨.
  - 이로 인해 하단 가상 키보드가 팝업을 덮어 가리거나, 반투명 배경의 `onTapGesture` 영역이 타임라인 내부로 갇혀서 팝업 외부(비디오 영역 등) 탭 시 취소(outside-tap cancel)가 작동하지 않음.
- **최소 패치 솔기 (Patch Point)**:
  - 타임라인 개별 하위 패널 뷰 내부에서 `TouchWidgetEditPopupLayer` 호출을 완전히 제거함.
  - 최상위 화면 계층인 `EditorCanvasView.swift` 또는 `ContentView.swift` 의 **루트 ZStack overlay** 레벨로 팝업 레이어를 승격하여 배치함.
  - 팝업이 키보드 및 다른 모든 타임라인 뷰 위에 위치하도록 보장하여 outside-tap 반투명 배경 레이어가 전체 화면을 덮어 취소 제스처를 정상 수신하도록 함.
- **검증 방안 (Test/Log Proof)**:
  - `panel.touch_widget_popup` 탭 시 전체 화면 오버레이 영역을 통해 `onCancel`이 동기적으로 실행되고 `phase = popups_dismissed` 로그가 확인되는지 검증.

### 3. 자막 경계 재생 시 버벅임 문제 (Playback Hitch at Subtitle Boundaries)
- **근본 원인 (Cause)**:
  - 비디오 재생 중(`is_playing == true`) 플레이헤드가 자막 경계를 지날 때 `selectedSubtitleID`가 변경됨.
  - 이때 `EditorCanvasView.swift` 의 `selectedSubtitleID` 옵저버(didSet)에 의해 매번 편집 세션 teardown 및 텍스트 뷰 unregister-register와 `becomeFirstResponder`/`resignFirstResponder` 호출이 메인 스레드 상에서 비동기적으로 실행됨.
  - 이 UIKit 포커스 이전 연산 비용이 메인 스레드를 블로킹하여 오디오/비디오 렌더링 루프에 드랍(hitch)을 유발함.
- **최소 패치 솔기 (Patch Point)**:
  - 재생 중(`is_playing == true`)일 때는 자막 경계를 통과하더라도 텍스트 포커스 이동 및 편집 세션 teardown을 일시적으로 차단(suppress)해야 함.
  - `EditorCanvasView.swift` 의 `selectedSubtitleID` didSet 내에서, 재생 중일 때는 `editorMode` 의 포커스 이동을 전적으로 스킵하고, 단지 일반 재생 동기화(normal playback sync)를 위해 selected ID의 뷰 상의 하이라이트(selectedSubtitleID)만 갱신함.
  - 사용자가 일시정지(pause)를 클릭하는 순간에 비로소 멈춘 위치의 자막 에디터로 텍스트 포커스를 획득하도록 지연 동기화 처리.
- **검증 방안 (Test/Log Proof)**:
  - 재생 중 경계를 지날 때 `input_text_navigation_lifecycle` 이벤트가 억제(`phase = focus_transfer_suppressed_during_playback`)되고, 단지 `playback_active_subtitle_synced` 일반 동기화 로그만 남는지 확인.
  - `ContentViewModelTests+Edit` 에 재생 중 selectedSubtitleID 변경 시 text view unregister가 차단되는지 검증하는 단위 테스트 추가.
