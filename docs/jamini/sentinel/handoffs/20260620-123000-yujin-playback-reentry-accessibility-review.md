DEX_REVIEW_READY
역할: 유진
범위: ios/TaptionUITests/TaptionUITests.swift, ios/Taption/UI/Release/EditorCanvasView+SubtitleSegmentEditMode.swift, ios/Taption/UI/Release/SubtitleFrameTrackView.swift
읽은 파일: ios/TaptionUITests/TaptionUITests.swift, ios/Taption/UI/Release/EditorCanvasView+SubtitleSegmentEditMode.swift, ios/Taption/UI/Release/SubtitleFrameTrackView.swift, ios/Taption/UI/Release/SegmentTimelineBlockView.swift, ios/Taption/UI/Release/SegmentTimelineBlockView+Gestures.swift
결론:
- timeline edit mode에서 playback 종료(또는 active editing 비활성화) 후 다시 직접 탭으로 편집에 재진입하는 최소 사용자 경로는 **Double Tap (더블 탭)**입니다.
- **접근성(Accessibility) 관점**: `SegmentTimelineBlockView`가 Accessibility Node Owner로서 편집 여부(`isTextEditing`)에 따라 트리 구조(child containment)를 동적으로 분기하며, VoiceOver 사용자가 타일을 활성화하면 `accessibilityAction`을 통해 단일 액션으로 편집에 직행할 수 있도록 구현되어 있습니다.

findings:
1. **편집 재진입을 위한 최소 사용자 경로 분석**
   - **동작 원리**: playback이 종료되면 active editing session 상태가 유실되어 `editingTimelineSubtitleID` 및 `activeEditingSegmentID`가 `nil`이 됩니다.
   - **이유**: `SegmentTimelineBlockView` 내부의 `shouldTransferEditingSessionOnSingleTap`이 `false`로 평가되기 때문입니다.
     ```swift
     var shouldTransferEditingSessionOnSingleTap: Bool {
         guard let activeEditingSegmentID else { return false } // playback 종료 시 nil이 되어 false 리턴
         return activeEditingSegmentID != block.segment.id
     }
     ```
   - **결과**: Single tap은 단순 선택(`onSelectSegment`) 및 기존 active session의 dismiss만 트리거하며, 편집 상태로의 재진입은 **Double Tap**(`onBeginTextEditing`)을 통해서만 처리되도록 `TimelineSegmentTapRecognizerOverlay` 및 `segmentDoubleTapEditingGesture`에 설계되어 있습니다.

2. **접근성(Accessibility) Owner 및 트리 구조 분석**
   - **Owner**: `SegmentTimelineBlockView`
   - **편집 여부에 따른 트리 구조 동적 변경**:
     - `isTextEditing == true`: `.accessibilityElement(children: .contain)`을 적용하여 하위 텍스트 입력 뷰(`field.subtitle_timeline_text.\(index)`)를 노출, 스크린 리더(VoiceOver)가 자막 텍스트 자체를 편집할 수 있게 접근성을 개방합니다.
     - `isTextEditing == false`: `.accessibilityElement(children: .ignore)`로 하위 뷰 탐색을 차단하고, 타일 자체(`tile.subtitle_segment.\(index)`)를 단일 노드로 노출시킵니다.
   - **접근성 숏컷 액션**: VoiceOver 활성화 시점에 `accessibilityAction` 클로저 내에서 즉각 `onBeginTextEditing(segment.id)`를 호출함으로써, 일반 더블 탭 시나리오와 대칭을 이루면서도 스크린 리더 사용자가 한 번의 활성화만으로 바로 텍스트 편집으로 재진입할 수 있도록 숏컷을 보장합니다.

defer:
- Playback 정지 상태와 재생 상태 간의 Focus transition이 dynamic하게 연동될 때, UI Test 상에서 `Double Tap` 제스처를 흉내 내는 `doubleTap()` API 호출이 iOS Simulator의 Main RunLoop 렌더링 딜레이로 인해 가끔 Single Tap 2회로 분리되어 테스트가 실패(flaky test)하는 유아이 자동화 리스크가 존재합니다. 테스트 코드 내에서는 `doubleTap()` 실행 전에 `RunLoop.current.run(until: ...)`을 통한 렌더링 동기화 대기를 주는 것이 좋습니다.

덱스 확인 포인트:
- `TimelineSegmentTapRecognizerOverlay`에서 UIKit 기반의 gesture recognizer를 활용하여 double-click과 single-click 간섭을 방지하고 있으나, VoiceOver가 활성화된 경우 UIKit 레벨의 interaction delegate가 스킵되거나 `.accessibilityAction` 클로저가 최우선 호출되므로, 실기기(iPad) VoiceOver 검증 시 해당 숏컷이 정상 바인딩되는지 덱스(Dex)의 최종 실기기 확인이 필요합니다.
