DEX_REVIEW_READY
역할: 서린
범위: segment move red boundary guide restore
읽은 파일:
- [SubtitleFrameTrackView+Layout.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView+Layout.swift)
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [SubtitleTrackSnapGuideFramePolicyTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/SubtitleTrackSnapGuideFramePolicyTests.swift)
- [SubtitleBoundaryHandleVisualPolicyTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/SubtitleBoundaryHandleVisualPolicyTests.swift)

결론:
자막 세그먼트 이동 모드에서 인접 자막 경계의 빨간 가이드라인(Red guide line)이 렌더링되지 않는 회귀는 자석 스냅 비활성화 시의 자석 효과 시각적 결함을 고치기 위해 커밋 `5a11b460` 이후 `SubtitleTrackSnapGuideFramePolicy.segmentMoveGuideFrame`를 항상 `nil`을 반환하도록 강제 봉인했기 때문입니다. 이를 해결하기 위해 자석 스냅 설정(`enableMagnetSnapping`) 상태를 바인딩하여 활성화 시에만 컷 경계 가이드를 조건부 노출하도록 원복 지점을 식별하였습니다.

findings:
1. **가이드라인 미노출 원인 규명**
   - **동작**: `SubtitleFrameTrackView.swift:L257`에서 `isSingleSegmentMoveActive`가 `true`일 때 `SubtitleTrackSnapGuideFramePolicy.segmentMoveGuideFrame`을 직접 쿼리합니다.
   - **현재 구현**: `SubtitleFrameTrackView+Layout.swift:L4-12` 내 `segmentMoveGuideFrame`이 주석 처리 및 항상 `return nil`로 변경되어 있어, 자석 스냅이 켜져 있거나 드래그가 정상 동작 중인 순간에도 가이드라인이 완전히 누락됩니다.
   - **이전 5a11b460 상태**: 이전 커밋 `5a11b460`에서는 `isGapCandidateInSegmentMove`가 아닐 때 `insertionCursorFrame`을 즉각 반환하여 가이드라인이 표시되었으나, 자석 스냅이 꺼져 있을 때도 자석 효과(Dotted guide line)가 표시되는 부작용이 있어 봉인되었습니다.

2. **수정 복구 포인트 (Proposed Change)**
   - **[SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)**:
     - `renderedSnapFeedbackFrame`을 결정할 때 `editorInterfaceSettings.enableMagnetSnapping` 값을 인자로 전달하도록 수정합니다.
   - **[SubtitleFrameTrackView+Layout.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView+Layout.swift)**:
     - `segmentMoveGuideFrame` 함수 시그니처에 `enableMagnetSnapping: Bool`을 추가합니다.
     - `guard !isGapCandidateInSegmentMove, enableMagnetSnapping else { return nil }` 과 같이 자석 스냅 설정이 활성화된 경우에만 `insertionCursorFrame`을 안전하게 반환하도록 조건을 연동합니다.

3. **최소 단위 테스트 복구 및 수정**
   - **[SubtitleTrackSnapGuideFramePolicyTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/SubtitleTrackSnapGuideFramePolicyTests.swift)**:
     - `singleSegmentMoveDoesNotRenderInternalInsertionCursor` 및 `singleSegmentMoveGuideKeepsInsertionCursorHidden` 등 기존의 "항상 nil을 검증하던" 테스트 케이스들을 `enableMagnetSnapping` 인자에 맞추어 스냅이 비활성화되었을 때는 `nil`이 맞고, 활성화 상태에서는 값을 정상 반환함을 검증하도록 확장 복구합니다.
   - **[SubtitleBoundaryHandleVisualPolicyTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/SubtitleBoundaryHandleVisualPolicyTests.swift)**:
     - 드래그 및 스냅 조건에 따른 하이라이트 상태(예: `.fluorescentRed`, `.fluorescentPurple` 등)의 스타일 분기 일관성이 정상 유지되는지 동시 검증합니다.

defer: none

덱스 확인 포인트:
- `isGapCandidateInSegmentMove`가 참일 경우 무음 구간(Gap)으로 자막이 침범하는 시각적 피드백을 가려주기 위한 기존의 `nil` 반환 가드 계약은 파괴하지 않고 그대로 유지해야 세그먼트 이동 모드의 정합성이 안전하게 보존됩니다.
