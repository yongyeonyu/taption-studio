DEX_REVIEW_READY
역할: 서린
범위: iPad portrait/landscape subtitle-frame sync and lower-left L-handle touch priority
읽은 파일:
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift)
- [WaveformPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/WaveformPanelView.swift)
- [EditorWidgetLayoutHandleView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorWidgetLayoutHandleView.swift)
- [VideoPlayerPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoPlayerPanelView.swift)
- [EditorCanvasView+Widgets.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Widgets.swift)

결론:
1. **자막 동기화(Drift) 현상**: 자막 트랙(`SubtitleFrameTrackView`)은 자막 연장 길이(`inferredTotalFrames`)를 포함하여 `totalFrames` 분모를 늘려서 그리는 반면, 웨이브폼(`WaveformPanelView`)은 고정된 `timelineTotalFrames`를 분모로 사용하여 두 뷰포트 간의 `xPosition` 스케일 불일치 및 가로축 Drift 왜곡이 발생합니다.
2. **L-핸들 힛테스트 소실 현상**: 비디오 구역 좌하단에 오프셋 배치되는 L-핸들(`EditorLayoutSplitHandleLayer`)과 비디오 패널 좌하단 구석에 배치되는 시간/프레임 위젯(`PlaybackPositionBadgeView`)의 터치 타겟 영역이 물리적으로 중첩되어, 위젯의 버튼 액션이 L-핸들의 드래그 제스처를 가로챕니다.

findings:
1. ** frame-to-x 불일치 유발 경로**
   - **자막 트랙 계산식**: `SubtitleFrameTrackView.swift:L56`에서 `totalFrames` 계산 시 `context.timelineTotalFrames`와 `inferredTotalFrames(for: displaySubtitles, fps: fps)`의 최댓값을 적용합니다.
   - **웨이브폼 계산식**: `WaveformPanelView.swift:L30`에서는 단순 `max(timelineTotalFrames, 1)`을 적용합니다.
   - **결과**: 동일한 뷰포트 오프셋(`contentOffsetX`)을 바인딩하고 있음에도 불구하고, 자막이 비디오 길이를 초과하여 연장될 경우 자막 트랙의 `contentWidth / totalFrames` 단위 픽셀 크기가 작아집니다. 이로 인해 자막 블록들이 웨이브폼 파형에 비해 좌측으로 점차 쏠리는 스케일 왜곡(Drift)이 발생합니다.

2. **L-핸들 및 시간/프레임 위젯 힛테스트 충돌 경로**
   - **L-핸들 좌표**: `EditorWidgetLayoutHandleView.swift`의 `cornerHandleView`가 비디오의 좌측 하단 경계인 `(videoPlayerMinX, videoPlayerMaxY - 30)`에 마운트되어 드래그 입력을 받습니다.
   - **시간/프레임 위젯 좌표**: `VideoPlayerPanelView.swift:L241-254`의 `.overlay(alignment: .bottomLeading)`에 `PlaybackPositionBadgeView`가 버튼 형태로 배치되어 탭 제스처를 수신합니다.
   - **충돌 원인**: 30x30pt 크기의 L-핸들과 112x34pt의 시간/프레임 위젯이 비디오 좌하단 모퉁이에서 크게 중첩됩니다. ZStack 레이어 상 L-핸들(`EditorLayoutSplitHandleLayer`)이 높은 zIndex(160)를 가지더라도, 하위 비디오 패널에 포함된 SwiftUI `Button`이 자체적인 제스처 우선권을 가져가거나 Responder Chain 단에서 드래그 동작(`cornerDragGesture`)의 이벤트를 흡수하여 L-핸들 조작이 씹히고 프레임 이동 팝업이 오발 트리거됩니다.

defer: none

덱스 확인 포인트:
1. **자막 동기화**: `timelineTotalFrames` 관리 책임을 단일 뷰포트 상태 혹은 `ContentViewModel` 수준에서 완전히 일관되게 동기화(자막 연장 발생 시 timelineTotalFrames 자체를 글로벌하게 업데이트)하도록 통합하는 것을 제안합니다.
2. **L-핸들 힛테스트**: L-핸들의 드래그 제스처에 `highPriorityGesture`를 강제 부여하여 하위 오버레이 버튼보다 우선권을 보장하게 하거나, `LShapeHandle` 주변 터치 슬롭 감지 범위를 조절하고 ZStack 레이어 정합성을 확보할 것을 권장합니다.
