DEX_REVIEW_READY
역할: 유진 (Interaction Clarity Specialist)
범위: subtitle editor floating navigation and timeline drag in edit mode (플로팅 버튼 연타 먹통 및 드래그 입력 차단 분석)
읽은 파일:
- [TimelineTrackpadGesturePolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift)
- [TimelineTrackpadTouchSurface.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift)
- [TimelineTrackpadView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineTrackpadView.swift)
- [TouchWidgetPopupRouting.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/TouchWidgetPopupRouting.swift)
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [WaveformPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/WaveformPanelView.swift)
- [TimelineViewportGestureModifier.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportGestureModifier.swift)

결론:
플로팅 위/아래 네비게이션 버튼 연타 시 먹통이 되는 인터랙션 병목은 UIKit의 **비동기 텍스트 입력창 포커스 전이 시 발생하는 stale blur(Resign) 신호 유입**이 주 원인이며, 이 상태 혼선 도중 에디터 모드가 강제로 `.normal`로 강등되어 튕기는 현상입니다. 한편, 편집 모드 중 자막세그먼트/글로벌 캔버스 드래그 입력이 막히는 현상은 **1) 팝업 상태 차단 가드(allowsTrackpadGestures = false)** 및 **2) 트랙 영역 제스처 자체의 하드코딩 비활성화(allowsPan/allowsPinch = false)** 조건에 의해 명시적으로 통제되고 있습니다.

findings:
1. **플로팅 위/아래 버튼 연타 시 지연 및 먹통 원인**
   - 플로팅 다이아몬드 패드의 버튼을 누르면 `DirectionalKeyboardNavigationButton` 의 즉각적인 제스처 감지에 의해 포커스 이동 요청(`onMoveUp`/`onMoveDown`)이 연속으로 유입됩니다.
   - 이때 UIKit 내부의 텍스트 뷰 포커스 획득/상실(`become/resignFirstResponder`)은 비동기 런루프 상에서 동작하므로, 첫 번째 이동이 완료되어 새로운 first responder가 지정되기 전에 두 번째 이동 탭이 상태값을 덮어씁니다 (`pendingSubtitleEditorTransferTargetID` 덮어쓰기).
   - 뒤늦게 유입된 이전 텍스트 뷰의 blur 신호가 현재 active transfer 세션 정보와 불일치하게 되면서, 상태 엔진이 이를 "사용자가 키보드를 닫으려고 소프트웨어 키보드 내림 버튼을 명시적으로 누른 것"으로 오인하여 편집 모드 자체를 강제 탈출시킵니다.

2. **드래그 입력이 막히는 핵심 조건**
   - **조건 A: 팝업 드래프트 활성 상태 (TouchWidgetPopupInteractionState)**
     - 타임라인 내 자막을 탭/이동하여 "Split(쪼개기)", "Add Silence(무음 추가)", "Merge(병합)", "Selection Action(터치 메뉴)" 등의 팝업 드래프트 객체가 하나라도 생성(non-nil)되면 인터랙션 상태가 `.popupPresented`로 격상됩니다.
     - 이로 인해 `allowsTrackpadGestures`와 `allowsSubtitleTrackGestures`가 즉각 `false`가 되어 `TimelineTrackpadView`의 `allowsHitTesting`이 꺼지고, `TimelineTrackpadTouchSurface`의 `touchesMoved` 콜백이 즉시 차단(early return)되어 캔버스 드래그가 먹통이 됩니다.
   - **조건 B: 캔버스 및 트랙 제스처 직접 입력 제한 (allowsPan / allowsPinch = false)**
     - 자막 트랙(`SubtitleFrameTrackView`) 및 웨이브폼 패널(`WaveformPanelView`) 내부의 `TimelineViewportCanvas`는 태초에 `allowsPan: false, allowsPinch: false`로 하드코딩되어 있습니다.
     - 따라서 사용자가 하단 트랙패드 영역이 아닌 자막 트랙이나 웨이브폼 캔버스 본체를 직접 문질러서 스크롤/줌을 시도하는 터치는 명시적으로 막혀 있으며, 이는 편집 모드 여부와 관계없이 일관된 차단 동작입니다.

3. **최소 검증 포인트 (Verification Gate 추천)**
   - **검증 1**: 자막 분할(Split) 팝업 카드가 띄워진 상태에서 하단 트랙패드를 드래그했을 때, 뷰포트나 플레이헤드가 움직이지 않고 완전히 고정(Locked)되어 팝업 뒤의 캔버스 왜곡을 방지하는지 확인.
   - **검증 2**: 플로팅 네비게이션 버튼을 연속으로 탭할 때 `textInputNavigationController`의 `isKeyboardRetentionActive` 및 `pendingSubtitleEditorTransferTargetID` 흐름을 브레이크포인트로 확인하여, focus/blur 이벤트가 교차하지 않고 큐잉 또는 단일 락으로 동기화 처리되는지 검증.

defer:
- 팝업 제시 상태가 아님에도 터치패드가 먹통이 되는 UIKit 윈도우 단의 좌표 변환 디버깅은 본 리포트의 범위를 벗어납니다.

덱스 확인 포인트:
- **인터랙션 명확성**: 팝업 활성화 시 트랙패드 조작을 차단하는 가드는 정상적인 설계 의도입니다. 단, 텍스트 편집 도중 플로팅 위/아래 이동 시 발생하는 오동작은 UI 스레드를 방해하는 UIKit 비동기 루프의 레이스 컨디션이므로, 이 부분을  debounce 등을 이용해 병목을 우회하는 편이 안전합니다.
