DEX_REVIEW_READY
역할: 한결
범위: P1/P4 visible block derived-array cache review
읽은 파일: [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)

결론:
`SubtitleFrameTrackView`의 `TimelineViewportCanvas` 내부 렌더 루프에서 playhead-only tick 시의 무의미한 배열 필터링/할당을 막기 위해 파생 배열 캐시(`visibleBlocks/Layouts`)를 도입하는 계획은 CPU 오버헤드 감소에 효과적입니다. 그러나 **(1) 자막 경계선 드래그/이동 중 렌더 프리뷰가 화면에 굳어버리는(Freeze) 현상**, **(2) 다이아몬드 핸들 갱신 시 터치 판정 영역(Hit Target) 불일치**, **(3) 재생 시 스크롤 오프셋 변화 감지 누락** 등의 False-Confidence 리스크를 포함하므로, 엄격한 시그니처 무효화(Invalidation) 스키마 하에서만 조건부 허용되어야 합니다.

findings:
1. **현재 렌더 패스 오버헤드**:
   - `TimelineViewportCanvas`의 `content` 클로저 내에서 매번 `visibleTimelineBlocks` 및 `.map` 연산(visibleBlockLayouts)이 호출됩니다.
   - 플레이헤드만 미세 이동하여 화면이 갱신되는 `playhead-only tick` 상황에서도 자막 목록 및 오프셋 변화가 없는데 불필요한 GC 할당과 연산이 지속 발생합니다.
2. **구조 리스크 (Structural Risks)**:
   - **드래그 프리뷰 업데이트 프리즈**: 자막 조정 제스처 도중 `boundaryDragPreviewFrameRanges`나 `displayFrameRanges`가 실시간 변동될 때, 캐시 무효화 시그니처가 이를 제대로 감지하지 못하면 드래그 중인 자막 크기가 실시간 갱신되지 않고 멈추는 버그가 유발됩니다.
   - **다이아몬드/에지 히트 타겟(Hit Target) 불일치**: 다이아몬드 가시성(`showsStartDiamond`)과 visual 에지 위치가 캐시된 레이아웃 데이터에 의해 구 버전(stale)으로 갱신 보류될 경우, 화면 상의 기하 에지와 제스처 타겟 좌표가 불일치하여 터치 반응이 씹히는 오작동이 나타납니다.
   - **재생 중 스크롤 오프셋 미세오차 감지 실패**: 플레이헤드를 추적하여 타임라인이 자동 스크롤될 때 `contentOffsetX`의 부동소수점 오차로 인해 캐시 무효화가 누락되면, 스크롤되는 배경 파형 대비 자막 블록들이 화면 한구석에 달라붙은 채 고정되는 렌더 미스매치가 발생합니다.

defer (허용 범위 및 Invalidation 조건):
- **허용 범위**: 오직 `contentOffsetX`, `viewportWidth`, `zoomState`, `blocks`의 데이터 해시, `attachedDiamondHandleKeys`, `activeBoundaryDragKey/FrameRanges`, `editingSubtitleID`가 100% 동일하고, 오직 `playhead.currentFrame` 등 플레이헤드 렌더 관련 값만 변경되는 경우에 한해서만 파생 배열 연산을 건너뛰는(Cache Hit) 설계를 허용합니다.

덱스 확인 포인트 (Must-run/QA 검증 최소 게이트 4개):
1. **Drag-to-Resize Visual Update Test**: L/R 자막 경계 드래그 시 자막 크기(`visualWidth`)가 캐시 락 없이 실시간으로 매 프레임 정밀하게 갱신되는지 확인.
2. **Playhead Follow Autoscroll Position Test**: 재생 중 타임라인이 자동 스크롤될 때, 룰러/파형 대비 자막 블록들이 오프셋 싱크 밀림 현상 없이 일치되어 이동하는지 검증.
3. **Diamond Handle Tab Hit Target Test**: 다이아몬드 핸들 가시성이 갱신된 직후, 탭 터치 좌표 판정이 캐시 오염 없이 즉시 갱신되어 정상 반응하는지 검증.
4. **State Undo/Redo Cache Flushing Test**: 에디터 Undo/Redo 수행 직후, 이전 캐시가 완전히 무효화되어 롤백된 자막 크기와 기하 정보가 화면에 지연 없이 반영되는지 확인.
