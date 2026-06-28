DEX_REVIEW_READY
역할: 서린
범위: Taption combined STT prewarm and touch drag proof
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
- [BetaDeviceTestRunner.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/test/BetaDeviceTestRunner.swift)
- [analyze_device_timeline_log.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py)
결론:
백그라운드 STT 예열(Prewarm)과 타임라인 드래그 제스처 병렬 실행 시 반응성 게이트를 입증하는 결합 검증 인수(Criteria) 및 릴리즈 게이트(Release-Gate) 통과 체크리스트를 정립했습니다.

findings:
1. **결합 지연 게이트 검증 기준 (Combined Latency Criteria)**
   - **시간 중첩 확인**: `prewarm_started` 와 `prewarm_completed` 윈도우 내에 `input_touch_trackpad_drag_summary` 가 시작 및 완결되어 타임스탬프 윈도우 상에서 중첩이 확인되어야 함.
   - **반응 지연 게이트**:
     - 드래그 요약의 `average_latency_ms <= 8.3ms` 만족 여부.
     - 드래그 요약의 `max_latency_ms <= 16.7ms` 만족 여부.
     - 모델 예열 자체의 `prewarm_elapsed_ms <= 5000ms` 만족 여부.

2. **거짓 신뢰 리스크 (False-Confidence Risks)**
   - **비병렬 웜업 통과 리스크**: 실기기 테스트 기동 시, 백그라운드 prewarm이 완전히 종료되어 리소스 점유가 끝난 직후(Warm 상태)에 터치 드래그가 뒤늦게 기동되어 병렬 리소스 경합 및 프레임 드롭(Hitch) 검증이 누락되었음에도 pass 판정하는 리스크.
   - **방어**: 두 타임라인 윈도우의 교집합 시간 크기가 최소 1.0초 이상 중첩됨을 파이썬 분석기에서 수학적으로 교차 대조해야 함.

3. **릴리즈 게이트 통과 체크리스트 (Release-Gate Completion Checklist)**
   - [ ] `SpeechRecognitionServiceTests` (Concurrent prewarm 로딩 격리 통과).
   - [ ] `TimelineTrackpadGesturePolicyTests` (드래그 요약 1회 생성 및 latency 통과).
   - [ ] `analyze_device_timeline_log.py` 내 중첩 구간 latency 수합 파서 작동 입증.
   - [ ] connected-iPad `prewarm-with-drag` 시나리오 실행 및 `/tmp/taption-automation-logs/latest.jsonl` 증거 파일 수합.

4. **최소 Proof 명령 (플레이스홀더 배제)**
   - **focused unit test**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/testWhisperModelPrewarmConcurrency -quiet
     ```
   - **iPad Run**:
     ```bash
     cd ios && DEVICE_ID="4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E" TEST_PLAN="prewarm-with-drag" Scripts/run_beta_device_test.sh
     ```
   - **정적 분석 (기구현 플래그만 적용)**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

defer: (none)
덱스 확인 포인트:
- 두 타임스탬프 중첩 계산 시 디바이스 local clock drift 오차 처리 스키마 점검.
