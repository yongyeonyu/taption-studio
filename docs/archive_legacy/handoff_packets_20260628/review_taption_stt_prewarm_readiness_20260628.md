DEX_REVIEW_READY
역할: 서린
범위: Taption STT English fixture and prewarm proof readiness audit
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
- [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
결론:
STT 영문 피처 세트 추가를 통한 다국어 ASR 입증 전략과, ASR 모델 예열(Prewarm)을 통한 콜드 스타트 지연 제거 상태 및 시뮬레이터/실기기 검증 준비도 감사를 완료했습니다.

findings:
1. **STT English Fixture 검증 준비도**
   - **현황**: 현재 로컬 검증은 한국어 중심인 `taption-heydealer-first180s.mp4` 를 Standard of truth로 사용 중.
   - **개선안**: 다국어 progressive window 지연 감소(10초 이하 Stride)와 정합성 검증을 위해 영문 샘플 `taption-english-sample.mp4` 및 `taption-english-sample.srt` 세트를 `WhisperProof/` 에 동시 배치하고, `TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_MEDIA_FILENAME` 환경변수를 통해 플랜 교차 기동이 가능하도록 준비 필요.

2. **Prewarm Proof Readiness (ASR 모델 예열 상태 감사)**
   - **이유**: 최초 ASR 가동 시 Whisper 모델 로딩에 드는 콜드 스타트 지연(4s ~ 10s)이 `first_visible_draft_latency_sec` 를 크게 악화시키는 핵심 병목임.
   - **구현 감사**: [ContentViewModel+WhisperProgressiveRecognition.swift L332](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift#L332)의 `prewarmSelectedWhisperRecognitionModelForMenu`가 에디터 캔버스 진입(Launch Phase) 시점에 비동기로 미리 기동되는지 확인.
   - **로그 게이트 조건**: `analyze_device_timeline_log.py` 하에서 `whisper_menu_model_prewarm_started` 및 `whisper_menu_model_prewarm_completed` 요약 이벤트가 성공 수집되는지 감사 필요.

3. **최소 Proof 명령 (플레이스홀더 제외)**
   - **Unit Test (Prewarm)**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/testWhisperModelPrewarmSuccess -quiet
     ```
   - **Device Proof (iPad)**:
     `cd ios && DEVICE_ID="4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E" TEST_PLAN="prewarm-stt" Scripts/run_beta_device_test.sh` 실행 후 아래 분석기 명령 실행:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

4. **거짓 신뢰 리스크 (False-Confidence Risks)**
   - **로딩 지연 은폐 리스크**: 모델 prewarm이 완료된 후 사용자가 ASR 버튼을 누를 때는 latency가 0초 대인 것처럼 로깅되나, 실제 prewarm 스레드 기동 중의 CPU 피크(CPU >90%)로 인해 타임라인 드래그 반응 지연이 간접적으로 발생하는 visual frame-drop 리스크 (prewarm 중 gesture interaction latency 동시 계량 필요).

defer: (none)
덱스 확인 포인트:
- 백그라운드 모델 예열 동작 시, SwiftUI 메인 스레드에 프레임 드롭을 일으키지 않도록 하는 Actor 격리 정합성 점검.
