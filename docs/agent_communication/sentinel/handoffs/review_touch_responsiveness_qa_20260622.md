DEX_REVIEW_READY
역할: 서린 (QA / False-Confidence / Fixture Truth)
범위: touch responsiveness changed files
읽은 파일:
- [TimelineTrackpadView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineTrackpadView.swift)
- [TimelineTrackpadTouchSurface.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift)
- [TimelineTrackpadGesturePolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift)
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
- [ContentViewModel+PlaybackTimeline.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift)
- [EditorCanvasView+NormalTimelineNavigation.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/NormalMode/EditorCanvasView+NormalTimelineNavigation.swift)
- [TimelinePlayheadView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelinePlayheadView.swift)
- [TimelineTrackpadGesturePolicyTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/TimelineTrackpadGesturePolicyTests.swift)
- [ContentViewModelTests+Edit.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+Edit.swift)

결론:
- 메인 타겟 및 테스트 타겟 빌드를 로컬에서 확인한 결과 컴파일 경고나 오류가 전혀 존재하지 않으며, 신규 추가된 단위 테스트(`timelineScrubCanDeferSelectionUntilCommit` 및 `playheadHandleSmallHorizontalIntentStartsDirectPlayheadDrag` 등)도 완벽히 통과합니다.
- 패치는 SwiftUI 무효화 격리 및 이벤트 병합을 통해 터치 반응성을 획기적으로 향상시키나, 임계값 하향에 따른 미세 터치 오판정 위험 및 드래그 중 자막 선택 비동기(Split)에 따른 일시적 시각 고정 현상 등 소수의 False-Confidence 요인이 내포되어 있습니다.

findings:
1. **UIKit CALayer 터치 포인트 렌더링 검토**
   - `@State touchPoints` 바인딩을 제거하고 `TimelineTrackpadUIView` 내에서 `CAShapeLayer`를 추가/삭제하는 형태로 렌더링 방식을 격리했습니다.
   - `CATransaction.setDisableActions(true)` 처리를 통해 레이어 프레임 변경 시 발생하는 0.25초의 기본 암시적 애니메이션(Implicit Animation) 딜레이를 완벽히 억제하여 즉각적인 터치 반응성을 구현했습니다.
   - `layoutSubviews()` 오버라이드 내에서 `updateTouchPointLayers`를 재호출하도록 설계하여, 디바이스 회전이나 스플릿 뷰 크기 변경 시에도 레이어 좌표 오차가 누적되지 않도록 예방했습니다.
2. **드래그 판단 임계값 하향에 따른 오판정 위험 (Threshold Minimization)**
   - `playheadHandleHorizontalTranslationThreshold`가 6으로, `playheadAxisArbitrationThreshold`가 4로 각각 크게 하향되었습니다.
   - 손가락의 미세한 흔들림이나 정밀한 탭 동작(Tap gesture) 시 의도치 않게 수평 드래그나 Slice 상태로 전환(Misclassification)될 리스크가 상존합니다. 실제 기기 사용 시 오판정이 잦다면 가로 8, 축 판정 6 정도로 미세 조율이 필요할 수 있습니다.
3. **글로벌 캔버스 프리뷰/커밋 분리에 따른 시각적 갭 (Selection Deferring)**
   - `syncSelectionDuringPreview`가 false일 때 드래그 진행 중에는 자막 행 하이라이트가 동기화되지 않고 이전 위치에 멈춰 있다가, 드래그가 완전히 릴리즈(Commit)되는 시점에만 자막 포커스가 점프하듯 업데이트됩니다.
   - 이는 스크러빙 연산 속도를 대폭 높이지만, 사용자가 드래그 중에 "자막 편집기가 현재 재생헤드 위치와 따로 논다"고 순간적으로 버그처럼 느낄 수 있는 시각적 회귀(Interaction Clarity Gap)를 유발할 수 있습니다.
4. **Scrub 로깅 및 중복 이벤트 병합 (Coalescing)**
   - 스크러빙 진행 중 중복 프레임 틱을 거르고 세션 시작/끝에만 `logEditorInteractionTrace`를 호출하여 메인 스레드 디스크 I/O 병목을 해결했습니다.
   - 단, 이로 인해 세부 프레임 궤적이 로그 패키지에서 생략되므로, 향후 재생헤드 오프셋 정밀도 버그 분석 시 진단 정보 부족 리스크가 존재합니다.

defer:
- (없음)

덱스 확인 포인트:
- 드래그 도중 자막 하이라이트 행 선택을 지연시키는 처리(`syncSelectionDuringPreview = false`)가 가져오는 성능 이점 대비, 실시간 자막 리스트 이동 부재가 사용자 경험에 미치는 위화감을 수용 가능한 수준으로 판단하는지 최종 UX 정합성 검토를 권장합니다.
- 축 Arbitration 판단 임계값 `4`가 물리 기기(특히 거친 손가락 터치)에서 오동작을 일으키지 않는지 TestFlight 실기기 검증 시 중점 모니터링이 필요합니다.
