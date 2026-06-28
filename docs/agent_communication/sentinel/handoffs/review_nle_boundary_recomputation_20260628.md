DEX_REVIEW_READY
역할: 한결
범위: Taption NLE boundary recomputation summary after C90
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [optimize.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/optimize.md)
- [NLE_GOAL_PROTOCOL.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/NLE_GOAL_PROTOCOL.md)
결론:
최근 머지된 NLE C90 SnapCandidateCache 기반 하에서, 타임라인 드래그 반응성을 120Hz Cadence로 수호하고 I/O 병목을 예방하기 위한 NLE boundary recomputation summary 요약 레코드 설계 및 롤백 방안을 수립했습니다.

findings:
1. **NLE Boundary Recomputation Summary 아키텍처 및 필드 정의**
   - **구조**: resize/move 드래그 무브 중 매 틱마다 로깅을 남기는 per-move spam을 철저히 차단하고, 드래그 세션이 완결되는 최종 commit 시점에 단 1건의 `nle_boundary_recomputation_summary` 요약 레코드만 발행하는 구조.
   - **필수 로깅 필드 명세**:
     - `recomputation_trigger`: 재계산 유발 액션 (`resize_start`, `resize_end`, `move`).
     - `cache_hit_ratio`: 드래그 중 `SnapCandidateCache` 참조 적중 백분율.
     - `total_recomputation_count`: 세션 내 총 recalculation 횟수.
     - `average_recomputation_latency_ms`: 1회당 평균 지연 (target: <= 0.5ms).
     - `max_recomputation_latency_ms`: 최대 피크 지연 (target: <= 1.5ms).
     - `frame_drift_samples_p95`: 스냅 안착 시점의 프레임 오차 분포.
     - `boundary_overlap_prevented_count`: 드래그 도중 1프레임 겹침 오차나 반올림 충돌이 발생해 롤백 방어된 횟수.

2. **롤백(Rollback) 및 예외 복원력 설계**
   - 드래그 세션이 기동되는 터치 시점에 원본 자막 배열 및 프레임 경계 스냅샷 `originalSubtitlesBackup`을 트랜잭션 락 상태로 확보.
   - 드래그 실패, 임계값 이탈 또는 예외 발생(Touch Cancel) 시, 백업된 `originalSubtitlesBackup`으로 100% 롤백 처리하여 Undo/Redo 히스토리 체인의 오염을 완벽히 방지.

3. **반드시 피해야 할 넓은 범위 변경 (No-Touch Scope)**
   - **비권장 1**: `TimelineViewportState.swift` 및 `TimelineTrackpadGesturePolicy.swift` 내부 제스처 결정 트리나 좌표 매핑 메커니즘을 수정하는 시도.
   - **비권장 2**: 드래그 틱마다 SwiftUI 모델 갱신(`objectWillChange.send()`)을 동반하여 전체 뷰 계층의 hot-path invalidation을 강제하는 행위.

defer: (none)
덱스 확인 포인트:
- 드래그 종료 시점 요약 통계의 Dynamic Clear 트리거 배치 위치 확인.
- `SnapCandidateCache` 의 default grid snapping fallback 거동 검증을 위한 assertion test case 정의.
