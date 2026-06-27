DEX_REVIEW_READY
역할: 서린
범위: subtitle segment diagnostics logging (SubtitleFrameTrackGestureManager+Drag/Merge, SubtitleFrameTrackView, TimelineDiamondHandleView, ContentViewModel+SubtitleDrag, EditorCanvasView+Popups)
읽은 파일:
- [SubtitleFrameTrackGestureManager+Drag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift)
- [SubtitleFrameTrackGestureManager+Merge.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Merge.swift)
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [TimelineDiamondHandleView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineDiamondHandleView.swift)
- [ContentViewModel+SubtitleDrag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift)
- [EditorCanvasView+Popups.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Popups.swift)

결론:
자막 세그먼트 이동, 덮어쓰기(Overwrite), 다이아몬드 핸들 드래그 조작 시 QA 디버깅 및 자동화 품질 검증에 필요한 누락 로그 필드를 도출하고, 프레임 단위의 드래그 이벤트 루프에서 발생할 수 있는 로그 과다(Log Flooding) 리스크를 최소화하기 위한 필터링 기준 및 focused test 설계 방안을 정리했습니다.

findings:

### 1. 누락 로그 필드 (Missing Diagnostic Fields)
* **자막 세그먼트 이동 (Segment Move)**:
  - `ContentViewModel+SubtitleDrag.swift` 의 `subtitle_segment_moved` 및 `subtitle_selection_moved` 이벤트 발행 시, 단순 `target_start_frame` 외에 **`original_index` / `reordered_index` (세그먼트 배열상의 이전/이후 인덱스 변화)** 및 **`moving_segment_count` (동시 이동된 자막 갯수)**가 누락되어 있습니다. 이 필드를 통해 드래그 결과로 인한 실제 타임라인 자막 목록 순서 재배열이 정확히 일어났는지 검증해야 합니다.
* **덮어쓰기 / 머지 (Overwrite & Merge)**:
  - `subtitle_boundary_adjusted` 이벤트에서 **`is_overwrite_triggered: Bool` (실제 이웃 자막 침범으로 팝업이 유발되었는지 여부)** 및 **`overwritten_segment_ids: [String]` (덮어쓰여진 대상 자막 세그먼트 UUID 리스트)**가 남지 않아, 팝업 트리거 시점의 대상 세그먼트 일치성 디버깅이 어렵습니다.
* **다이아몬드 / 화살표 핸들 드래그 (Boundary Handle Drag)**:
  - `TimelineDiamondHandleView.swift` 에서 제스처가 시작될 때(`onBeginDrag`), 0.4초 롱프레스 유무에 의해 결정되는 `SubtitleBoundaryDragBehavior`가 `.singleEdge` 인지 `.singleEdgeMove` 인지만 남고, **`original_edge_frame` (드래그 시작점의 고정 프레임)** 과 **`is_long_press_activated` (롱프레스로 인한 전체 이동 전환 여부)** 가 로깅되지 않고 있습니다. 사용자의 물리 터치 행동 패턴을 재생성하기 위해 시작 프레임과 롱프레스 동작 구분 로깅이 필수적입니다.

### 2. 과다 로그 위험 (Excessive Logging Risks)
* **프레임 단위의 드래그 루프 로깅 억제**:
  - `updateBoundaryDrag` 및 `onDragChanged` 와 같이 드래그 터치 이동(Drag Move)을 처리하는 루프는 30 FPS 이상으로 빈번하게 호출됩니다. 이 영역에 `logAutomation` 등의 통계성 로깅 코드가 인라인으로 삽입될 경우, 대량의 로그 생성으로 인한 앱 프리즈 및 메모리 병목 현상이 발생할 수 있습니다.
  - **대응책**: 실시간 좌표 및 델타 계산 결과는 전적으로 UI 갱신(`activeBoundaryDragFrame` 등)에만 닫아두고, 로깅은 제스처가 최종 완료되어 커밋되는 시점(`onDragEnded` 및 `finishSubtitleBoundaryDrag`)에만 전체 요약 필드를 한 번에 모아 방출하도록 관리해야 합니다.

### 3. 검증 힌트 (Focused Test Targets)
* **재배열 경계값(Off-by-one) 유닛 테스트**:
  - `SubtitleSegmentDragPreviewPolicyTests` 에 인접 자막과의 end-frame 추월 판정(`rightMoveInsertionCountsByEndFrame`)을 겨냥한 오프셋 테스트 케이스를 집중 설계합니다. (예: 추월 임계 프레임인 `endFrame` 직전 프레임으로 드래그 시 순서가 유지되고, `+1` 프레임 이상으로 드래그 시 즉시 이웃 자막 순서가 재배열되는 단언 검증).
* **무음(Gap) Snap 팝업 억제 검증**:
  - 단일 무음 세그먼트 1개를 완전히 닫는 드래그(`singleGapCloseAdjustedTargetFrame`) 발생 시, Overwrite 팝업(`pendingSubtitleMergeProposal`)이 뜨지 않고 단순 자막 스냅 처리로만 완료되어야 합니다. 이 예외 동작 분기가 올바르게 작동하는지 `ContentViewModelTests` 단에서 가상 자막-무음-자막 시나리오를 구성해 팝업이 `nil` 임을 증명하는 테스트를 추가합니다.
* **롱프레스 제스처 승격/취소 검증**:
  - `TimelineDiamondHandleView` 내 드래그 제스처에서 0.4초 이전에 10px 이상 드래그 이동이 발생했을 때 롱프레스 타이머(`longPressWorkItem`)가 정상적으로 취소되어 `.singleEdge` 로직을 타는지, 반대로 이동이 없으면 0.4초 후에 정상적으로 `.singleEdgeMove` 로 승격되는지 상태 변이 및 타이머 해제 시점을 검증하는 시뮬레이터 터치 이벤트 테스트 케이스를 보강합니다.

defer:
- 드래그 릴리즈 타이밍 시 프레임 스무더 필터링 마진으로 인해 유발될 수 있는 1프레임 미세 오버라이트 팝업 오작동 현상(Bouncing Trigger)에 대한 튜닝 검증은 post-release 백로그로 유보합니다.

덱스 확인 포인트:
1. `ContentViewModel+SubtitleDrag.swift` 에 `logAutomation` 호출부의 `subtitle_boundary_adjusted` 이벤트 내 `overwritten_segment_ids` 필드가 누락 없이 적재되는지 여부.
2. `TimelineDiamondHandleView.swift` 에서 롱프레스 작업 아이템 해제 시 `resetInteractionState()` 외에 `onDisappear` 에서 지연 작업이 확실하게 캔슬되는지 수명 주기 점검.
