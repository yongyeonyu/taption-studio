DEX_REVIEW_READY
역할: 서린
범위: Taption STT exact edit hash proof and NLE/touch follow-up
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [optimize.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/optimize.md)
- [NLE_GOAL_PROTOCOL.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/NLE_GOAL_PROTOCOL.md)
- [ContentViewModel+WhisperProgressiveProof.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveProof.swift)
결론:
STT 점진적 추론 시의 exact edit hash proof(텍스트 해시 매칭) 설계와 NLE 스냅 오차 계량 및 터치 드래그 요약 분석기 게이트의 후속 연동 방안을 진단하고 리스크를 검토했습니다.

findings:
1. **STT Exact Edit Hash Proof 세부 설계**
   - **필요성**: 정적 카운터 `protected_row_count`만 검사하는 것으로는 백엔드가 사용자 편집본을 덮어써서 파괴한 것을 탐지할 수 없습니다. 텍스트 내용의 완전 무결성을 해시 레벨에서 assert하는 스키마가 필수적입니다.
   - **로그 필드 명세**:
     - `edited_segment_text_hash`: 사용자 편집 시뮬레이션 직후 `edited_segment_text`의 SHA-256 해시값.
     - `final_segment_text_hash`: progressive 추론이 모두 종료된 최종 completed 시점의 동일 자막 ID 텍스트 해시값.
   - **분석기 게이트 조건**: `analyze_beta_device_test.py`에서 두 해시값이 100% 매칭되는지 assert하며, 불일치 시 `failures.append("whisper_progressive_edit_protection_text_broken")`를 뿜도록 처리.

2. **NLE 후속 작업: Recalculation Drift 계량**
   - **내용**: `SnapCandidateCache` 첫 도입 후, 자막 바운더리 resize 시 발생할 수 있는 1프레임 미세 겹침 또는 반올림 프레임 오차를 감지하기 위해 드래그 중 매 recalculation 틱의 소요 시간(`boundary_adjustment_recalc_elapsed_ms`)과 오차량(`aligned_frame_drift_samples`)을 계량하는 슬라이스.
   - **검증**: `aligned_frame_drift_samples` 오차가 0을 유지하는지 분석기 게이트를 연동.

3. **Touch 후속 작업: Drag Summary Analyzer Gate**
   - **내용**: onChanged move 스팸이 철저히 제거되었는지 확인하기 위해 무브 틱 수 대비 요약 로그 수가 0에 수렴하는 비율을 검사하고, 평균 지연 시간(`average_latency_ms <= 8.3ms` - 120HzCADENCE 준수)을 검사하는 게이트.
   - **검증**: `average_latency_ms <= 8.3ms` 및 per-move logging count가 0 임을 강제하는 게이트 연동.

defer: (none)
덱스 확인 포인트:
- 해시 매칭 시 공백 정규화 처리 스킴 사전 도입 필요성 검토.
- `SnapCandidateCache` 캐시 갱신 주기와 timeline refresh frame rate(120Hz) 간의 분리도 확인.
