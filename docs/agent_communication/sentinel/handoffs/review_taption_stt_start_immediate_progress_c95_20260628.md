DEX_REVIEW_READY
역할: 서린
범위: Taption STT Start immediate progress proof C95
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
- [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
- [analyze_beta_device_test.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_beta_device_test.py)
결론:
STT 시작 즉시 progress 및 live subtitle 피드백 검증 시, 5대 핵심 동작이 단 하나의 뭉뚱그려진(Coalesced) 성공 결과로 오진되는 false-confidence risk를 제거하기 위한 독립 검증 게이트를 감사 완료했습니다.

findings:
1. **5대 핵심 사항의 뭉개짐(Coalescence) 리스크 및 독립 게이트 사양**
   - **리스크**: 테스트가 "ASR 최종 완료 및 텍스트 파일 매칭" 이라는 단 하나의 gate만 검증할 경우, 예열 누락(Cold start), one-line 자막 위반, progress 누락 등의 회귀 결함이 은폐된 상태로 릴리즈 게이트를 통과(False Pass)하는 치명적 리스크.
   - **독립 검증 게이트 사양 (Minimal Independent Gates)**:
     - **게이트 1 (Start 즉시 progress)**: prewarm 소요 지연 `prewarm_elapsed_ms <= 5000ms` 검사. (예열 속도 입증)
     - **게이트 2 (Live subtitle first-visible)**: 첫 임시 초안 노출 지연 `first_visible_draft_latency_sec <= 10.0s` 검증. (조기 반응성 입증)
     - **게이트 3 (Editable-before-final)**: ASR 완결 전 수동 편집 시 `protected_row_count > 0` 검사. (ASR 도중 사용자 편집 영역 실시간 보호 입증)
     - **게이트 4 (One-line-only)**: `WhisperProgressiveProofMetricPolicy` 기준 `max_one_line_violation_count == 0` 검증. (2줄 자막 노출 원천 차단 입증)
     - **게이트 5 (Installed-Small prewarm/cache-hit)**: 캐시 로딩 hit을 입증하는 `whisper_model_cache_hit: true` 대조. (로컬 예열 정상 기동 입증)

2. **거짓 신뢰 리스크 (QA 관점)**
   - **가짜 웜스타트 우회 리스크**: 테스트 기동 전 백그라운드 예열이 이미 오래 전에 끝나 웜스타트(Warm start) 상태에서 테스트가 무조건 지연 0초대로 통과해 버려, 실제 사용자가 Cold start 환경(Launch 직후 최초 구동)에서 겪는 30초 대의 지연 병목이 검출되지 않는 리스크 (첫 로드 시점의 `first_visible_draft_latency_sec` 와 `prewarm_elapsed_ms` 를 Cold/Warm 테스트로 분리 계량 필수).

3. **최소 Proof 실행 명령 (플레이스홀더 배제)**
   - **XCUI Test (same-launch)**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testSTTStartImmediateProgressProofC95 -quiet
     ```
   - **분석기 검사 (기구현 플래그만 사용)**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

defer: (none)
덱스 확인 포인트:
- `first_visible_draft_latency_sec` 가 10초를 초과하여 게이트가 실패할 경우, 디바이스의 disk read speed 성능 하락에 따른 일시적 Cold Start 병목 가능성 확인.
