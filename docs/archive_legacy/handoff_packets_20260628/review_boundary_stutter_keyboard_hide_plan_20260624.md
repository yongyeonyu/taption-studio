DEX_REVIEW_READY
역할: 서린
범위: boundary drag stutter 및 explicit keyboard hide preservation 결함의 최고 위험 소유자 경로 분석 및 검증 테스트 계획
읽은 파일: [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift), [SegmentTimelineBlock.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineBlock.swift), [TimelineBoundaryHandleLayoutIdentity.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/TimelineBoundaryHandleLayoutIdentity.swift), [EditorTextInputNavigationController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift), [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift), [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift), [implementation_plan.md](file:///Users/u_mo_c/Documents/taption/implementation_plan.md), [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md)
결론: ADOPT

findings:
- **Boundary Drag Stutter (경계선 드래그 시 버벅임) 분석**:
  - `SubtitleFrameTrackView.swift` 에서 `blockCache` (`SubtitleFrameTrackBlockCache` 타입)를 이용하여 자막 세그먼트 블록 목록을 캐싱하고 있으나, 캐시 비교 키인 `Key` 내부에 `frameRanges`가 포함되어 있습니다.
  - 경계선을 드래그하는 도중에 픽셀 오프셋에 매핑되는 `frameRanges`가 실시간으로 변조(매 픽셀 변경마다 startFrame/endFrame이 미세 갱신)되므로, 캐시 키 매칭이 실패하여 매 드래그 프레임마다 **캐시 미스(Cache Miss)**가 100% 발생합니다.
  - 이로 인해 `timelineBlocks`가 매 드래그 프레임마다 무식하게 재구성되고 SwiftUI 뷰 노드의 remount/reset 및 렌더링 무효화(Invalidation)가 중첩되며 150ms ~ 380ms 수준의 프레임 업데이트 스터터(Stutter, hesitation)가 야기됩니다.
- **Explicit Keyboard Hide Preservation (편집 모드 키보드 숨김 불완전 완료) 분석**:
  - 편집 모드(`editor_mode_kind=timeline` 및 `screen_mode=editor_text_editing`)에서 소프트웨어 키보드를 명시적으로 숨기려고 할 때, 키보드가 완전히 숨겨지지 않고 preservation phase(보존 기간)로 진입 및 락(Lock)되는 결함이 관측되었습니다.
  - iCloud 로그 증거 상, `will_hide` 시점에서 텍스트 입력 등록 상태가 이미 소멸(`false`)되었음에도 불구하고, `Timeline focus reacquisition` 혹은 `recent timeline focus grace` 로직이 오동작하여 키보드 소멸(height=0) 상태를 정상 전이 상태로 완료하지 못하고 `did_hide_preserved` 상태에 머물게 만듭니다.

adopt:
- **최고 위험 소유자 경로 (Highest-Risk Owner Paths)**:
  1. **Boundary Drag Stutter**:
     - [SegmentTimelineBlock.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineBlock.swift) 의 `SubtitleFrameTrackBlockCache`: 캐시 무효화의 근원.
     - [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift): 드래그 중 캐시 룩업 및 드래그 델타 이벤트 처리.
     - [TimelineBoundaryHandleLayoutIdentity.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/TimelineBoundaryHandleLayoutIdentity.swift): 경계 컨트롤의 레이아웃 아이덴티티 변경으로 인한 리마운트 사이클 유발.
  2. **Keyboard Hide Preservation**:
     - [EditorTextInputNavigationController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift): 키보드 소멸 지연 딜레이 정책 및 포커스 유지 조건 결정.
     - [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift): 캔버스 및 키보드 바인딩 처리.
     - [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift): `isTimelineTextEditingOrPreservingKeyboard` 플래그 및 포커스 획득 우선순위 판단.

- **Focused Test Names (대상 집중 테스트 목록)**:
  - **Boundary Drag Stutter 관련**:
    - `SubtitleFrameTrackBlockCacheTests` 내의 캐시 적중(hit) 및 무효화 관련 테스트 케이스들.
    - `ContentViewModelSubtitleDragPreviewTests`
    - `SubtitleDragFrameSmoothingTests`
  - **Keyboard Hide Preservation 관련**:
    - `EditorTextInputNavigationControllerTests/boundaryDragKeyboardPreservationBlocksHideFinalizationUntilRelease()`
    - `EditorTextInputNavigationControllerTests/staleBoundaryDragReleaseDoesNotClearNewSameSegmentDrag()`
    - `EditorTextInputNavigationControllerTests/gapKeyboardRetentionInputKeepsKeyboardAliveUntilRealTextFocusStarts()`

덱스 확인 포인트:
- 드래그 동작 중 `SubtitleFrameTrackBlockCache` 캐시 키 계산 시 `frameRanges`를 완전히 배제하고, 드래그 상태가 종료되거나 특정 주기 단위로만 캐시 무효화를 유도하는 방향이 렌더링 부하 완화에 직접적으로 기여하는지 튜닝 프로파일링이 동반되어야 합니다.
- 사용자가 의도한 명시적 키보드 숨김(소프트키보드 닫기 버튼 등)과 행 탐색에 의한 포커스 천이로 인한 transient hide를 논리적으로 분리하는 식별 조건이 `EditorTextInputNavigationController`에 명확히 탑재되어야 합니다.
