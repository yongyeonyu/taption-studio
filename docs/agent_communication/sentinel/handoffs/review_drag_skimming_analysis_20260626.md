DEX_REVIEW_READY
역할: 유진 (Editor Workflow / Interaction Clarity)
범위: optimize.md Final Cut Pro-style drag skimming owner audit
읽은 파일:
- [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md)
- [NLEDragSkimmingPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/NLEDragSkimmingPolicy.swift)
- [EditorCanvasView+NormalTimelineNavigation.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/NormalMode/EditorCanvasView+NormalTimelineNavigation.swift)
- [TimelineTrackpadView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineTrackpadView.swift)
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [ContentViewModel+SubtitleDrag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift)

결론:
Final Cut Pro 스타일의 고속 드래그 스키밍(Drag Skimming) 계약을 완수하기 위해 현재 구현에서 보완 및 리스크 격리가 필요한 핵심 포인트들을 도출했습니다. 가장 핵심적인 리스크는 **자막 이동(Segment Move) 및 경계 조정(Boundary Drag) 중 `subtitles = rows` 업데이트가 매 틱마다 발행되어 드래그 도중 불필요한 Document Mutation, Autosave, Undo 기록이 대량으로 누적되는 점**입니다.

이를 해결하기 위해 드래그 진행 중에는 뷰 레벨의 임시 Preview State(예: `activeDragPreviewFrame` 또는 별도의 임시 `dragPreviewSubtitles`)로만 UI를 즉시 렌더링하고, 실제 문서 갱신과 Undo 스택 기록은 드래그가 끝나는 `finish` 시점에만 1회 호출되도록 봉인해야 합니다.

findings:
1. **X-to-frame cache / direct mapping 정합성**:
   - `TimelineViewportLayout`은 프레임으로 x좌표를 구하는 `xPosition(frame:)` 호출 시 `frameXCache` O(1) 캐시를 참조합니다.
   - 반면 x좌표를 프레임으로 변환하는 `frame(atViewportX:totalFrames:)`는 캐시를 거치지 않고 선형 스케일 나눗셈 수식을 직접 사용하고 있습니다.
   - 스크러빙/드래그 시의 수식 불일치(float precision drift) 위험을 막기 위해, `TimelineFrameXCoordinateCache` 내부 혹은 헬퍼 구조에 역방향 룩업(binary search 혹은 direct frame-index division)을 통합하여 일관된 스케일 팩터를 보장해야 합니다.

2. **Drag Preview vs AVPlayer Seek Coalescing 로그 분리**:
   - 현재 visual preview 갱신을 의미하는 `activeTimelineScrubPreviewFrame` 변경과, `shouldSeek` 가 통과되어 실물 AVPlayer의 seek API가 타는 시점의 로그 구분이 미흡합니다.
   - 드래그 임시 visual 갱신은 120Hz CADisplayLink 주기에 싱크된 `"timeline_drag_preview_updated"` 로, AVPlayer의 exact/coalesced seek은 `"player_seek_performed"` 로 명확히 로그 필드를 분리하여 재생성 제약이 30fps 이하로 억제되고 있음을 실기기 분석 스크립트(`analyze_device_timeline_log.py`)에서 판별할 수 있게 해야 합니다.

3. **Drag 중 Document Mutation 0회 방지 구조**:
   - `ContentViewModel+SubtitleDrag.swift`를 보면 드래그 중인 `adjustSubtitleBoundary(segmentID:edge:targetFrame:)` 등에서 `subtitles = rows`를 직접 덮어쓰고 `registerSubtitleEdit(before: before)`를 틱 단위로 유발하고 있습니다.
   - 드래그 제스처가 유지되는 `onChanged` 주기 동안 `subtitles` 퍼블리셔 갱신을 완전히 격리하고, `timelineDragSession` 내부의 `previewSubtitles` 등의 임시 상태만 갱신한 뒤, 제스처가 끝나는 `onEnded` 단계에서 최종 `finishSubtitleBoundaryDrag` / `finishSubtitleSegmentMove` 로 단 1회 덮어쓰게 분리해야 규칙(0회 mutation)을 준수할 수 있습니다.

defer:
- `AllowsVADSnapping` 의 비활성화 우회 로직은 `NLEDragSkimmingPolicy.allowsVADSnapping` 가 반환한 `false` 결과가 `!allowsVADSnapping` (즉, `isTrackpadPlayheadScrub = true`) 형태로 `ContentViewModel`까지 올바르게 도달하고 있어 정상 작동하므로, 제스처 라우팅 변경은 Defer(유지)해도 안전합니다.

덱스 확인 포인트 (테스트 및 검증 전략):
- **단위 테스트 추가 (`ContentViewModelTests+DragSkimming.swift` 제안)**:
  - `test_drag_skimming_does_not_mutate_document_during_active_drag` 테스트를 신설하여, 드래그 제스처 중(`begin` -> 다수의 `update` 호출)에는 `undoStack.count`와 `autosaveTriggerCount`가 0으로 고정되고 `subtitles`에 text change/mutation이 전파되지 않음을 검증.
  - 드래그가 끝나는 `finish` 시점에 비로소 `undoStack.count`가 1 증가하고 `subtitles`가 최종 변경 값으로 commit 됨을 단언.
- **수정 대상 타깃 파일**:
  - `ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift`
  - `ios/Taption/UI/Release/TimelineTrackpadView.swift`
  - `ios/Taption/UI/Release/NormalMode/EditorCanvasView+NormalTimelineNavigation.swift`
