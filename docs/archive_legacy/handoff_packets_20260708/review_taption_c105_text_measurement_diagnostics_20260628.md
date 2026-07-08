DEX_REVIEW_READY
역할: 서린 (QA Skepticism)
범위: C105 NLE text measurement diagnostics QA packet only
읽은 파일:
- [TimelinePlayheadView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelinePlayheadView.swift)
- [StyledSubtitleTextView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/StyledSubtitleTextView.swift)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)

결론:
C105(off-main text measurement / playback CPU 방어) 최적화 도입 전, 검증 파이프라인에서 발생할 수 있는 텍스트 레이아웃 연산의 False Confidence 요인과 누락 진단 지표(Diagnostics Gaps)를 사전 검토 완료했습니다.

findings:
1. **False Confidence Risk (거짓 신뢰 요인)**
   - **Playhead vs Segment 분리**: 현재 `TimelinePlayheadView`에는 재생 중 playhead widget의 가로폭 측정을 동결하는 `PlayheadSubtitleMeasurementPolicy.acceptsWidthMeasurement` 및 단위 테스트가 구현되어 있습니다.
   - **위험**: 그러나 실제 재생 스크롤 시 화면에 끊임없이 진입하는 개별 자막 블록(`StyledSubtitleTextView`)의 `AttributedString` 가로폭 계산 및 라인 측정은 여전히 Main Thread에서 매번 실시간으로 연산되고 있을 가능성이 높습니다. 플레이헤드 위젯 크기 측정만 동결하고 "텍스트 측정 부하를 해결했다"고 선언할 경우, 스크롤 진입 자막 텍스트 연산 병목이 은폐되는 False Confidence가 발생합니다.

2. **Missing Proof Fields (누락 증거 필드)**
   - CPU Peak의 주원인인 텍스트 측정 연산의 실시간 통계를 추적하기 위해 아래 필드들이 diagnostics(로그)에 누락되어 있습니다:
     - `text_layout_measure_count_per_second` (초당 텍스트 측정 횟수)
     - `text_layout_measure_total_ms` (텍스트 측정이 소요한 총 시간)
     - `off_main_text_measure_cache_hit_rate` (백그라운드/캐시 히트율)
   - 이 진단 수치가 `timeline_render_packet_sample` 등의 로그 스키마에 심어져야만 오프메인 연산 도입 전후의 CPU p95 개선 정량 효과를 정합성 있게 입증할 수 있습니다.

3. **Analyzer Gate Gaps (분석기 게이트 갭)**
   - 현재 `analyze_device_timeline_log.py`에는 텍스트 레이아웃 계산에 따른 Main Thread 지연(10ms 이상 Main-thread stall)을 직접 추적하여 경고(ValidationError)를 뱉는 게이트 가드가 부재합니다. 
   - 텍스트 측정 횟수 및 병목 시간이 한계를 초과할 시 분석기가 직접 Validation Fail을 트리거하는 Assertion Guard가 보강되어야 합니다.

4. **Handoff Completeness (Handoff 완결성)**
   - 덱스(Codex)가 C105를 본격 구현할 때, `StyledSubtitleTextView` 내의 `measuredLineWidths` 계산을 백그라운드로 온전히 오프로딩하고 캐싱하는 구체적 Seam 설계가 `ACTION_ITEMS.md` 및 개발 문서에 반영되어야 완료 인도가 가능합니다.

defer: (none)
덱스 확인 포인트:
- C105 텍스트 측정 최적화 시, `StyledSubtitleTextView`에서 발생하는 실시간 텍스트 레이아웃 측정을 `nonisolated` 혹은 background Task로 격리하고 캐싱하기 위한 런타임 지표(`text_layout_measure_count`) 설계가 선행되어야 함을 알려드립니다.
