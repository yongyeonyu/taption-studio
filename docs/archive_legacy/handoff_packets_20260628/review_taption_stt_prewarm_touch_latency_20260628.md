DEX_REVIEW_READY
역할: 한결
범위: Taption STT prewarm while editing touch/frame proof audit
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
- [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
- [ContentViewModel+WhisperProgressiveProof.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveProof.swift)
결론:
백그라운드 STT 예열(Prewarm) 연산이 디바이스 리소스 경합을 유발해 타임라인 터치 반응성을 해치지 않음을 실기기에서 입증하는 증명 설계 및 유실된 최소 로그 필드를 규정했습니다.

findings:
1. **터치 반응성 저하 방지 증명 방안 (Proving Touch Responsiveness during Prewarm)**
   - **원리**: 모델 예열(neural engine / coreML 할당)은 디바이스 I/O 및 CPU 점유를 일시적으로 높여 120Hz 드래그 Cadence를 해칠 수 있음.
   - **증명 방법**: 예열 진행 웜업 구간(`prewarm_started` ~ `prewarm_completed`) 사이에 타임라인 드래그 제스처를 강제 트리거하고, 해당 터치 세션 완료 시 방출되는 `input_touch_trackpad_drag_summary` 내의 `average_latency_ms` 와 `max_latency_ms` 가 120Hz visual cadence 기준치(각각 8.3ms 이하, 16.7ms 이하)를 안정적으로 준수하는지 교차 입증함.

2. **정확한 기존 이벤트 및 분석기 (Existing Events/Analyzers)**
   - **이벤트 1**: `whisper_menu_model_prewarm_started` (예열 개시).
   - **이벤트 2**: `whisper_menu_model_prewarm_completed` (예열 완결, 수집 필드: `prewarm_elapsed_ms`, `status`).
   - **이벤트 3**: `input_touch_trackpad_drag_summary` (드래그 요약, 수집 필드: `average_latency_ms`, `max_latency_ms`).
   - **기존 분석기**: [analyze_device_timeline_log.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py) (fresh session 및 latency basic check 지원).

3. **유실된 최소 필드 (Missing Minimal Fields)**
   - **유실 1 (Prewarm context annotation)**: `input_touch_trackpad_drag_summary` 내에 터치 드래그 진행 중 백그라운드 STT 예열 연산이 동시에 활성화되어 리소스 경합을 벌였는지를 추적하는 컨텍스트 필드 `is_stt_prewarm_active` (bool) 누락.
   - **유실 2 (Main thread blocking check)**: 예열 태스크 기동 시 SwiftUI MainActor에 지연을 초래했는지 검사하기 위한 `prewarm_main_thread_block_ms` (ms) 누락.

4. **최소 Proof 명령 및 상세 Artifacts (플레이스홀더 배제)**
   - **Basic check (Prewarm concurrency unit test)**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/testWhisperModelPrewarmConcurrency -quiet
     ```
   - **iPad Run (Prewarm + Touch Drag)**:
     ```bash
     cd ios && DEVICE_ID="4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E" TEST_PLAN="prewarm-with-drag" Scripts/run_beta_device_test.sh
     ```
   - **정적 분석 (기구현 플래그만 적용)**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

defer: (none)
덱스 확인 포인트:
- 모델 예열 스레드가 백그라운드 concurrent thread pool(`Task.detached(priority: .background)`)에서 완벽하게 격리되어 기동하는지 스레드 배키 설계 확인.
