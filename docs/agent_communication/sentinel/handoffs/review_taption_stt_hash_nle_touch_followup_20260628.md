DEX_REVIEW_READY
역할: 서린
범위: Taption STT exact edit hash proof and NLE/touch follow-up
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [optimize.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/optimize.md)
- [NLE_GOAL_PROTOCOL.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/NLE_GOAL_PROTOCOL.md)
- [ContentViewModel+WhisperProgressiveProof.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveProof.swift)
결론:
STT exact edit hash proof(텍스트 해시 매칭) 설계와 NLE 스냅 오차 계량 및 터치 드래그 요약 분석기 게이트의 후속 연동 방안을 진단하고 Accept/Defer Risk 및 최소 테스트 세트를 수립했습니다.

findings:
1. **exact edited-text/hash proof fields for progressive simulated user edit**
   - **내용**: 정적 카운터 `protected_row_count`만 검사하는 것은 백엔드가 사용자 편집본을 덮어써서 파괴한 것을 탐지할 수 없으므로, 텍스트 내용의 완전 무결성을 해시 레벨에서 assert하는 스키마를 수립.
   - **로그 필드 명세**:
     - `edited_segment_text`: 시뮬레이션된 사용자 편집 텍스트 본문.
     - `edited_segment_text_hash`: 사용자 편집 직후의 SHA-256 해시값.
     - `final_segment_text_hash`: progressive 추론이 모두 종료된 최종 completed 시점의 동일 자막 ID 텍스트 해시값.
   - **Accept Risk**: 다국어 캐릭터셋의 공백 정규화 차이로 오탐(False fail)이 발생할 수 있으나, 백엔드 ASR 디코더 침범을 철저히 막기 위해 채택 권장.
   - **Defer Risk**: 오디오 스트리밍 취소 시 생성되는 비정형 finalized 자막들의 해시 검증은 보류.

2. **NLE adjustment recomputation measurement after C90 SnapCandidateCache**
   - **내용**: `SnapCandidateCache` 첫 도입 후, 자막 바운더리 resize 시 발생할 수 있는 1프레임 미세 겹침 또는 반올림 프레임 오차를 감지하기 위해 드래그 중 매 recalculation 틱의 소요 시간(`boundary_adjustment_recalc_elapsed_ms`)과 오차량(`aligned_frame_drift_samples`)을 계량하는 슬라이스.
   - **Accept Risk**: 고빈도 드래그 중 연산 수집 오버헤드가 발생할 수 있으나, visual snap accuracy 증명을 위해 필수 채택.
   - **Defer Risk**: AV1 Transcode 오프셋 결합에 따른 프레임 지연 오차 보정은 NLE 레이아웃 마이그레이션 완료 후로 보류.

3. **touch drag-summary proof next step**
   - **내용**: onChanged move 스팸이 철저히 제거되었는지 확인하기 위해 무브 틱 수 대비 요약 로그 수가 0에 수렴하는 비율을 검사하고, 평균 지연 시간(`average_latency_ms <= 8.3ms` - 120HzCADENCE 준수)을 검사하는 게이트.
   - **Accept Risk**: 실기기 OS 백그라운드 지터로 인해 일시적으로 latency가 튈 위험이 있으나, Decoupling CADENCE 준수 입증을 위해 게이트화 채택.
   - **Defer Risk**: 멀티터치 제스처에 대한 latency tracking은 보류.

4. **최소 테스트 (Minimum Tests)**
   - **STT**: `SpeechRecognitionServiceTests` (해시 생성 유효성 및 ASR 세그먼트 매칭 유닛 테스트).
   - **NLE**: `SubtitleBoundarySnappingTests` (캐시를 통한 이진 탐색 스냅 정확도 및 오차 제로 assert).
   - **Touch**: `TimelineTrackpadGesturePolicyTests` (드래그 요약 로그가 onChanged 시점에 발생하지 않는지 assert 검증).

defer: (none)
덱스 확인 포인트:
- 해시 매칭 시 공백 정규화 처리 스킴 사전 도입 필요성 검토.
- `SnapCandidateCache` 캐시 갱신 주기와 timeline refresh frame rate(120Hz) 간의 분리도 확인.
