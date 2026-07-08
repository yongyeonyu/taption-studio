DEX_REVIEW_READY
역할: 서린 (QA Skepticism)
범위: C106 overlay layer ownership QA packet only
읽은 파일:
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [SegmentTimelineChromeStyleResolver.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/SegmentTimelineChromeStyleResolver.swift)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)

결론:
C106(timeline overlay layer ownership 분리) 최적화 도입 전, 플레이헤드/오버레이 업데이트가 정적 자막 세그먼트 노드들의 렌더링 무효화(Invalidation)를 불필요하게 연쇄 촉발하는 구조적 병목 요인과 진단 지표 갭을 식별하였습니다.

findings:
1. **재생 중 자막 노드 연쇄 무효화 구조 (Invalidation Hot-path)**
   - `SubtitleFrameTrackView` 바디 내의 `ZStack` 레벨에 정적 자막 레이어(`SubtitleSegmentTrackCanvasLayer`)와 실시간 동적 레이어(플레이헤드 tail, dynamic fill, time widget, snap feedback 등)가 혼재되어 있습니다.
   - `context.playTimePublisher`를 구독하여 재생 위치(Obs. FPS = 30Hz)가 바뀔 때마다 상위 컨테이너 뷰(`SubtitleFrameTrackView`) 전체가 redraw 대상이 됩니다.
   - 이때 Canvas 레이어는 Equatable 캐싱으로 실제 그리기 연산이 스킵되더라도, ZStack 내부의 수많은 개별 자막 셀들(`SegmentTimelineBlockView`, `SegmentTimelineChromeOverlayView` 등)은 매 프레임마다 SwiftUI 뷰 계통 상에서 무효화(invalidate) 및 바디 재평가를 받게 되어 CPU 레이아웃 연산 누적을 유발합니다.

2. **False Confidence Risk (거짓 신뢰 요인)**
   - Canvas 레이어의 `.equatable()` 선언에만 안주하여 "동적 드로잉 병목을 잡았다"고 오인할 수 있습니다.
   - 실질적으로는 동적 오버레이(Playhead, Tail)의 잦은 프레임 갱신 연산이 정적 자막 뷰 노드들의 바디 재계산과 뒤섞여 있어, SwiftUI의 레이아웃 무력화 부담이 여전히 Main thread에 가중됩니다.

3. **Missing Proof Fields & Analyzer Gaps (누락 필드 및 분석기 갭)**
   - 자막 세그먼트의 불필요한 연쇄 갱신을 탐지하기 위해 `subtitle_segment_body_evaluation_count` (세그먼트 뷰 바디 평가 수)나 `static_vs_dynamic_invalidation_ratio` 같은 성능 통계 지표가 존재하지 않습니다.
   - 이로 인해 오버레이 갱신이 자막 노드를 얼마나 무효화시키고 있는지 데이터로 추적할 수 없는 분석기 게이트 갭이 있습니다.

defer: (none)
덱스 확인 포인트:
- C106 레이어 오너십 최적화 적용 시, 스크롤/재생 진행에 따라 매 틱마다 변하는 동적 오버레이 요소를 정적 자막 배경 뷰 계층에서 완전히 격리해야 합니다. 
- 플레이헤드 및 tail 렌더러만 독립된 sub-view struct로 분리하여 `playTimePublisher`를 따로 구독하게 설계해야, 재생 중 정적 자막 세그먼트 노드의 무효화 횟수를 완전히 `0`으로 통제할 수 있습니다.
