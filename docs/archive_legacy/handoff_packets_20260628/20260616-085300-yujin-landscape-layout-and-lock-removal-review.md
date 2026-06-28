DEX_REVIEW_READY
역할: 유진
범위: landscape layout and lock removal review (EditorWidgetLayout.swift, VideoTimelinePanels.swift, KeyboardNavigationOverlayPolicy.swift, TimelineViewportCanvas.swift, EditorInterfaceSettings.swift)
읽은 파일:
- [EditorWidgetLayout.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Common/EditorWidgetLayout.swift)
- [VideoTimelinePanels.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoTimelinePanels.swift)
- [KeyboardNavigationOverlayPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift)
- [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift)
- [EditorInterfaceSettings.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Common/EditorInterfaceSettings.swift)

결론:
가로 편집모드 시 키보드 리프팅 레이아웃 설계, 일반 모드 플로팅 `<<` / `>>` 버튼 탭 시 글로벌 캔버스 중앙 정렬(Center Focus)의 동등 적용, 세로 LOCK 텍스트/체크박스 UI 및 관련 기능의 전면 삭제, 그리고 세로 일반모드 special button 크기를 가로 기본 크기로 통일하는 설계 패치 지점을 확정했습니다.

findings:

### 1. 가로 편집모드 키보드 기동 시 리프팅 레이아웃 설계
- **원인 및 분석**:
  - `EditorWidgetLayout.swift`의 `keyboardEditingFrames` 544줄에서 `containerHeight > bottomMenuFrame.width` (세로모드) 조건 하에서만 리프팅 프레임을 갱신하고, 가로모드에서는 else 분기로 빠져 단순히 `topPanelHeight`만 압축하고 하단 위젯들은 리프팅 연산을 스킵했습니다.
- **최소 패치 지점**:
  - `keyboardEditingFrames` 내에 가로모드 전용 리프팅 스펙 분기(`containerHeight <= bottomMenuFrame.width && keyboardHeight > 80`)를 신설합니다.
  - 가용 높이 `visibleBottom = max(topReservedHeight + 1, containerHeight - keyboardHeight)` 에 맞춰 `.bottomMenu`, `.subtitleSegments`, `.waveform` 은 상단으로 리프팅(Y origin 오프셋 조정)하고, 줄어든 가용 영역만 `.subtitleEditor` 와 `.videoPlayer` 가 height 압축을 감당하도록 일괄 스펙 계산 공식을 주입합니다.
  - 가로모드는 가용한 세로 폭이 매우 좁으므로, 세그먼트 최소 높이(`minimumSegmentsHeight`) 기준을 세로모드(130)보다 다소 완화된 70~80으로 조율하여 레이아웃 붕괴를 방지합니다.

### 2. 일반 모드 플로팅 `<<` / `>>` 버튼 탭 시 Center Focus 강제 적용
- **원인 및 분석**:
  - `<<` / `>>` 탭 시 `jumpToPreviousBoundary()` / `jumpToNextBoundary()` 가 기동하여 `seek`을 통해 플레이헤드는 튀지만, `TimelineViewportCanvas.swift` 의 `syncSelectionFocusIfNeeded` 내부 314줄에 `!followsPlaybackCentered` 가드가 있어 비디오 재생 중(`isPlaying == true`)인 경우 `selectionFocusToken` 변경에 의한 캔버스 중앙 정렬(Center Focus)이 스킵됩니다.
- **최소 패치 지점**:
  - `TimelineViewportCanvas.swift` 의 `syncSelectionFocusIfNeeded` 에서 `!followsPlaybackCentered` 가드 조건을 제거하거나, 또는 `selectionFollowBehavior == .center` 이고 `selectionFocusToken != nil` 일 때는 재생 상태를 우회하여 중앙 정렬이 즉시 동작하도록 가드 구조를 패치합니다.

### 3. 세로 LOCK UI 및 관련 기능 전면 삭제
- **원인 및 분석**:
  - 세로모드 편집 시 키보드 유지를 잠그는 `portraitKeyboardLocked` 설정과 UI 컨트롤이 코드 곳곳에 산재해 있어 UX 복잡도를 높이고 있습니다.
- **최소 패치 지점**:
  - `VideoTimelinePanels.swift` 534~550줄의 `touchpadLockControl` UI 컴포넌트 및 `keepsKeyboardLockedForTouchpadEditing` 상태 가드 헬퍼(552~564줄)를 삭제합니다.
  - `EditorInterfaceSettings.swift` 에서 `portraitKeyboardLocked` 속성과 관련 헬퍼(`toggledPortraitKeyboardLocked`, `updatingPortraitKeyboardLocked`)를 완전히 정리하고, `EditorCanvasView` 등의 옵저버를 제거합니다.

### 4. 세로 일반모드 special button 크기 팽창 방지
- **원인 및 분석**:
  - `KeyboardNavigationOverlayPolicy.swift` 의 `fixedTouchWidgetSide` 에서 `availableHeight` 가 넓어지는 세로모드(Portrait) 환경일 때 side size가 최대 240까지 팽창하여 UI 불균형이 발생했습니다.
- **최소 패치 지점**:
  - `fixedTouchWidgetSide` 의 반환값을 `availableHeight` 에 종속시키지 않고, Portrait 환경이더라도 항상 Landscape 스케일인 `fixedWidgetMinimumSide` (78)를 반환하도록 고정하여 크기 팽창을 원천 배제합니다.

defer:
- 상세 구현 및 unit test 갱신 작업은 덱스(Codex)의 지시에 따라 본 턴에서는 진행하지 않고 유보(Defer)합니다.

검증용 Test Cases 설계:
- **가로모드 리프팅 Specs 정합성 검증**:
  - 가로모드 키보드 기동 상황(`containerHeight = 768, keyboardHeight = 352`)을 시뮬레이션하여 반환되는 각 위젯의 frame 높이가 음수가 되지 않고, Y-offset이 키보드 상단 좌표를 초과하여 충돌하지 않는지 단언 검증.
- **Center Focus 재생 중 우회 검증**:
  - `followsPlaybackCentered = true` 이고 `selectionFocusToken = "some-token"` 인 상태에서 `syncSelectionFocusIfNeeded`가 `true` 를 반환하여 정상적으로 캔버스 스크롤 오프셋을 재조정하는지 단언 검증.
