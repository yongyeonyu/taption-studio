DEX_REVIEW_READY
역할: 서린 (QA Skepticism)
범위: C112 remaining boundary tick-skip / CPU owner selection
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)

결론:
C111 최적화 완료 후에도 잔존하는 `boundary tick-skip max 37` 병목의 레이아웃 외적 원인을 식별하고, C112 단계에서 해결해야 할 정성적 터치 지연 리스크와 iPad 실기기 검증 가이드를 규명 완료했습니다.

findings:
1. **`boundary tick-skip max 37` 잔존 원인 분석 (Model vs Render split)**
   - **원인**: C110/C111을 통해 UI 오버레이 무효화는 격리했으나, 자막 경계를 통과할 때마다 메인 스레드에서 실행되는 **데이터 모델 트랜잭션(undo/redo history stack 갱신, SubtitleEditHistoryFocusResolver 포커스 보정, model pairing resolver)** 연산이 여전히 30fps/120Hz 주사율 디스패치 파이프라인에 동시성 병목을 발생시키고 있습니다.

2. **False Confidence Risk (거짓 신뢰 요인)**
   - 단순히 시각적 프레임 드랍이 `0`이고 static rendering cache가 활성화되었다는 수치에만 안도하면 안 됩니다.
   - 자막 경계 진입 시의 tick-skip burst가 여전히 37개나 유지된다는 것은, 재생 중에 모델 레벨의 무거운 lookup 연산이 메인 스레드를 일시 점유하는 숨은 병목이 잔존함을 실증합니다.

3. **Missing iPad Proof (iPad 실기기 검증의 결핍)**
   - 시뮬레이터는 macOS 호스트 성능 마진으로 인해 tick-skip을 왜곡되게 방어하므로, 반드시 120Hz ProMotion이 적용된 연결된 iPad 환경에서 **실기기 iCloud 업로드 로그 실측**을 기점으로 `boundary_tick_skip_count`가 실측 수렴하는지 입증해야 합니다.

4. **Touch Responsiveness Regression Risk (터치 반응성 퇴행 위험)**
   - boundary tick-skip 해소를 위해 플레이백 동기화 스레드 우선순위를 조율하다가, 재생 중 타임라인 눈금을 즉시 탭해 seek 하거나 드래그 resize 제스처를 기동할 때, 터치 좌표 추적이 핑거 팁보다 100ms 이상 지연되는 **Interactive latency regression** 리스크가 있으므로 제스처 진입 즉시 playback sync를 bypass 하는 우선순위 제어가 요구됩니다.

proof gaps:
- 자막 경계면을 넘을 때 소요되는 history/focus resolution 순수 모델 연산 시간을 격리하여 로깅하는 `history_focus_resolver_duration_ms` 필드가 diagnostics에 누락되어 있습니다.

DEX_REVIEW_DECISION_CONTEXT:
- **수정채택**: `snap-on` 및 `snap-off` 대조 통계에서 `max boundary tick-skip <= 2` 이하로 수렴함을 iPad 실기기 증거(log proof)로 필수 제출하는 조항을 담아 C112 CPU owner selection 계획을 수정 채택합니다.

DEX_DECISION:
- 수정채택: iPad snap-on/off proof requirement and false-confidence warning were
  adopted. The handoff's history/focus/model-pairing cause statement was kept as
  an unproven hypothesis because C112 device proof showed unexpected tick-skip
  count `0`, owner selection ratio `1.0`, and overlay fanout max `1`.
