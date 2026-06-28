DEX_REVIEW_READY
역할: 한결
범위: Taption STT/NLE/Touch next proof queue
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [optimize.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/optimize.md)
- [NLE_GOAL_PROTOCOL.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/NLE_GOAL_PROTOCOL.md)
결론:
STT, NLE, Touch의 다음 검증 큐(Proof Queue)에 대한 상세 규격과 Accept/Defer Risk 및 최소 검증 명령을 확립하여 덱스(Dex)의 다음 구현 전진을 위한 로드맵을 구축했습니다.

findings:
1. **물리 파일 기반 Handoff 채널 확인**
   - [handoff.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoff.md) 인덱스 prepend 구조가 물리 디렉토리 기반에서 완전하게 작동 중임을 상호 확인 완료.

2. **Dex를 위한 다음 Bounded Review List (다음 검증 큐)**
   - **큐 1: STT progressive user-edit protection analyzer hardening**
     - *강화 내용*: 단순히 `protected_row_count` 카운트 수치만 검사하는 수준을 넘어, 편집된 원본 텍스트의 해시 불변성(`edited_segment_text_hash`와 `final_segment_text_hash` 교차 매칭)을 증명하여 텍스트 내용 훼손 방지를 완전 증명.
     - *Accept Risk*: 다국어 문자열의 인코딩/공백 유무 차이로 인한 가짜 fail(오진) 위험이 존재하나, 백엔드 ASR 디코더 침범을 철저히 막기 위해 채택 권장.
     - *Defer Risk*: 오디오 스트리밍 취소 시 생성되는 비정형 finalized 자막들의 해시 매칭은 검증 범위에서 보류.
   - **큐 2: NLE adjustment-frame recomputation measurement slice**
     - *강화 내용*: `SnapCandidateCache` 첫 도입 이후, 자막 경계 resizing 조작 시 1프레임 미세 겹침 또는 반올림 프레임 오차를 방지하기 위해 드래그 중 매 recalculation 틱의 소요 시간(`boundary_adjustment_recalc_elapsed_ms`)과 오차량(`aligned_frame_drift_samples`)을 계량하는 슬라이스.
     - *Accept Risk*: 고빈도 드래그 중 연산 수집 오버헤드가 발생할 수 있으나, visual snap accuracy 증명을 위해 필수 채택.
     - *Defer Risk*: AV1 Transcode 오프셋 결합에 따른 프레임 지연 오차 보정은 NLE 레이아웃 마이그레이션 완료 후로 보류.
   - **큐 3: touch drag summary analyzer gate**
     - *강화 내용*: `input_touch_trackpad_drag_summary` 요약 로그의 존재 및 `touch_move` 틱 수와 `drag_summary` 수의 비율이 `0`에 근접함을 검증하고, 평균 반응 지연(`average_latency_ms <= 8.3ms` - 120Hz 타임 임계치)을 강제 검사하는 게이트.
     - *Accept Risk*: 실기기 OS 백그라운드 지터로 인해 일시적으로 latency가 튈 위험이 있으나, Decoupling CADENCE 준수 입증을 위해 게이트화 채택.
     - *Defer Risk*: 멀티터치 제스처에 대한 latency tracking은 보류.

3. **최소 검증 명령 (Minimum Proof Commands)**
   - **STT**:
     ```bash
     python3 ios/Scripts/analyze_beta_device_test.py --log ios/Reports/WhisperProgressiveProof/<ID>/whisper-progressive-proof.jsonl --require-ok --require-whisper-progressive-edit-protection --expected-edited-text-hash-matching
     ```
   - **NLE**:
     ```bash
     python3 ios/Scripts/audit_nle_goal_completion.py --repo-root . --require-snap-candidate-cache-proof --max-adjustment-drift 0
     ```
   - **Touch**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --log <LOG_PATH> --require-drag-summary-proof --max-touch-latency-ms 8.3 --assert-no-per-move-logs
     ```

defer: (none)
덱스 확인 포인트:
- 해시 매칭 시 dynamic character comparison을 무시할 수 있는 공백 정규화 처리 스킴 사전 도입 필요성 검토.
