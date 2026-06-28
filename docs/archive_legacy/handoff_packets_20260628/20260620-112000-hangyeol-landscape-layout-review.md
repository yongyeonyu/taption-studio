DEX_REVIEW_READY
역할: 한결
범위: landscape keyboard-edge layout review
읽은 파일:
- [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)
- [EditorFrameLayout+LandscapeEditing.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Common/EditorFrameLayout+LandscapeEditing.swift)
- [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift)
- [run_ui_tests.sh](file:///Users/u_mo_c/Documents/taption/ios/Scripts/run_ui_tests.sh)

결론:
시뮬레이터에서 `mainPlayback` 및 `specialButtons`가 키보드에 가려 보이는 원인은 디바이스 세로 해상도(usable height)와 키보드 프레임의 물리적 스케일 차이에 기인합니다. iPad Air 11-inch M4 시뮬레이터(820pt)는 iPad Pro 12.9 실기기(1024pt)에 비해 약 25% 가량 화면 세로가 작아 키보드가 차지하는 상대적 비중이 매우 큽니다. 이는 코드 변경 없이 디바이스 물리 크기 차이만으로 설명이 가능하나, UI 테스트 및 레이아웃 안정성을 위해 프레임 계약 검증 테스트(Frame Contract Test) 보강이 권장됩니다.

findings:
1. **디바이스 모델별 해상도(Usable Height) 차이**:
   - `run_ui_tests.sh`에 지정된 기본 시뮬레이터 타겟인 `iPad Air 11-inch (M4)`는 landscape 모드 시 세로 해상도가 **820pt** 입니다.
   - 반면 실기기인 `iPad Pro 12.9`는 landscape 세로 해상도가 **1024pt** 로 204pt나 더 높습니다.
   - 키보드가 400pt 내외의 화면을 점유할 때, 남는 가용 영역(`usableHeight = keyboardTopY - topReservedHeight`)은 Air 11" 시뮬레이터의 경우 ~370pt 수준으로 압축되는 반면, Pro 12.9" 실기기는 550pt 이상 확보됩니다.

2. **키보드 높이 보정 로직 분기**:
   - `EditorFrameLayout+LandscapeEditing.swift` 내부 `landscapeEditingVisibleKeyboardHeight`에서는 시뮬레이터인 경우에만 80pt의 악세서리 높이를 감쇄합니다.
     - `keyboardHeight > 400` 조건 충족 시: `keyboardHeight - 80`을 반환하여 `usableHeight`를 80pt 늘려줍니다.
     - `keyboardHeight <= 400` 일 경우: 감쇄 없이 키보드 높이를 그대로 사용하여 `usableHeight`가 극도로 압축됩니다.
   - 실기기의 경우 감쇄 조건이 없으나, 기기 자체의 세로 높이(1024pt)가 크기 때문에 가림 문제가 덜 노출됩니다.

3. **가림 현상의 원인 매커니즘**:
   - `landscapeEditingPercentRects`에서 `mainPlayback`(`maxY: 18%`), `specialButtons`(`maxY: 70%`) 등은 `usableHeight` 대비 비율(%) 좌표로 프레임이 설정됩니다.
   - `usableHeight`가 370pt 수준으로 축소되면 `mainPlayback`의 높이는 단 66pt 수준으로 납작해지며, 폰트 및 패딩 등으로 인해 시각적으로 키보드 상단 악세서리 바 영역에 완전히 밀착되거나 겹쳐 가려지게(Overlay/Clips) 됩니다.

defer: 없음
덱스 확인 포인트:
- **질문 1)**: Device model 분기 자체보다는, 물리적 `usable height`(820pt vs 1024pt)와 그에 따른 소프트웨어 키보드 점유 스케일 비율의 차이가 핵심 원인입니다.
- **질문 2)**: 예, Air 11" M4(시뮬레이터)와 Pro 12.9"(실기기)의 해상도 차이가 현상을 명확하게 설명합니다.
- **질문 3)**: 코드 수정 없이 수학적 비례 차이로 설명 가능합니다. 그러나 가변적인 키보드 프레임 크기에 레이아웃이 무너지지 않는 임계값(Threshold)을 안전하게 검증하도록 `EditorFrameLayoutTests.swift`에 키보드 스케일별 프레임 분할 계약 테스트(Frame Contract Test)를 보강할 것을 권장합니다.
