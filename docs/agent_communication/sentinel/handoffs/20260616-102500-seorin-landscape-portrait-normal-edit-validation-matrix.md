DEX_REVIEW_READY
역할: 서린
범위: landscape/portrait + normal/edit validation matrix
읽은 파일:
- [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift)
- [PlayheadSnapInteractionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/PlayheadSnapInteractionUITests.swift)
- [EditorWidgetLayout.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Common/EditorWidgetLayout.swift)
- [KeyboardNavigationOverlayPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift)
- [VideoTimelinePanels.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoTimelinePanels.swift)
- [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift)

결론:
가로/세로 화면 모드와 일반/편집 모드 간의 조합으로 생성되는 4대 검증 매트릭스를 정의하고, Xcode Simulator 환경에서 실기기 검증 결과와 괴리가 생겨 False Confidence를 유발할 수 있는 기술적 리스크 요인들을 정리했습니다. 또한 기존 UITests 및 확인해야 할 핵심 코드 소유 구조(Owner Files)를 맵핑 완료했습니다.

findings:

### 1. 가로/세로 + 일반/편집 모드 검증 매트릭스 (Validation Matrix)

| 화면 방향 | 모드 | 핵심 검증 케이스 (Test Cases) | 기대 결과 (Expected Results) |
| :--- | :--- | :--- | :--- |
| **Landscape** (가로) | **Normal** (일반) | 플로팅 `<<` / `>>` 버튼 탭 동작 시 캔버스 중앙 정렬 | 플레이헤드가 타겟 자막 경계로 점프하고, 글로벌 캔버스가 해당 프레임을 기준으로 중앙 정렬(Center Focus)됨 |
| **Landscape** (가로) | **Edit** (편집) | 텍스트 필드 포커스 획득에 따른 가로 리프팅 | 하단 타임라인/웨이브폼/바텀메뉴는 키보드 상단 위로 정렬되며, 상단의 비디오와 자막 에디터 위젯만 줄어든 높이 공간을 점유함 |
| | | `<<` / `>>` 버튼 탭을 통한 빠른 포커스 전이 및 중앙 정렬 | 키보드가 내려갔다 올라오는 Bounce 없이 텍스트 필드 포커스가 신속히 전이되고, 플레이헤드 싱크 및 캔버스 중앙 정렬이 동시 수행됨 |
| **Portrait** (세로) | **Normal** (일반) | 세로 일반모드 특수 터치 버튼(Special button) 크기 | 특수 터치 버튼 영역의 side size가 넓은 화면 높이에 맞춰 팽창하지 않고 Landscape와 동일한 크기(Minimum 78)를 유지함 |
| **Portrait** (세로) | **Edit** (편집) | 세로 LOCK 체크박스 및 텍스트 UI 완전 제거 | 타임라인 자막 세그먼트 편집 상태에서 예전 LOCK 버튼 UI(☑ LOCK)가 전혀 렌더링되지 않으며, 관련 잠금 옵저버 기능도 작동하지 않음 |
| | | 제스처 입력 중 키보드 유지 계약 | 타임라인 상에서 다이아몬드 핸들 드래그, 스와이프 슬라이스 동작 중 키보드가 원치 않게 강제 Resign(dismiss)되지 않고 활성 편집 세션이 유지됨 |

---

### 2. Simulator 환경에서 False Confidence를 유발할 수 있는 4대 포인트
1. **소프트웨어 키보드 유무 및 높이 (iOS Keyboard Insets)**:
   - *위험 요소*: 시뮬레이터 구동 시 macOS 하드웨어 키보드가 커넥트되어 있으면 시스템 키보드 높이(`keyboardHeight`)가 0으로 도출되거나 아예 비가시화되어, 키보드 리프팅 프레임(`keyboardEditingFrames`) 공식 자체가 우회된 상태에서 레이아웃 테스트가 통과되는 착시(False Confidence)가 발생합니다.
   - *방지책*: 시뮬레이터 메뉴에서 `Connect Hardware Keyboard`를 체크 해제한 채로 소프트웨어 키보드가 물리 화면의 1/3 이상을 점유하는 상태를 직접 검증해야 합니다.
