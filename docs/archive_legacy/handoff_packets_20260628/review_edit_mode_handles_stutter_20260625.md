DEX_REVIEW_READY
역할: 한결 (Architecture & State Owner)
범위: edit-mode handle parity and SwiftUI UI stutter triage
읽은 파일:
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [TimelineDiamondHandleView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineDiamondHandleView.swift)
- [SubtitleSegmentEditingPresentationPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleSegmentEditingPresentationPolicy.swift)
- [TaptionLogs-20260625-182726.txt](file:///Users/u_mo_c/Library/Mobile%20Documents/iCloud~com~taption~app/Documents/TaptionLogs/TaptionLogs-20260625-182726.txt)

결론:
편집모드 진입/해제 시점의 대규모 SwiftUI 뷰 트리 파괴/재생성 구조와 편집모드 시 극도로 좁아지는 터치 타겟이 UI stutter 및 조작 불편함의 근본 원인입니다.

findings:
1. **터치 타겟 축소 구조 (TimelineDiamondHandleView.swift)**: 일반모드에서는 핸들(화살표/다이아몬드)의 터치 타겟 너비가 `72pt` (52pt + 20pt 여유)인 반면, 편집모드(`preservesKeyboardOnTouch == true`)에서는 자막 텍스트 필드 영역 침범 방지를 위해 `16pt` (화살표 너비 12pt + 4pt)로 대폭 축소되어 조작 정밀도가 극도로 떨어집니다.
2. **SwiftUI 뷰 재빌드 스톰 (SubtitleFrameTrackView.swift)**: 편집모드 활성 여부(`preservesKeyboardOnTouch`)에 따라 세그먼트 바디의 `.id`가 `editing`과 `normal`로 스위칭되어, 모드 전환 시 모든 가시 세그먼트의 `SegmentTimelineBlockView`가 통째로 Deinit/Init되며 UI 끊김(stutter)을 유발합니다.
3. **경량화 후보 (SubtitleFrameTrackView.swift)**:
   - **ID 스위칭 제거**: 세그먼트 뷰의 `.id`를 `segmentID` 고정값으로 단일화하고 내부 갱신은 `@Binding` 또는 state 전파로 처리하여 뷰 파괴를 방지합니다.
   - **타겟 너비 가변화/조율**: 편집모드에서도 사용성의 마지노선(예: 32pt 내외)을 보장하도록 최소 터치 타겟 영역을 동적으로 조정하거나 overlay 패널로 분리합니다.

defer:
실기기 터치 감도 측정 및 Metal Boundary Chrome 전환 시의 draw ticks 분석은 다음 패치 검증 단계로 보류합니다.

덱스 확인 포인트:
- 모드 전환 시 `.id` 변경으로 인한 뷰 트리 재생성 스톰 방지 적용 검토.
- 편집모드 시 16pt 터치 타겟을 유연하게 확장하는 hitTest 영역 보완 여부 결정.
