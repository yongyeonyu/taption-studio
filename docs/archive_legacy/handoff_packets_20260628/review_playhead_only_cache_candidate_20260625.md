DEX_REVIEW_READY
역할: 한결 (Architecture & State Owner)
범위: Build 71 CPU first-pass dirty tree cache candidate audit
읽은 파일:
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [SubtitleFrameTrackView+Layout.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView+Layout.swift)
- [implementation_plan.md](file:///Users/u_mo_c/Documents/taption/implementation_plan.md)

결론:
보류 (DEFER). 시뮬레이터 CPU p95 지표(69.0)의 높은 환경 노이즈로 인해 official baseline 대비 신뢰성 있는 성능 비교가 불가능하므로, fresh-session baseline을 재구축하기 전까지는 새로운 성능 최적화 코드를 추가로 얹지 않고 격리해야 합니다.

findings:
1. **판단 근거**:
   - **설계 제약 조건 불충족**: `implementation_plan.md` 규칙에 따라 새 성능 후보를 반영하기 전에 'fresh real-iPad metric' 혹은 'fresh-session simulator baseline'을 먼저 확보하는 것이 선결 과제입니다.
   - **의존성 결합 차단 필요**: `visibleTimelineBlocks`와 `visibleBlockLayouts`가 `TimelineViewportLayout`에 의존하고 있어, 재생 중 플레이헤드 변동(`playheadContentX` 갱신)에 의해 layout 인스턴스가 계속 바뀌며 캐시가 매번 무효화되는 문제가 있습니다. 플레이헤드를 제외한 geometry 비교 키 분리 설계가 선행되어야 하며, 불완전한 상태에서 얹을 시 UI/UX 오작동(scroll-follow 시 갱신 누락 등)의 리스크가 큽니다.
2. **버릴 아이디어**:
   - **단순 layout 인스턴스 비교 캐싱**: 플레이헤드를 분리하지 않고 `layout == oldLayout`으로 단순 비교하는 캐싱은 재생 틱마다 무조건 캐시 미스를 유발하므로 무의미합니다.

defer:
실시간 플레이헤드 동기화 흐름에서의 cache invalidation 세부 튜닝은 Baseline 재확립 및 실기기 프로파일링 데이터 확보 시점까지 보류합니다.

덱스 확인 포인트:
- **최소 검증 게이트**:
  1. `xcrun simctl shutdown all` 또는 실기기 iPad를 통해 노이즈가 제거된 cooled baseline 수치 갱신.
  2. `SubtitleFrameTrackBlockCacheTests`에 `playheadContentX` 단독 변경 시 캐시 히트 검증 및 viewport/zoom 변경 시 즉각 무효화 검증 테스트 구현.
