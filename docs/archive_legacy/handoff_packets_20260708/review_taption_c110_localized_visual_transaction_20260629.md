DEX_REVIEW_READY
역할: 서린 (QA Skepticism)
범위: C110 localized boundary visual transaction QA skepticism only
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)

결론:
C110(자막 경계 통과 시 국소화된 visual transaction 및 비디오 플레이어 렌더링 무효화 분리) 최적화 도입 전, SwiftUI 렌더링 연쇄 무효화 방지와 스냅 정밀도 수호를 위한 QA skepticism 검토를 완료했습니다.

findings:
1. **Whole-surface videoState invalidation 차단 (Video vs Subtitle Separation)**
   - **리스크**: 자막 경계면을 지나면서 `activeSubtitleID`가 갱신될 때, 상위 `ContentViewModel`이 관리하는 `videoState` 전체가 redraw 대상이 되어 비디오 플레이어 패널(`VideoPlayerPanelView`)을 포함한 전체 에디터가 연쇄 무효화(invalidation)될 수 있습니다.
   - **해결**: 비디오 렌더러는 자막 활성 상태 변수 갱신에 전혀 영향받지 않도록 videoState 의존도를 물리적으로 분리하고, Equatable 가드를 보강하여 boundary crossing 시 비디오 패널 무효화 횟수를 완전히 **`0`**으로 격리 차단해야 합니다.

2. **Active-highlight Local Transaction Proof (Pinpoint Invalidation)**
   - **리스크**: 자막 활성/비활성 색상 변경 시 타임라인 상의 수많은 정적 자막 세그먼트와 크롬 오버레이들이 매번 함께 바디 재평가를 거치게 됩니다.
   - **해결**: active 자막 전이 시, 오직 전이 대상이 되는 2개의 자막 셀(직전 active, 신규 active)만 pinpoint로 렌더링 무효화를 겪고, 나머지 90여 개의 정적 자막들은 SwiftUI body 평가에서 완벽히 배제됨을 런타임 추적 로그로 증명(Proof)해야 합니다.

3. **display_fps=120 및 C108/C109 정합성 수호**
   - 국소화 처리를 진행하느라 playhead visual line의 120Hz 주사율 모션이 저해되거나, C108 경계 timing transaction 로그 및 C109 drag-scrub bypass(편집 드래그 시 최적화 무력화) 상태가 변색되지 않아야 합니다.

4. **Snap-on/off iPad Proof 정합성 보존**
   - 자막 드래그 resize 시 자막 경계와 눈금 스냅(`SubtitleBoundarySnapping`) 계산은 런타임에 50ms 미만으로 지연 없이 즉시 반영되어야 하며, local transaction 가드가 스냅 반응성을 무디게(flicker/slip) 만들어서는 안 됩니다.

proof gaps:
- 경계면 전환 시 비디오 플레이어 뷰의 body 재계산이 완전히 억제되었는지를 런타임에 정량 측정할 수 있는 `video_panel_body_evaluation_count` 등의 diagnostics 로깅 필드가 누락되어 있어 입증의 공백이 존재합니다.

open risk:
- localized transition 적용 시, SwiftUI의 비동기 상태 전달 순서 차이로 인해 재생 중에는 active 자막 하이라이트 테두리가 갱신되는데 정작 NLE 캔버스의 스크롤 보정이 1프레임 늦게 따라가는 시각적 타이밍 불일치(Desync Jitter) 리스크가 존재합니다.

DEX_REVIEW_DECISION_CONTEXT:
- **수정채택**: `VideoPlayerPanelView`의 완전 격리 및 2개 segment pinpoint invalidation 증거를 verification plan에 필수 포함하는 조건으로 최적화 구현을 수정 채택합니다.
