DEX_REVIEW_READY
역할: 한결
범위: Taption NLE boundary recomputation summary after C90
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [optimize.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/optimize.md)
- [NLE_GOAL_PROTOCOL.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/NLE_GOAL_PROTOCOL.md)
- [ContentViewModel+SubtitleDrag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift)
- [SubtitleBoundaryDragging.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleBoundaryDragging.swift)
결론:
C90 SnapCandidateCache 머지 이후, 드래그 시 per-move log spam을 차단하고 120Hz visual cadence를 수호하기 위해 1개 드래그 세션당 1건의 `nle_boundary_recomputation_summary` 요약 로그를 발행하는 패치 설계 및 검증 계획을 수립했습니다.

findings:
1. **정확한 소유 파일 및 함수 (Exact Owner Files & Functions)**
   - **연산 유틸 및 스냅 계산**:
     - [SubtitleBoundaryDragging.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleBoundaryDragging.swift#L205)의 `SubtitleBoundaryAdjustment.adjustedRows` (경계 오프셋/스냅 판단 진입점).
   - **제스처 상호작용 및 세션 제어**:
     - [ContentViewModel+SubtitleDrag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift#L6)의 `beginSubtitleBoundaryDrag` (드래그 기동 및 original 백업본 락).
     - [L242](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift#L242)의 `adjustSubtitleBoundary` (드래그 무브 중 매 틱 호출되어 adjustment 수행 및 캐시 lookup 통계 수집).
     - [L187](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift#L187)의 `finishSubtitleBoundaryDrag` (드래그 세션 최종 종료 시 요약 로그 `nle_boundary_recomputation_summary` 발행 및 세션 초기화).
     - [L236](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift#L236)의 `cancelSubtitleBoundaryDrag` (드래그 취소 시 백업본으로 subtitles 롤백 및 세션 초기화).

2. **필드 목록 (Field List)**
   - `nle_boundary_recomputation_summary` 이벤트 내 수집 필드:
     - `recomputation_trigger`: 재계산 동작명 (`boundary_resize` or `segment_move`).
     - `total_recomputation_count`: 드래그 세션 내 총 recalculation 틱 횟수.
     - `cache_hit_ratio`: 드래그 중 `SnapCandidateCache` 참조 적중률 (적중 횟수 / 총 횟수).
     - `average_recomputation_latency_ms`: 1회 recalculation 당 평균 소요 시간 (ms).
     - `max_recomputation_latency_ms`: 최대 peak 소요 시간 (ms). (임계값 1.5ms 이하 권장)
     - `frame_drift_samples_p95`: 스냅 보정 결과와 실제 컷 경계 간의 프레임 오차 분포.
     - `boundary_overlap_prevented_count`: 드래그 도중 자막 간 1프레임 겹침이나 반올림 충돌이 발생해 보정/롤백 방어된 횟수.
     - `swiftui_publish_event_count`: 드래그 진행 중 SwiftUI invalidation 발생 횟수 (NLE 설계 상 `0` 보장).

3. **분석기 및 테스트 훅 (Analyzer/Test Hooks)**
   - **분석기 훅**: `ios/Scripts/analyze_device_timeline_log.py` 내에 `nle_boundary_recomputation_summary` 파싱 룰 추가. `--require-boundary-recomputation-proof` 및 `--max-recomputation-latency-ms 1.5` 인자 검증.
   - **테스트 훅**: `SubtitleBoundaryAdjustmentTests` (유닛 테스트 상에서 50틱 드래그 adjustment 발생 후 summary 내 average_latency_ms <= 0.5ms 체크).

4. **허용 및 보류 리스크 (Accept/Defer Risks)**
   - **Accept Risk**: 실기기 백그라운드 스케줄러 지터(발열 등)로 인해 max 지연이 1.5ms를 초과해 가짜 fail이 발생할 수 있으나, visual cadence 안정을 입증하기 위해 엄격한 게이트로 채택.
   - **Defer Risk**: 3개 이상의 다중 선택 세그먼트 동시 이동(`finishSubtitleSelectionMove`) 시 발생하는 dynamic layout recalculation 지연 요약은 보류.

5. **최소 iPad 및 기본 검증 (Minimum iPad/Basic Proof)**
   - **Basic Proof**: simulator focused unit/build test 통과 확인.
   - **iPad Proof**: 연결된 실기기에서 `dense-nle-snap-on` 시나리오 구동 후, `automation-latest.jsonl` 내 `average_recomputation_latency_ms <= 0.5ms` 및 `swiftui_publish_event_count == 0` 입증.

defer: (none)
덱스 확인 포인트:
- 드래그 cancel 발생 시 `cancelSubtitleBoundaryDrag` 에서 model 백업본을 롤백(Rollback) 시키는 타이밍에 undo stack 등록이 안전하게 무시되는지 점검.
