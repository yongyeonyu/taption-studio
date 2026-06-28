DEX_REVIEW_READY
역할: 한결
범위: Taption C99 NLE CPU/publisher hot-path support review
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [optimize.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/optimize.md)
- [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
- [FrameClockSync.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/FrameClockSync.swift)
- [PlaybackSubtitleSync.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/PlaybackSubtitleSync.swift)
결론:
dense 자막 재생 시의 CPU p95 peak를 낮추기 위해, per-frame publisher 갱신 병목 분석, widget sync 최소 패치 Seam 및 실기기 검증 필수 analyzer 필드와 false-confidence 방지 가드 감사를 완료했습니다.

findings:
1. **(1) 남은 per-frame/publisher/update work 후보 (Remaining Hot-path Work)**
   - **Playhead UI Widget updates**: 재생 프레임 틱마다 timecode/frame 위젯의 텍스트 노드가 SwiftUI `@Published` 로 매 틱 redraw 됨 (120Hz/60Hz 렌더 낭비 유발). -> 10Hz(100ms) 쓰로틀링(Throttling) 및 UIKit UILabel/CATextLayer 직접 바인딩 Seam 도입 필요.
   - **Viewport Geometry recalculation**: playback head 위치 동기화를 위해 SwiftUI `GeometryReader` 연산이 매 프레임마다 trigger되어 메인 스레드 레이아웃 리플로우(Reflow)를 가중시킴.

2. **(2) Playhead frame/time widget sync와 touch responsiveness를 해치지 않는 최소 patch 후보 1개**
   - **제안 (Min-Patch Seam)**: **Timecode Widget UIKit Direct Transition Seam**
     - [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift) 내의 플레이헤드 timecode 갱신을 SwiftUI `@Published` 바인딩에서 배제하고, CoreAnimation/UIKit UILabel에 직접 시간 텍스트를 인젝션. 동시에 터치 이벤트 발생 시점에는 clock sync timer를 즉각 pause 시켜 touch responsiveness를 120Hz급으로 유지하는 무결성 패치.

3. **(3) Connected-iPad proof에서 반드시 봐야 할 analyzer fields**
   - `nle_playback_hitch_rate_ms_per_second` (평균 햅틱/렌더 지연율: 목표 <= 5.0ms/s)
   - `playback_p95_cpu_usage_pct` (최고 CPU 부하: 목표 <= 30.0%)
   - `max_tick_render_latency_ms` (프레임 렌더 최대 지연: 목표 <= 8.3ms)

4. **(4) False-Confidence Risk (거짓 신뢰 리스크)**
   - **가짜 low-CPU 오진 리스크**: 자막이 전혀 없는 빈 Gap 구간을 재생하는 동안 p95 CPU 지표가 낮게 왜곡 측정되어 검증 게이트를 통과해버리는 리스크.
   - **방어**: timeline 내에 200개 이상의 조밀한 자막이 들어찬 구간에서 재생되었음을 입증하는 `dense_nle_cadence_proof` 필드 및 `active_subtitle_density_per_min >= 40` 검증 식을 결합 검사.

defer: (none)
덱스 확인 포인트:
- CATextLayer 직접 주입 시의 localization(다국어 지원) 문자열 렌더 레이아웃 깨짐 현상 사전 차단 점검.
