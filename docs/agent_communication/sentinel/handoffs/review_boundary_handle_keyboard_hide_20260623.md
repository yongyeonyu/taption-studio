DEX_REVIEW_READY
역할: 한결
범위: boundary-handle keyboard-hide during Metal UIKit overlay drag
읽은 파일: [TimelineInputOverlayView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineInputOverlayView.swift), [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift), [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
결론: ADOPT WITH MODIFICATIONS (수정 채택 권고)

findings:
- **회귀 원인 분석 (Root Cause)**:
  1. **임시 뷰 상태 오너십 결함 (State Loss)**: 드래그 중인 자막 경계 변경(`startFrame`/`endFrame` 변위)이 모델에 commit되면 상위 데이터 갱신으로 인해 `SubtitleFrameTrackView`가 다시 렌더링됩니다. 이때 로컬 `@State private var inputOverlayBoundaryPreservesKeyboard`가 기본값인 `false`로 리셋되어 드래그 상태 관리의 동기화 균형이 깨집니다.
  2. **UIKit 뷰 라이프사이클 분리 타이밍 결함**: 13인치 기기의 레이아웃 범위 재조정 등으로 인해 ZStack 계층이 무효화될 때, `TimelineInputOverlayView`의 `dismantleUIView` 혹은 `cancelActiveTouch(reason: "removed_from_window")`가 드래그 도중에 강제 호출됩니다. 이로 인해 `.cancelled` preview가 발행되면서 `onKeyboardNavigationTouchEnded()` 콜백이 즉시 실행되어 키보드가 조기에 언락되고 `keyboard_hide` 카운트가 2회 튀게 됩니다.
- **최소 패치 타겟 및 아키텍처 오너십 제안**:
  * **1순위 최소 패치 오너: `SubtitleFrameTrackView` (State Ownership Promotion)**
    - 키보드 보존 플래그(`inputOverlayBoundaryPreservesKeyboard`) 및 드래그 액션 식별 키(`inputOverlayBoundaryDragKey`)를 수시로 재생성/파괴되는 뷰 레벨의 로컬 `@State`가 아닌, 영속성이 유지되는 상위 `ContentViewModel` 혹은 뷰 포트를 호스팅하는 ZStack 외부 컨텍스트 모델 계층으로 이관(Promotion)해야 합니다.
  * **2순위 방어용 타겟 오너: `TimelineInputOverlayView` (Lifecycle Guard)**
    - ZStack 레이아웃 갱신 과정 중 발생하는 `dismantleUIView` 혹은 일시적 분리(`window == nil`) 시점에, 즉각적으로 터치 릴리즈 콜백(`onKeyboardNavigationTouchEnded()`)을 호출하지 않고, 약 80~120ms의 디바운스 딜레이(Debounce/Late release guard)를 두어 타이밍 상의 키보드 Resign 신호 오작동을 차단해야 합니다.

defer:
- **최소 구현 방향 제안 (Smallest Patch Seam)**:
  - `SubtitleFrameTrackView`에서 임시 상태 변수를 모델 Context 수준으로 승격시키는 리팩토링이 가장 안전하며, 불가피한 뷰 언마운트 렉에 대비하여 `EditorTextInputNavigationController`에 transient resign shield(일시적 키보드 해제 방어막)를 150ms 내외로 설정하는 패치를 병행할 것을 권장합니다.

덱스 확인 포인트:
- `SubtitleFrameTrackView` ZStack 재구성 시 `TimelineInputOverlayView`가 파괴되었다가 1프레임 내에 즉시 재설치되는 SwiftUI 2-pass layout 흔적이 로그에 포착되는지 watchdog snapshot으로 대조해야 합니다.
