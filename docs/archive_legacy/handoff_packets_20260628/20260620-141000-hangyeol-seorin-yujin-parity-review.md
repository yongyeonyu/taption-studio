DEX_REVIEW_READY
역할: 한결+서린+유진
범위: edit-mode subtitle segment parity review: SubtitleFrameTrackView, SegmentTimelineBlockView, TimelineTrackpadGesturePolicy, TimelineLandscapeEditingFrameControls, TaptionUITests
읽은 파일: ios/Taption/UI/Release/SubtitleFrameTrackView.swift, ios/Taption/UI/Release/SegmentTimelineBlockView.swift, ios/Taption/UI/Release/SegmentTimelineBlockView+Gestures.swift, ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift, ios/Taption/UI/Release/TimelineLandscapeEditingFrameControls.swift, ios/TaptionUITests/TaptionUITests.swift
결론:
- 편집 모드(edit-mode)의 자막 세그먼트 동작(touch/drag/split/merge 등)이 일반 모드(normal-mode)의 제스처 및 모델 소유자(`SubtitleFrameTrackGestureManager`, `ContentViewModel`)를 100% 공유하도록 단일화하되, 오직 **키보드 고정(Keyboard Retention)** 및 **에디팅 커서 이전(Focus Transfer)** 상태만 예외 처리하는 리팩토링 설계안은 타당하며 충분히 구현 가능합니다.
- 물리 Handoff 리포트를 [docs/agent_communication/sentinel/handoffs/20260620-141000-hangyeol-seorin-yujin-parity-review.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260620-141000-hangyeol-seorin-yujin-parity-review.md)에 작성하고, [docs/agent_communication/sentinel/handoff.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoff.md) 인덱스에 prepend 하였습니다.

---

### **findings**

#### **1. 한결 (State Ownership Risks after removing edit-mode surface-pan branch)**
- **리스크**: 편집 모드 전용의 surface-pan 분기(`allowsSurfacePan` 분기 등)를 제거하고 일반 모드 제스처 매니저로 단일화할 때, 드래그 작업이 일어나는 동안 SwiftUI 렌더링 루프가 텍스트 입력 세션(`isTextEditing == true`)을 강제로 재등록/갱신하려 시도하면서 strong reference cycle 및 포커스 유실을 초래할 수 있습니다.
- **원인**: 드래그 진행 중 `activeBoundaryDragKey` 등이 변경되어 자막 프레임이 바뀔 때, 에디팅 세션의 `activeEditingSegmentID`와 포커스 레퍼런스가 동기화(transfer)되지 못하고 blur가 트리거될 위험이 큽니다.
- **대응책**: 드래그 완료(`onFinishSegmentMove` 등) 직후 변경된 세그먼트 ID를 `keyboardRetentionInputSegmentID`로 즉시 보존해주고, 포커스를 인라인으로 재정렬해주는 세션 복구 이음새(Data Sync Seam)가 필요합니다.

#### **2. 서린 (Keyboard Hide/Recreate False-Confidence & Simulator Validation Matrix)**
- **False-Confidence 리스크**: UI 테스트 시 단순히 `XCTAssertTrue(app.keyboards.firstMatch.exists)`만 사용하면, 키보드가 닫혔다가 즉시 재생성(recreate/re-appear)된 '깜빡임' 결함을 포착하지 못합니다. 반드시 `keyboardHideCount(app)`가 `initialHideCount`와 정확히 일치하는지(`XCTAssertEqual`) 동시 검증하여 거짓 확신을 차단해야 합니다.
- **11" vs 13" Simulator Validation Matrix**:
  - *iPad Air 11-inch (M4)*: 키보드 표출 시 높이 제약이 엄격하여 타임라인 하단 세그먼트들이 화면 아래로 완전히 밀림 (`Element Not Interactable` 위험 높음).
  - *iPad Pro 13-inch (M4 / 12.9")*: 화면 면적이 상대적으로 넉넉하여 타임라인 가시영역 클릭 안전 마진(Safe-Y Range) 확보 가능.
  - *검증 매트릭스*: `portraitKeyboardPosition` 설정값(aboveTrackpad / bottom)에 따른 타임라인 터치 유효 Y좌표 한계선 검증 로직이 테스트 슈트에 동반되어야 합니다.

#### **3. 유진 (Parity Checklist: Normal Mode vs Edit Mode)**
두 모드가 오직 frame/cursor/keyboard 상태로만 다르게 작동하도록 보장하기 위한 체크리스트:
- [ ] **제스처 소유자 일원화**: `SubtitleFrameTrackView` 및 `SegmentTimelineBlockView`에서 제스처 분기를 삭제하고 모든 드래그/스케일/롱프레스 이벤트를 단일 `SubtitleFrameTrackGestureManager`로 바인딩.
- [ ] **탭 동작 분기 통일**: 싱글 탭 시에는 일반 모드/편집 모드 모두 단순 선택 및 플레이헤드 이동(`selectTimelineSubtitleSegment`)으로 처리하고, 더블 탭 시에만 편집 상태(`onBeginTextEditing`)를 활성화하도록 통일.
- [ ] **텍스트 영역 주입 분리**: 텍스트 편집 활성 여부(`isTextEditing`)는 오직 텍스트 입력창 렌더링(`field.subtitle_timeline_text`) 및 `keepsKeyboardLockedDuringTextEditing`에 의한 키보드 유지 정책에만 간섭하도록 한정하며, 자막 데이터 조작은 일반 모드 모델 오너(`ContentViewModel`)를 고스란히 재사용할 것.

### **Must-Check UI Tests**
모드 공유 리팩토링 후 회귀(Regression) 방지를 위해 반드시 실행하고 검증해야 할 테스트 케이스 목록:
1. [TaptionUITests.swift:L2449](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift#L2449)
   - `testTimelineEditModeDirectSubtitleTapAfterGlobalCanvasScrubTransfersFocus` (가로 모드 스크럽 후 다이렉트 탭 포커스 이전 검증)
2. [TaptionUITests.swift:L1658](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift#L1658)
   - `testLandscapeTimelineEditInteractionSmokeKeepsKeyboardForCursorDiamondAndRapidNext` (가로 모드 급속 조작 시 키보드 유지 검증)
3. [TaptionUITests.swift:L3839](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift#L3839)
   - `testPortraitSubtitleEditorSpecialButtonsKeepKeyboardVisibleAcrossRows` (세로 모드 키보드 유지 검증)
4. [TaptionUITests.swift:L1285](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift#L1285)
   - `testTouchingTimelineSubtitleSegmentSelectsIt` (일반 모드 터치 세그먼트 선택 검증)
