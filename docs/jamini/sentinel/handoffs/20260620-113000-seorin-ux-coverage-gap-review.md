DEX_REVIEW_READY
역할: 서린
범위: UX coverage gap review
읽은 파일:
- [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift)
- [EditorModeTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/EditorModeTests.swift)
- [KeyboardNavigationOverlayPolicyTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/KeyboardNavigationOverlayPolicyTests.swift)

결론:
`TaptionUITests.swift` 내 UI 테스트 메서드 이름을 기반으로 `normal/edit x landscape/portrait` UX 매트릭스를 분석한 결과, Landscape x Edit 모드에서의 키보드 유지 및 스크러빙 예외 시나리오는 촘촘하게 커버되어 있으나, Portrait x Normal 모드에서의 직접 터치 조작 및 가로/세로 회전(Rotation) 트랜지션 시의 편집 타겟/키보드 보존 검증 시나리오가 누락되어 있습니다.

findings:

### 1) 이미 커버된 대표 시나리오
- **Landscape x Normal**:
  - 타임라인 자막/무음 세그먼트 터치 선택 (`testTouchingTimelineSubtitleSegmentSelectsIt`, `testTouchingTimelineSilenceSegmentEdgeSelectsIt`)
  - 설정 패널, 스타일 팝업 및 파일명 축소 노출 등
- **Landscape x Edit**:
  - 인라인 텍스트 필드 노출 및 리센터링 (`testTimelineInlineEditShowsSegmentTextInput`, `testLandscapeTimelineSpecialNextRecentersActiveInputInTimelineFrame`)
  - 재생, 트랙패드 스크럽, 볼륨 오버레이 트리거 및 자동 저장 시 키보드/편집 컨텍스트 유지 검증군 (~15개 이상 테스트)
  - 스크러빙 완료 직후 직접 탭 시 포커스 전이 여부 (`testTimelineEditModeDirectSubtitleTapAfterGlobalCanvasScrubTransfersFocus`)
- **Portrait x Normal**:
  - 세로 모드 재생 헤드 흐름 및 프레임 점프 시 행 노출 유지 (`testPortraitNormalModeSpecialPlaybackAdvancesVideoClockWithoutKeyboard`, `testPortraitNormalModeFrameJumpKeepsActiveSubtitleRowVisible`)
- **Portrait x Edit**:
  - 세로 모드 자막 에디터 특수 버튼 및 트랙패드 사용 시 키보드 유지 (`testPortraitSubtitleEditorSpecialButtonsKeepKeyboardVisibleAcrossRows`, `testPortraitEditModeKeyboardAuditKeepsKeyboardForSpecialButtonsAndTrackpad`)
  - 재생 시 키보드 dismiss 정책 및 스크럽 후 네비게이션 보존

### 2) 아직 약한/없는 시나리오 (매트릭스 빈칸)
- **Portrait x Normal 모드에서의 세그먼트 상호작용 검증 부재**:
  - 세로 모드 상태에서 자막이나 무음을 직접 터치(Tap)하여 선택하거나 자막을 생성하는 Basic interaction 테스트가 누락되어 있습니다.
- **Landscape <-> Portrait 화면 회전(Rotation) 시 상태 보존 검증 부재**:
  - 텍스트 입력창이 열려 있고 키보드가 활성화된 상태에서 기기 방향을 변경할 때, `editingTimelineSubtitleID` 상태가 소실되지 않고 회전 후 키보드 높이와 레이아웃 메트릭스에 맞춰 안전하게 리포지셔닝되는지 확인하는 테스트가 없습니다.
- **Portrait x Edit 모드에서의 제스처 편집 (Slice / Swipe Delete) 예외 처리**:
  - 세로 편집 화면에서 트랙패드 제스처를 통한 자막 쪼개기/삭제가 키보드 포커스와 안전하게 연동되는지 체크하는 시나리오가 비어 있습니다.

### 3) 가장 먼저 추가 검증할 3개 테스트 후보
1. **`testPortraitNormalModeSegmentSelectionAndAddSubtitle` (Portrait x Normal)**
   - 세로 모드에서 자막 세그먼트 터치 시 중앙 정렬 동기화 및 무음 영역 터치 시 자막 추가 창 전환 동작을 검증.
2. **`testOrientationChangeDuringTimelineTextEditing` (Orientation Transition)**
   - 편집 모드 상태에서 `XCUIDevice.shared.performDevicePhysicalRotation(to: .portrait)` 실행 후, 편집 세션 세그먼트 ID가 유지되고 텍스트 및 키보드 상태가 회복되는지 검증.
3. **`testPortraitTimelineEditModeSliceAndSwipeDeleteInteraction` (Portrait x Edit)**
   - 세로 키보드가 활성화된 상태에서 두 손가락 트랙패드 슬라이스/세로 스와이프를 통한 자막 조작 시 입력 데이터 유실 없이 편집 상태가 유지되는지 검증.

defer: 없음
덱스 확인 포인트:
- 회전(Orientation) 전환 시의 레이아웃 리프레시 도중 편집 세션 상태를 복구하는 `EditorCanvasView.swift` 내의 복구 로직이 UI 테스트로 커버되지 않고 있으므로 우선적인 확보 필요.
