DEX_REVIEW_READY
역할: 서린 (QA Skepticism)
범위: C111 QA skepticism packet
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)

결론:
C111(snap-on CPU reducer) 최적화 도입 시 유발될 수 있는 스냅 정밀도 퇴행(snapping latency regression) 및 데이터 수치 왜곡 리스크를 예방하기 위한 QA skepticism 검토를 완료했습니다.

findings:
1. **False Confidence Risk (거짓 신뢰 요인)**
   - **단순 입력률 제한의 함정**: 드래그/스냅 중의 CPU 부하를 경감하기 위해 단순히 터치 입력 스로틀링이나 UI 갱신 주기를 조급하게 억제하면, 분석기 카운트 상으로는 연산 횟수가 격감하여 성능이 개선된 것처럼 보입니다.
   - **체감 성능 퇴행**: 실제로는 drag preview 반응속도가 굼뜨고 버벅이며 스냅 경계선에 접근했을 때 자석 효과로 딱 붙는 스냅 감도(snap latency)가 둔화되어, visual jittering 및 resize 미세 컨트롤이 불가능해지는 처참한 회귀를 낳습니다. 입력 조율이 아닌 렌더 계산 다이어트(StyledSubtitleTextView 등의 Text layout profiling)가 동반되어야 가짜 최적화 위험을 피합니다.

2. **Missing Proof (누락된 증거 지표)**
   - snap-on 상황의 드래그 성능 개선 인과관계를 입증하기 위해 아래 diagnostics 수치가 분석 지표에 누락되어 있습니다:
     - `touch_move_publish_rate_hz` (초당 터치 발행 갱신율)
     - `snap_candidate_lookup_duration_ms` (눈금/자막 경계 스냅 연산 탐색 시간)
     - `coalesced_touch_event_ratio` (UI 제스처 터치 이벤트 coalescing 수율)
   - 이 지표들이 `analyze_device_timeline_log.py`에서 p95 CPU 수치와 결합 분석되어야 정성적 터치 반응성이 훼손되지 않았음을 수학적으로 입증할 수 있습니다.

3. **Handoff Completeness (Handoff 완결성 요건)**
   - **Snap-on vs Off 대조 실측**: 덱스(Codex)의 완료 인도물(Handoff Ledger)은 단순히 드래그 시 p95 CPU가 하락했다는 결론 외에, magnetic snap-on 과 snap-off 조건 각각에 대해 dense subtitle segment fixture(48개 이상의 조밀 자막 환경)에서 획득한 p95 수치를 대조 명시해야 합니다.
   - **Play vs Drag context 격리**: 일반 playback 재생 시의 CPU 갱신 모델과 드래그 interactive 제스처 시의 CPU 갱신 모델이 혼합되지 않고 격리 검증되었음을 명확히 기술해야 완결성을 가집니다.

defer: (none)
덱스 확인 포인트:
- snap-on CPU 최적화 시, `TimelineTrackpadGesturePolicy` 내의 touch move 이벤트를 단순 드롭하는 방식 대신 OS 수준의 coalesced/predicted touch API를 활용하여 120Hz 주사율의 선명한 핑거 팔로잉 감도(Low-Latency)를 필히 고정해야 합니다.
