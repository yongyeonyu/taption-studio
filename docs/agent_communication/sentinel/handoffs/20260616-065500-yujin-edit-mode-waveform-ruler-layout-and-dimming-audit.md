DEX_REVIEW_READY
역할: 유진
범위: edit-mode waveform/ruler height and special-widget dimming layout audit (VideoTimelinePanels.swift, EditorCanvasView+Widgets.swift, TimelineContexts.swift, EditorWidgetLayoutTests.swift)
읽은 파일:
- [VideoTimelinePanels.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoTimelinePanels.swift)
- [EditorCanvasView+Widgets.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Widgets.swift)
- [TimelineContexts.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineContexts.swift)
- [EditorWidgetLayoutTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/EditorWidgetLayoutTests.swift)
- [TrackpadSpecialTouchAreaView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TrackpadSpecialTouchAreaView.swift)
- [EditorWidgetLayout.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Common/EditorWidgetLayout.swift)

결론:
편집 모드(소프트웨어 키보드 활성화 시)에서 룰러/웨이브폼 높이가 압축 및 결정되는 프레임 소유자(Owner)들을 구조적으로 분석했습니다. 요청된 대로 웨이브폼/룰러의 높이를 고정하고 비디오/자막 상단 패널(Top Panel) 높이만 줄이며 스페셜 버튼 영역에 70% dimming 배경을 적용할 때, 상단 패널의 가로/세로 비율 붕괴 및 텍스트 뷰포트 오버플로우 리스크, 그리고 기존 레이아웃 단위 테스트의 단언(assertions) 실패 리스크를 식별했습니다.

findings:
### 1. 룰러/웨이브폼 높이 감소를 결정하는 코드 소유자 (Layout Owners)
- **Owner 1 (수식 결정자)**: `EditorWidgetLayout.swift` 의 `EditorWidgetLayoutBuilder.keyboardEditingFrames(...)` (line 534)
  - 소프트웨어 키보드가 80pt 이상 올라오고 자막 편집 중일 때, 뷰포트 높이(`availableHeight`)를 기준으로 웨이브폼 높이를 압축하여 반환합니다.
  - `compressedWaveformHeight = min(waveformFrame.height, max(54, availableHeight * 0.08))` 공식을 사용하여 웨이브폼 높이를 강제로 축소시킵니다.
- **Owner 2 (좌표 매핑기)**: `EditorCanvasView+Widgets.swift` 의 `keyboardEditingWidgetFrames(...)` (line 57) 및 `keyboardLiftedWidgetSpecs(...)` (line 17)
  - `EditorWidgetLayoutBuilder`로부터 계산된 프레임을 취득하여 실제 SwiftUI 뷰 렌더링에 적용할 `EditorWidgetSpec` 구조로 매핑합니다.
- **Owner 3 (뷰 스케일 리졸버)**: `VideoTimelinePanels.swift` 의 `SubtitleSegmentsPanelLayoutMetrics.resolve(...)` (line 684)
  - `GeometryReader`가 제공하는 패널 높이를 바탕으로 `trackpadHeight`, `trackHeight` 등의 구체적인 세그먼트 트랙/글로벌 캔버스 스케일을 결정합니다. 패널 높이가 키보드 레이아웃에 의해 줄어들면 뷰들도 연쇄적으로 압축됩니다.

### 2. 레이아웃 변경 정책 적용 시의 테스트 및 뷰 붕괴 리스크
- **상단 패널(Top Panel) 과소 압축 및 텍스트 잘림 리스크**:
  - 웨이브폼 높이를 축소하지 않고 원본 크기(예: 96pt 이상)로 강제 유지하면, 키보드 위에 노출 가능한 잔여 높이가 크게 감소합니다.
  - 이로 인해 자막 편집기(`subtitleEditor`)와 비디오 플레이어(`videoPlayer`)가 배치되는 상단 패널(`topHeight`)이 최소 유지 높이(예: 180pt) 이하로 압축되는 현상이 발생하여, 자막 입력 텍스트 영역의 세로 오버플로우나 스크롤뷰 잘림 현상이 일어날 수 있습니다.
- **기존 레이아웃 단위 테스트 실패 (Test Failures)**:
  - `EditorWidgetLayoutTests.swift` 내의 `keyboardEditingFramesShrinkTopPanelsAndKeepWaveformAttachedToSegments` (line 183) 및 `padPortraitKeyboardEditingFramesKeepIntegratedSurfaceAboveSoftwareKeyboard` (line 214) 테스트는 웨이브폼 높이가 압축되고 특정 스냅 마진을 유지한다는 전제로 `#expect` 검증을 수행하고 있습니다.
  - 웨이브폼 높이를 고정할 경우, `adjustedWaveform.height == waveformFrame.height` 단언 외에 `topHeight`와 `segmentsHeight` 간의 비율 관계를 확인하는 테스트들이 실패하여 빌드 검증을 방해할 것입니다.

### 3. 스페셜 버튼 배경 Dimming 70% 적용 시의 렌더링 및 인터랙션 리스크
- **버튼 스타일 내 배경 겹침 현상**:
  - `TrackpadSpecialTouchAreaView.swift` 의 `specialBackgroundFill` (line 112)은 `isEditingText` 시 `Color.black.opacity(0.70)`을 반환하여 딤 처리를 수행합니다.
  - 그러나 `specialButton`의 스타일인 `SpecialTouchAreaButtonStyle` (line 311) 또한 `backgroundFill` 매개변수로 `specialBackgroundFill`을 그대로 전달받아 각 버튼의 배경에 독립적으로 그리므로, 레이어 겹침 현상으로 인해 시각적으로 의도한 70% 불투명도보다 더 어둡게 표현될 수 있습니다.
- **인터랙션 격리 부재 리스크**:
  - 스페셜 버튼이 70% 딤 처리되었음에도 불구하고, 버튼 자체의 `disabled(!enabled)` 상태나 `allowsHitTesting`이 동기화되지 않을 경우, 유저가 딤 처리된 버튼을 터치했을 때 텍스트 포커스가 해제(blur)되거나 의도치 않은 탐색 동작이 유발되어 포커스 잠금(Lock) 계약이 깨질 수 있습니다.

defer:
- 해당 레이아웃 로직의 실제 수정 및 테스트 코드 단언 변경은 덱스(Codex)의 지시에 따라 본 세션의 범위 밖으로 유보(Defer)합니다.

덱스 확인 포인트:
1. 키보드가 팝업되었을 때 웨이브폼 높이를 고정하는 대신, 상단 자막 에디터 창의 가독성을 보장하기 위한 최소 `topHeight` 임계치 설계(예: 200pt)와 이에 따른 동적 분기 처리 필요성.
2. 스페셜 버튼 영역 70% 딤 적용 시, 단순 오버레이 컬러 변경을 넘어 터치 이벤트를 원천 격리하여 포커스 잠금을 보존하는 `allowsHitTesting(false)` 결합 필요 여부.
