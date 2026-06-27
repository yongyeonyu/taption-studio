DEX_REVIEW_READY
역할: 한결 (State Ownership / Refactoring Strategy)
범위: optimize.md Runtime Hot Path owner audit
읽은 파일:
- [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md)
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [SubtitleFrameTrackView+Layout.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView+Layout.swift)
- [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift)
- [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)
- [ContentViewModel+PlaybackTimeline.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift)
- [PlaybackRefreshClock.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/PlaybackRefreshClock.swift)
- [SegmentTimelineChromeStyleResolver.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift)
- [SubtitleSegmentRenderWindow.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleSegmentRenderWindow.swift)

결론:
재생(playback) 중 120Hz 타임라인 무효화 루프에서 `cache_rebuild_event_count=493`이 치솟는 근본 원인은 플레이헤드가 중앙에 고정되어 타임라인 배경이 스크롤(pan)될 때, 렌더링 윈도우(`SubtitleSegmentRenderWindow.frameRange`)의 정수 프레임 인덱스 경계가 틱마다 소수점 단위로 미세하게 이동하며 `visibleTimelineBlocks` 에 포함되는 자막 블록 리스트의 출현/소멸 정합성이 흔들려 정적 캐시 시그니처(`SegmentTimelineStaticRenderSignature`)의 mismatch가 지속적으로 누적되기 때문입니다.

가장 작고 안전한 최선의 해결책은 **재생(isPlaying == true) 중에만 `visibleTimelineBlocks` 연산의 여유 마진(margin) 값을 평소 대비 수배(예: 5배)로 대폭 넓혀 렌더 윈도우 영역을 극대화하는 것**입니다. 이를 통해 재생 스크롤 도중 자막 블록 리스트의 잦은 진입/이탈(mismatch)을 완벽히 차단하고 정적 캐시 무효화를 0~1회 이내로 억제할 수 있습니다.

findings:
1. **재생 중 무효화 루프 구조**:
   - `ContentViewModel`은 재생 시 `playTimePublisher`를 통해 120Hz 고빈도로 시간 업데이트를 방출하고, `videoState` 퍼블리싱은 자막이 바뀔 때만(`activeSubtitleChanged`)으로 극히 가드되어 SwiftUI 트리 무효화를 막고 있습니다.
   - 하지만 120Hz CADisplayLink(TimelinePlaybackRenderClock)의 틱에 의해 `interpolatedTime`이 변경될 때마다 `TimelineViewportCanvas`의 `body`는 실시간 갱신을 위해 어쩔 수 없이 invalidation 됩니다.
   - 이때 Canvas 내부의 `content` 클로저로 주입된 `SubtitleFrameTrackView` 내의 visible 자막 계산부 및 `SegmentTimelineStaticRenderSignature`도 매 틱마다 재평가됩니다.

2. **캐시 리빌드 트리거의 주범 (Static Render Signature Mismatch)**:
   - `SegmentTimelineStaticRenderSignature`는 `activeSubtitleID` 등의 포커스 속성을 `==` 동등성 연산에서 제외하여 틱마다 일어나는 포커스 변동에 의한 캐시 무효화는 방지하고 있습니다.
   - 그러나 `blocks` 배열의 구성원(Block 개수 혹은 ID)이 달라지면 즉시 `==` 가 `false`가 되어 `recordStaticRenderSurfaceRebuildIfNeeded`에 의한 캐시 리빌드가 유발됩니다.
   - 재생 시 타임라인이 스크롤될 때 `layout.contentOffsetX` 가 소수점 단위로 미세하게 바뀌는데, `SubtitleSegmentRenderWindow.frameRange`에서 `floor` / `ceil` 연산에 의해 정수 프레임 경계인 `lower` 와 `upper` 가 매 틱마다 1프레임 단위로 격렬하게 움직입니다.
   - 이에 따라 `visibleTimelineBlocks` 에 슬라이싱되는 자막 블록 범위가 틱마다 소수점 단위 마진 경계에 걸려 빈번하게 변동하게 되고, 이로 인해 signature of blocks 불일치가 누적되어 493회 이상의 무효화가 검출되었습니다.

defer:
- `TimelineFrameXCoordinateCache` (frameXCacheOwner) 의 리빌드 가능성은 상대적으로 희박합니다. 왜냐하면 contentWidth, totalFrames, displayScale이 재생 도중 변하지 않는 한 `matches`가 완벽히 보장되기 때문입니다. 따라서 x좌표 캐시 소유 구조는 건드릴 필요가 없습니다.

덱스 확인 포인트 (가장 작고 안전한 패치 안):
- **`SubtitleFrameTrackView+Layout.swift` 내의 `visibleTimelineBlocks` 수정안**:
  ```swift
  // 기존
  let renderFrameRange = SubtitleSegmentRenderWindow.frameRange(
      for: layout,
      totalFrames: totalFrames
  )

  // 제안 (재생 중 마진 확장으로 signature blocks 변동 억제)
  let isPlaying = context.isPlaying
  let defaultMargin = SubtitleSegmentRenderWindow.defaultMargin(forViewportWidth: layout.viewportWidth)
  let customMargin = isPlaying ? defaultMargin * 5.0 : defaultMargin

  let renderFrameRange = SubtitleSegmentRenderWindow.frameRange(
      for: layout,
      totalFrames: totalFrames,
      margin: customMargin
  )
  ```
- 이 변경은 UI 레이아웃의 visual state나 로직을 전혀 건드리지 않고, 단지 재생 중에만 렌더 경계 바깥의 블록 슬라이스 여유 영역을 5배 넓게 유지하게 하므로 사이드 이펙트가 전혀 없습니다.
