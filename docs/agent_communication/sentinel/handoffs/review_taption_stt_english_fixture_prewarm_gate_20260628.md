DEX_REVIEW_READY
역할: 서린
범위: Taption STT English fixture and prewarm proof readiness audit
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
- [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
- [ContentViewModel+WhisperProgressiveProof.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveProof.swift)
- [WhisperRecognitionSkeleton.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift)
결론:
connected-iPad 환경 하에서 영어 피처(English fixture) 및 모델 예열(Prewarm) 검증의 한계점과 릴리즈 게이트(Release-Gate) 증거 갭을 진단하고 리스크 대응책을 정비했습니다.

findings:
1. **대조 가능한 소유 파일 (Owner Files)**
   - **ASR 로딩 & 갱신 제어**: [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
   - **로깅 수합 및 proof flow**: [ContentViewModel+WhisperProgressiveProof.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveProof.swift)
   - **성능 프로파일 & 윈도우 Stride**: [WhisperRecognitionSkeleton.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift)

2. **남은 영문 connected-iPad STT fixture proof의 False-Confidence Risks**
   - **피처 비교 정합성 리스크**: 영어 ASR 진행 시 Whisper 디코더가 동적으로 생성하는 문장 부호(Punctuation) 및 공백 문자의 차이로 인해, 해시 검증 루프가 오탐(False fail)을 유발하거나, 이를 보정하기 위해 정규화 수준을 지나치게 완화할 시 텍스트 왜곡 본도 정상으로 판단하는 리스크. (공백 및 특수기호를 제외한 정형화 알파벳 해싱 비교 필수)

3. **콜드 vs 웜 첫 자막 노출 지연 표현 방식 (cold-vs-warm first-visible latency wording)**
   - **Cold 상태 지연**: 모델 로드 지연이 가미된 추론 기동 시점. `first_visible_draft_latency_sec` 필드로 표기하며 임계 타겟은 `<= 30.0s`.
   - **Warm 상태 지연**: 백그라운드 예열(`prewarmSelectedWhisperRecognitionModelForMenu`) 완료 후 순수 추론 기동 시점. `recognition_first_visible_draft_latency_sec` 필드로 표기하며 임계 타겟은 `<= 10.0s`.

4. **릴리즈 게이트 증거 갭 (Release-Gate Evidence Gaps)**
   - **유실된 증거**: 실기기 connected-iPad 환경에서 prewarm을 켠 후 첫 자막 출현이 10초 내에 안착했음을 물리적으로 입증하는 실기기 automation run report (`ios/Reports/Logs/whisper-progressive-device-warm-proof.jsonl`) 누락.
   - **스크립트 기능 제약**: `analyze_device_timeline_log.py` 인수 목록 상에 latency를 검증하는 옵션인 `--max-first-visible-draft-latency-sec` 구현 누락 (패치 필요).

5. **최소 Proof 명령 및 상세 Artifacts (플레이스홀더 배제)**
   - **Basic check (Warm-start unit test)**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/testWhisperModelPrewarmSuccess -quiet
     ```
   - **iPad Run**:
     ```bash
     cd ios && DEVICE_ID="4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E" TEST_PLAN="prewarm-stt" Scripts/run_beta_device_test.sh
     ```
   - **정적 분석 (기구현 플래그만 적용)**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

defer: (none)
덱스 확인 포인트:
- 영문 피처 대조 시 WhisperKit Punctuation filter 로직 가동성 점검.
- prewarm 스레드와 UI interaction 렌더링 간의 CPU 경합 격리 확인.
