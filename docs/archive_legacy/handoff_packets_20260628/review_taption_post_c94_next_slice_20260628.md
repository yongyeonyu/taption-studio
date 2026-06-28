DEX_REVIEW_READY
역할: 한결
범위: Taption post-C94 next STT/NLE/touch proof slice
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
결론:
post-C94 상태 하에서 다음 덱스(Dex) 구현 후보 3가지 중 가장 작고 검증 가능한 슬라이스로 "STT Start 즉시 progress/live subtitle proof"을 추천하고 관련 리스크 및 소유자 파일을 감사 완료했습니다.

findings:
1. **가장 작고 검증 가능한 슬라이스 추천**
   - **추천**: **STT Start 즉시 progress/live subtitle proof**
   - **이유**: 앞선 예열(Prewarm) 및 Stride(10초 이하) 분석을 통해 최소 구현 Seam과 환경변수 바인딩(`stt_installed_small_prewarm`)이 구체화되었으므로, 타임라인 드로잉 파이프라인 전면 개편이 필요한 다른 후보(frame widget sync, hitch reduction) 대비 가장 구현 범위가 작고 XCUI 단일 런(same launch) 검증 연계가 명확함.

2. **소유자 파일 (Owner Files)**
   - **성능 티어 Stride 제어**: [WhisperRecognitionSkeleton.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift)
   - **ASR Progress 갱신 및 락**: [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
   - **XCUI Same-launch 테스트**: [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift)

3. **실패 가설 3개 (Failure Hypotheses)**
   - **가설 1**: WhisperKit 자체 디코더가 오디오 버퍼가 최소 30초 이상 누적되기 전에는 stream에 snapshot 패킷을 아예 방출하지 않는 윈도우 Stride 제약으로 인해 단축 패치 후에도 latency가 전혀 경감되지 않는 가설.
   - **가설 2**: CoreML 모델 예열(Prewarm) 로딩 시점의 CPU/GPU 자원 점유가 SwiftUI MainActor 스레드를 블로킹하여, 터치 지연(Hitch)이 16.7ms 임계를 대폭 돌파해 프레임 드롭을 초래할 것이라는 가설.
   - **가설 3**: 실기기 Sandbox 보안 장벽으로 인해 호스트 PC 절대경로 바인딩이 깨져, ASR이 시작조차 안 된 채 빈 화면에서 테스트가 무조건 성공(False Pass)으로 오진할 것이라는 가설 (리소스 존재 여부 assert 필요).

4. **Cheapest Focused Test / Log Proof**
   - **focused unit test**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/UXTests/testWhisperProgressiveWindowPlan -quiet
     ```
   - **릴리즈 게이트 analyzer 대조**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh --require-stt-prewarm-touch-overlap
     ```

5. **Connected iPad Proof 필요 여부 및 롤백 리스크 (Rollback Risk)**
   - **실기기 검증 필수성**: 백그라운드 CoreML 로딩 오버헤드와 120Hz Procreate급 터치 렌더러 간의 실제 기기 성능 병목은 시뮬레이터 자원 분배 에뮬레이션만으로는 정확한 Hitch 검증이 불가능하므로, connected-iPad 실기기에서의 automation run verification이 반드시 요구됨.
   - **롤백 리스크**: Stride 단축(5s ~ 10s)에 따라 WhisperKit 디코더의 중복 구간(Overlap stride) 재추론 연산량이 급증하여 기기 CPU p95 피크 지연이 오히려 초과할 리스크. (지연 폭증 시 Stride 크기를 20.0s 로 롤백 복원해야 함)

defer: (none)
덱스 확인 포인트:
- WhisperKit 의 streaming inference 모드 활성화 가능성 및 latency 영향성 검토.
