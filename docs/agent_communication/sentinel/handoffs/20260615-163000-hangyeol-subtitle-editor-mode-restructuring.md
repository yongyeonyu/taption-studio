DEX_REVIEW_READY
역할: 한결 (Subtitle Editor Architect)
범위: subtitle editor mode restructuring (자막편집 모드의 구조적 병목 및 플로팅 컨트롤 딜레이 분석)
읽은 파일:
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
- [EditorCanvasView+SubtitleSegmentEditMode.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+SubtitleSegmentEditMode.swift)
- [FloatingKeyboardNavigationOverlayView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/FloatingKeyboardNavigationOverlayView.swift)
- [KeyboardNavigationOverlayPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift)

결론:
위/아래 플로팅 버튼 연타 시의 딜레이/먹통 및 편집 모드 즉시 종료 현상은 UIKit의 **비동기 포커스 처리 주기(first responder 획득/상실)와 SwiftUI 상태 전이 간의 시간차 및 레이스 컨디션**에 의해 발생합니다. 4방향 다이아몬드 키보드 네비게이션은 매 탭마다 물리 텍스트 뷰의 포커스 이동을 강제하므로 UIKit 비동기 루프를 유발하는 반면, 기존 `<<` / `>>` 버튼은 편집모드 밖에서 플레이헤드와 자막 인덱스 선택 상태만 단순 점프시켰기 때문에 비동기 키보드 렌더링 오버헤드 없이 극도로 안정적이었습니다.

findings:
1. **비동기 UIKit Focus와 State의 충돌 (Race Condition)**
   - 플로팅 버튼 터치 시 `DirectionalKeyboardNavigationButton` 내 `DragGesture`는 터치가 시작되는 즉시 `onTouchBegan()`과 `onActivate()`를 차례로 실행합니다.
   - `onMoveUp`/`onMoveDown` 실행 과정에서 `prepareSubtitleEditorTransfer(to:preserveKeyboard:true)`가 호출되지만, 직전 UITextView의 비동기 `blur` 이벤트(`resignFirstResponder`)가 UIKit 비동기 런루프에 의해 뒤늦게 전달됩니다.
   - 버튼을 연타하면, 새 `UITextView`가 `becomeFirstResponder`를 획득하기 전에 다음 탭에 의해 `pendingSubtitleEditorTransferTargetID` 상태가 다른 segment ID로 덮어씌워지거나 유실됩니다.
   - 결국, 이전 텍스트 뷰의 stale blur가 도착했을 때 `handleTextFocusChanged`는 현재 진행 중인 유효한 transfer가 없다고 판단하여 에디터 모드를 `.normal`로 강제 demote시키고 키보드를 닫아버립니다 (`키보드 hide-only, 편집모드 즉시 종료` 버그의 직접적 원인).

2. **PassThroughWindow 및 Touch Widget Interaction Lockout**
   - 플로팅 컨트롤의 드래그 및 hitTest 처리를 위해 `PassThroughWindow` 브릿지를 띄워 글로벌 캔버스 영역의 터치 이벤트를 우회/Pass-through 시키고 있습니다.
   - 키보드가 내려가거나 포커스 상태가 유실되는 과도기적 시점에 `isTimelineSubtitleTextFocused` 등의 상태 불일치가 일어나면, `TimelineTrackpadGesturePolicy` 및 캔버스 제스처 식별자가 터치 소모(Touch Consume) 상태를 꼬이게 만들어 글로벌 터치가 일시적으로 차단되거나 비활성화됩니다.

3. **기존 `<<` / `>>` 버튼의 안정성 비교**
   - **기존 방식**: 편집모드(`UITextView` first responder 활성화) 내부가 아닌 일반 normal 모드 상단에서 플레이헤드 동기화 및 인덱스 셀렉션만 이동시켰습니다 (`selectAdjacentSubtitleSegment` -> `onSelectSubtitleWithPlayhead`).
   - **안정성 원인**: 매 이동 시마다 텍스트 입력기를 해제(resign)하고 새로 생성(become)하는 무거운 비동기 키보드 이벤트를 수반하지 않았기 때문에 딜레이와 포커스 유실 레이스 컨디션으로부터 자유로웠습니다.

defer:
- 텍스트 입력창이 실제로 focus/blur를 완료하는 UIKit Notification 콜백 수신 시점을 기준으로 한 동기화 구현은 이 분석 세션 범위 외로 둡니다.

덱스 확인 포인트:
- **구조 제안**: 플로팅 버튼 연타 시 포커스 이동을 즉시 UIKit 텍스트 뷰에 밀어넣지 않고, 사용자가 탭을 멈추거나 250ms 가량 debounce된 시점에 최종 타겟 텍스트 필드로 포커스 전이를 한 번만 수행하는 **Debounced Focus Transition** 또는 플레이헤드 인덱스를 먼저 옮기고 편집 필드는 사용자가 최종 확정(더블탭 등)할 때만 띄우는 **State-First, Input-Later** 구조로의 전환을 제안합니다.
- **위험 포인트**: 플로팅 버튼 조작 도중 global canvas 터치를 복구하기 위해 제스처 디스패치 가드(`TimelineTrackpadGesturePolicy.shouldConsumeTouchForEditingDismiss`)의 상태 동기화를 정교화해야 합니다.
