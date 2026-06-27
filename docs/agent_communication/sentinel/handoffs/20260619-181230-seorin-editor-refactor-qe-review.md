DEX_REVIEW_READY
역할: 서린 (QE Specialist - All Tests Source Review)
범위: current dirty editor refactor set plus proof gates

결론:
  F1 false confidence: EditorUIMode/FrameLayoutTests 등 수학적 고립 검증은 통과하나, 하드웨어 키보드 연결 시(keyboardHeight <= 80) layout이 nil을 반환하여 legacy layout으로 자동 fallback되는 런타임 이중 경로(Dichotomy)가 unit test 단계에서 검출되지 않음.
  F2 부족한 proof: 하드웨어 키보드 편집 경로, dynamic orientation 회전 시의 focus/first responder 유지, iPad 분할 화면(1/2, 1/3 split) 레이아웃 전환, ZStack overlay 계층 간 터치 hitTest 차단 검증 부재.
  F3 4-mode 과장 표현: frame-system refactor는 실질적으로 landscapeEditing 1개 모드만 적용되었으며, 나머지 3개 모드는 기존 specs layout을 그대로 사용하므로 "4개 모드 전반의 프레임 시스템 전환 완료"는 과장된 표현임.
  F4 connected iPad proof 필수 지점: 실기기 하드웨어 키보드(Magic/Smart Keyboard) 연결/해제 및 단축키/터치패드 동작, Apple Pencil 드래그 간섭, 실제 손가락 터치 반경(Touch Radius) 기준 UI hit-test 검증, 실기기 AVPlayer 고속 프레임 드랍 성능 진단.

findings:

  [F1] 하드웨어 키보드 분기 fallback 및 false confidence (HIGH):
    - `EditorFrameLayout+LandscapeEditing.swift` 내의 `guard keyboardHeight > 80` 제약으로 인해 하드웨어 키보드 활성화 시 frame layout이 `nil`을 반환.
    - 이때 `EditorUIMode`는 `.landscapeEditing`이지만 layout specs는 legacy `specs`로 조용히 전환(Dichotomy)됨.
    - 현재 `EditorUIModeTests`와 `EditorFrameLayoutTests`는 특정 모킹된 값(키보드 높이 300)만 테스트하므로 이 조용한 fallback과 레이아웃 불일치 상태를 잡지 못해 높은 false confidence 유발.
    - UI smoke test 역시 `AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE` 등으로 제한된 mock 환경만 검증하여 실 기기 하드웨어 키보드 진입 과정을 검증하지 못함.

  [F2] Touch Interception 및 Hit-testing 검증 부재 (MEDIUM):
    - touchpad, timelineStack, specialButtons, zoomWidget이 ZStack 상에서 겹쳐 있으므로 `allowsHitTesting` 혹은 zIndex 계층의 미세한 오설정으로 인해 timeline segment 선택 및 드래그가 먹통이 될 위험이 큼.
    - 현재의 unit test들은 오직 CGRect 프레임의 위치(metrics)만 assert하므로 실제 gesture 터치 전달 차단 여부를 입증하지 못함.

  [F3] 4-Mode Stabilization 및 Frame-System 과장 (HIGH):
    - Refactor claim 중 "4-mode가 모두 안정화되었다" 혹은 "4-mode에 frame-system이 적용되었다"고 주장하는 것은 과장임.
    - 실제 `EditorCanvasView.swift` 내에서 `EditorFrameLayout`을 적용하여 독립 프레임을 렌더링하는 것은 오직 `.landscapeEditing` 모드 하나뿐이며, `portraitNormal`, `portraitEditing`, `landscapeNormal` 모드는 여전히 legacy `specs` 레이아웃 위에서 작동 중임.
    - 또한 `VideoTimelinePanels` 분리는 state check logic(`shouldRouteSpecialPreviousNextToTextEditing` 등)의 복제로 인해 transient state 간 drift가 발생할 가능성이 존재함.

  [F4] Connected iPad Proof 필수 영역 (HIGH):
    - **Magic/Smart Keyboard safe area**: 가상 시뮬레이터는 하드웨어 키보드 도킹 시 발생하는 iPadOS의 실시간 safeArea/accessory bar 레이아웃 변경을 완전히 재현하지 못함.
    - **Apple Pencil & Finger touch radius**: 마우스 포인터와 달리 손가락의 터치 반경으로 인해 인접한 ㄴ자 드래그 핸들, control column 버튼들이 오터치되거나 입력을 가로채는지 확인해야 함.
    - **Scrubbing AVPlayer 성능**: 렌더러와 편집 프레임이 중첩된 상태에서 Timeline을 고속 스크러빙할 때 실기기 디코딩 리소스 한계로 프레임 드랍이나 렉이 발생하는지 검증 필수.

덱스 확인 포인트:
  1. 하드웨어 키보드 연결 시 frame layout이 nil을 반환하며 legacy specs로 복귀하는 현재 설계의 의도적 유지 여부 확인. (의도된 것이라면 하드웨어 키보드용 specs 레이아웃 정합성 추가 검증 필요)
  2. ZStack 분리로 인한 hit-test 차단 위험을 막기 위해 UI test 상에서 segment selection/boundary dragging 동작의 touch pass-through 검증 강화.
  3. 4-mode 지원 문서화 시 frame-system의 적용 범위를 "landscape text-editing 전용"으로 명확히 한정할 것.

DEX_VERDICT: 보류 권고 (하드웨어 키보드 fallback 검증 및 실기기 hit-test proof 보완 필요)
