DEX_REVIEW_READY
역할: 서린
범위: playhead scrub highlight + portrait trackpad bottom line
읽은 파일:
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
- [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)
- [ContentViewModel+PlaybackTimeline.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift)
- [TimelineTrackpadView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineTrackpadView.swift)
- [VideoTimelinePanels.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoTimelinePanels.swift)

결론:
1. **하이라이트 갱신 오너**: 플레이헤드 스크럽/재생 중 `activeSubtitleID`는 계산된 프로퍼티(`activeSubtitlePresentation`)를 거쳐 `PlaybackSubtitleSync.resolvedActiveSubtitleID`에서 실시간 연산되며, `selectedSubtitleID`는 `ContentViewModel+Playback.swift` 내의 `syncPlaybackActiveSubtitleIfNeeded(currentFrame:)` 및 `syncTimelineNavigationSelection(targetFrame:allowEdgeFallback:)`을 통해 직접 대입 갱신됩니다.
2. **세로모드 터치위젯 하단 회색선 오너 후보**: 터치위젯 하단선을 포함한 외곽 테두리는 `VideoTimelinePanels.swift` 의 `touchWidgetArea` 내부 `.overlay`에서 그리는 `Rectangle().strokeBorder(touchWidgetBorder)`가 주된 소유자(Owner)이며, 보조적으로 `TimelineTrackpadView.swift` 내부의 `showsBorder` 분기 오버레이가 존재합니다.

findings:
1. **플레이헤드 이동 중 하이라이트(active/selected ID) 갱신 경로**
   - **activeSubtitleID (실시간 렌더링용)**:
     - `ContentViewModel.swift` (L950-L966): `activeSubtitlePresentation` 계산 프로퍼티에서 `resolvedActiveSubtitleID(using:)`를 호출합니다.
     - `resolvedActiveSubtitleID` 내부에서는 `PlaybackSubtitleSync.resolvedActiveSubtitleID(...)`를 사용하여 현재 프레임(`videoState.currentFrame`)과 매치되는 자막 세그먼트를 뷰 상태 마다 reactive하게 도출합니다.
   - **selectedSubtitleID (자막 선택 및 포커스용)**:
     - `ContentViewModel+PlaybackTimeline.swift` 의 `scrubWaveform` 및 `scrubTimelineNavigation` 제스처 처리기에서 플레이헤드 위치를 프리뷰(`previewTimelinePosition`)할 때마다 `syncPlaybackActiveSubtitleIfNeeded(currentFrame:)`가 호출됩니다.
     - `ContentViewModel+Playback.swift:L343-380` 에 정의된 `syncPlaybackActiveSubtitleIfNeeded(currentFrame:)`는 `timelineState`를 바탕으로 현재 프레임에 해당하는 자막 ID를 해석하고 `selectedSubtitleID = selectionID`로 동기화합니다.
     - 또한, 스크럽 드래그가 완료(`finished == true`)되거나 sync 옵션이 켜져 있을 때 `syncTimelineNavigationSelection(targetFrame:allowEdgeFallback:)`가 명시적으로 실행되어 최종 `selectedSubtitleID`를 못박아줍니다.

2. **세로모드 터치위젯 하단 회색선 렌더링 경로**
   - **주요 오너 (VideoTimelinePanels.swift)**:
     - `VideoTimelinePanels.swift:L587-594`의 `touchWidgetArea` 빌더 마지막 단에서 `.overlay(alignment: .topLeading)`을 사용하여 `!shouldHideLandscapeEditingBoundary` (즉, 세로모드 전체 뷰 및 일반 타임라인 뷰) 조건일 때 `Rectangle().strokeBorder(touchWidgetBorder, lineWidth: 1)`를 전체 터치위젯 탭 프레임 크기에 맞춰 스트로크합니다.
     - 이 오버레이 경계선의 아랫부분이 세로모드 터치위젯 최하단의 회색 테두리선으로 나타나게 됩니다.
   - **서브 오너 (TimelineTrackpadView.swift)**:
     - `TimelineTrackpadView.swift:L143-148` 내부에서 `showsBorder` 변수가 `true`인 경우, `Rectangle().stroke(touchWidgetBorder, lineWidth: 1)`를 오버레이합니다.
     - 단, `VideoTimelinePanels.swift:L376`의 호출부에서 `showsBorder: false`로 주입하고 있으므로, 현재 활성화된 하단 회색선은 `VideoTimelinePanels.swift` 측의 overlay가 소유하고 관리합니다.

defer: none

덱스 확인 포인트:
1. **자막 포커스 스터터링 예방**: 스크럽 프리뷰 도중 자막 리스트(Editor Panel)가 요동치는 현상을 방지하기 위해 `syncSelectionDuringPreview` 플래그 및 드래그 제스처 진행 여부에 따라 선택 갱신 주기(Debounce)를 별도로 조율할 것인지 검증 필요.
2. **하단 구분선 커스터마이징**: 만약 전체 테두리 대신 하단 회색선만 남기고 싶다면, `VideoTimelinePanels.swift:L589`에서 `Rectangle().strokeBorder(...)`를 제거하고 하단에만 선을 긋는 `Rectangle().frame(height: 1)` 형태의 단방향 라인 뷰로 대체하면 간단하게 정돈됩니다.
