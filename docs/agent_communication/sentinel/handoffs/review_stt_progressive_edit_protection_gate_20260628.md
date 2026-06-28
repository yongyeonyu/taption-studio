DEX_REVIEW_READY
역할: 서린
범위: Taption STT progressive edit-protection analyzer gate
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
- [run_whisper_progressive_device_proof.sh](file:///Users/u_mo_c/Documents/taption/ios/Scripts/run_whisper_progressive_device_proof.sh)
- [ContentViewModel+WhisperProgressiveProof.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveProof.swift)
결론:
점진적 STT(ASR) 구동 중 사용자 편집 드래프트가 덮어씌워지지 않도록 보호하는 edit-protection 검증 조건(analyzer gate)을 수립하고, 정적 카운트 조작 및 타이밍 경합으로 인한 거짓 신뢰 리스크 분석을 완료했습니다.

findings:
1. **Existing Proof JSONL Event 및 Field 명칭**
   - **이벤트 1**: `whisper_progressive_proof_user_edit_simulated`
     - *주요 필드*: `segment_id`, `window_sequence`, `protected_row_count`, `edit_elapsed_ms`, `status` ("ok").
   - **이벤트 2**: `whisper_progressive_review_snapshot`
     - *주요 필드*: `window_sequence`, `progress_fraction`, `subtitle_count`, `protected_row_count`, `is_final`.
   - **이벤트 3**: `whisper_progressive_proof_completed`
     - *주요 field*: `snapshot_count`, `protected_row_count`, `subtitle_count`, `elapsed_sec`, `status` ("ok").

2. **Analyzer Pass/Fail 조건 (Draft Overwrite Protection Gate)**
   - **Pass 조건**:
     - `whisper_progressive_proof_user_edit_simulated` 이벤트의 status가 `"ok"`일 것.
     - 수동 편집 시뮬레이션 시점(`window_sequence == N`) 이후의 모든 `whisper_progressive_review_snapshot` 및 최종 `whisper_progressive_proof_completed` 레코드에서 `protected_row_count >= 1`을 계속 유지할 것.
     - 최종 completion 자막 세그먼트 리스트 중, 편집 대상이었던 `segment_id` 의 텍스트 접미사에 `" owner edit"`가 누락 없이 온전히 보존되어 있을 것 (내용 수준의 불변성 확보).
   - **Fail 조건**:
     - 시뮬레이션 시점 이후 snapshot에서 `protected_row_count`가 0으로 떨어지거나, 대상 세그먼트의 텍스트가 ASR 디코더 출력으로 강제 덮어쓰여 피드백된 경우.

3. **iPad Proof Command (실기기 검증 명령)**
   - **실기기 테스트 러너 구동**:
     ```bash
     cd ios && DEVICE_ID="4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E" Scripts/run_whisper_progressive_device_proof.sh
     ```
   - **분석기 게이트 검증 연동**:
     ```bash
     python3 ios/Scripts/analyze_beta_device_test.py --log ios/Reports/WhisperProgressiveProof/<RUN_ID>/whisper-progressive-proof-<RUN_ID>.jsonl --require-ok --min-subtitle-count 10
     ```

4. **거짓 신뢰 리스크 (False-Confidence Risks)**
   - **껍데기 카운트 리스크**: 실제 ASR 백엔드가 progressive update를 수행할 때 사용자 편집본을 덮어써서 파괴했음에도, 단순히 `protected_row_count` 정적 카운터만 `1`로 박혀 있는 통계적 가짜 통과 리스크. (최종 텍스트 내용의 `" owner edit"` 매칭 assert 강제가 해결책)
   - **경합 타이밍 회피 리스크**: ASR 추론 스레드가 완전히 종료된 시점 근방에서 수동 편집이 시뮬레이션되어, 실시간 ASR 진행 도중의 Overwrite 락 갱신 정합성 테스트가 무용해지는 현상.
   - **방어**: 수동 편집 시뮬레이션 시점을 ASR 가동 중간 지점(예: `progress_fraction` 약 0.5 또는 `window_sequence == 2`)에 강제 발생시켜, 후속 ASR 진행 중에도 덮어쓰기가 확실히 방지되는지 스트레스 검증 필요.

defer: (none)
덱스 확인 포인트:
- `ContentViewModel+WhisperProgressiveProof.swift` L440의 `updateSubtitleText` 가 실제로 ASR 백엔드 디코더 엔진 내부의 스레드 락을 확실히 획득한 상태에서 동작하도록 보장하는지 확인.
