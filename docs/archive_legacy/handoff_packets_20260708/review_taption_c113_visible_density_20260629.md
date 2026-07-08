DEX_REVIEW_READY
역할: 서린 (QA Skepticism)
범위: C113 visible-density primitive pressure owner selection
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)

결론:
C113(화면 내 자막 밀도 및 정적 렌더링 프리미티브 부하 감쇄) 최적화 도입 전, 눈금선/배경 그리드 및 외곽 자막 생략 시 유발될 수 있는 visual blink(반짝임) 리스크와 정량적 성능 지표 갭을 식별 완료했습니다.

findings:
1. **정적 프리미티브 부하 및 지표 갭 (Static Primitive Pressure)**
   - **리스크**: 뷰포트 내의 외곽 자막을 필터링하더라도, 타임라인 배경 그리드나 수백 개의 자석 스냅 눈금선(`Ruler tick lines`)이 매 프레임 불필요하게 redraw 연산을 거치며 메인 스레드 렌더링에 부담을 주게 됩니다.
   - **해결**: 초당 정적 요소 그리기 횟수를 세는 `static_primitive_draw_count` 및 화면 내 최대 자막 조밀도를 뜻하는 `visible_density_max` 진단 필드를 분석기 스키마에 보강하여, 렌더링 다이어트의 정량적 인과관계를 입증해야 합니다.

2. **Retained Geometry 좌표 정합성 보존 (Blink & Jump Prevention)**
   - 뷰포트 외곽 자막을 동적으로 drop/hide 처리할 때, scroll-offset 보정값과 layout update 주기가 어긋나면 자막 블록이 경계부에서 순간적으로 blinking(깜빡임)하거나 제스처 resize 중 너비가 튀는(Layout Jump) 결함이 유발됩니다. 
   - 뷰포트 경계 계산 오차가 상시 **`0.0px`**로 통제되고, 최소 너비 규칙 위반(`min_width_violation_count = 0`) 가드가 완벽히 충족됨을 실시간 좌표계 상에서 정밀 입증해야 합니다.

3. **Dynamic Overlay Layer 격리성 강화 (Layer Separation)**
   - 플레이헤드, active 테두리 등 동적 영역 무효화가 정적 배경 프리미티브(Grid, static segment cells)에 렌더 트리 상에서 dirty 전이를 일으키지 않도록 SwiftUI 뷰 레이어 오너십을 완전히 쪼개야 합니다.

4. **iPad Proof Completeness (인수 정량 조건)**
   - **실기기 AC**: 120Hz ProMotion iPad 실기기 상에서 자막 96개 조밀 배치 조건(`visible_density_max` = 96)으로 재생할 때, `display_fps_max = 120.0`, `dropped_video_frames_total = 0` 및 **p95 CPU 점유율이 80% 이하**로 확연히 경감됨을 iCloud 로그 분석 결과로 확보해야만 완결성을 가집니다.

proof gaps:
- 타임라인 배경 눈금 및 격자선 렌더링에 소요되는 순수 CPU/GPU 드로잉 점유율을 추적하는 `static_grid_render_duration_ms` 필드가 진단 도구에 부재하여, 최적화 기여도를 세부 격리 입증하기 어렵습니다.

DEX_REVIEW_DECISION_CONTEXT:
- **수정채택**: 눈금선/배경 그리드의 캐싱 처리 및 자막 96개 dense 조건 하에서의 p95 CPU p95 <= 80% iPad 실기기 검증을 완결 요건으로 삼아 C113 최적화 설계를 수정 채택합니다.