2. **트랙패드 멀티 터치 제스처 (Multi-touch Gestures)**:
   - *위험 요소*: 마우스 드래그를 모사한 단일 점 터치로는 두 손가락 스와이프를 통한 자막 쪼개기(Slice), 무음 삭제, 두 손가락 핀치 줌 등의 복합 제스처 간 간섭(예: 핀치와 세로 스와이프 충돌 방지 임계 필터)을 온전히 재현할 수 없습니다. 시뮬레이터에서는 각각 테스트하면 성공하지만 실기기에서는 줌 인/아웃 중 뜻하지 않게 삭제가 트리거될 수 있습니다.
3. **오디오 VAD 추출 및 CPU 스케줄링**:
   - *위험 요소*: VAD(음성 영역 추출) peak 로더는 비동기 스레드에서 무겁게 돌아가는데, macOS의 넉넉한 스케줄링 파워로 인해 시뮬레이터에서는 UI 랙이 전혀 안 느껴지는 것들이 물리 실기기(특히 모바일 칩)에서는 프레임 드랍 및 MainActor 블로킹으로 이어져 튕김을 유발할 수 있습니다.
4. **광고 컨테이너 리사이징 (Live Banner Size Adjustments)**:
   - *위험 요소*: AdMob의 Live banner serving은 네트워크 딜레이, orientation 변경 시 UI 트래킹에 따라 시뮬레이터의 고정된 static placeholder와 달리 동적인 layout shift를 동반합니다. Orientation 전환 단계에서 실기기는 광고 노필(No-fill) 분기와 consent popup이 끼어들어 레이아웃 프레임이 깨질 가능성이 높습니다.

---

### 3. 꼭 확인해야 할 Owner 파일 및 UITests
- **UI & 레이아웃 프레임 Owner**:
  - `ios/Taption/UX/Common/EditorWidgetLayout.swift` (키보드 팝업 시 frame Specs 절대 계산 로직)
  - `ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift` (special button 및 lifting policy)
  - `ios/Taption/UI/Release/EditorCanvasView+Widgets.swift` (각 위젯 바인딩 주입점)
- **제스처 & 뷰포트 정렬 Owner**:
  - `ios/Taption/UX/Editor/TimelineTrackpadGesturePolicy.swift` (1.8배 우세 비율 및 dead zone 정책)
  - `ios/Taption/UI/Release/TimelineViewportCanvas.swift` (재생 상태별 `syncSelectionFocusIfNeeded` 캔버스 스크롤)
- **기존 주요 UITests**:
  - `TaptionUITests.swift`: 자막 드래그 이동 시 selection frame 유지 여부를 확인하는 `testTrackpadDragKeepsMovedFrameAfterRelease()`, 텍스트 편집 모드 resign flows 검증.
  - `PlayheadSnapInteractionUITests.swift`: 자막 경계 1프레임 정밀 스냅 여부와 playhead boundary jump target 동작 검증.

defer:
- 가로/세로 및 일반/편집모드 관련 실제 단위 테스트 작성 및 UI 자동화 스크립트 작성은 덱스(Codex)의 추가 지시에 따라 이관(Defer)합니다.

덱스 확인 포인트:
1. `TimelineViewportCanvas.swift` 내부의 `syncSelectionFocusIfNeeded`에서 `!followsPlaybackCentered` 가드가 해제되어 재생 중에 명시적 점프 발생 시 캔버스 오버스크롤이 방해받지 않는지 실기기 줌 배율 변화 상태와 교차 확인.
2. 가로 편집모드 리프팅 Specs 적용 시, 비디오 높이가 극단적으로 작아져 `VideoPlayerPanelView` 렌더링에 제약이 생기지 않도록 가로 비율 고정(Aspect ratio) 스펙과의 조화 여부 점검.
