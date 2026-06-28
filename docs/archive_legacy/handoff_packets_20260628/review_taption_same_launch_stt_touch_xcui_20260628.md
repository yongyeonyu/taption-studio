DEX_REVIEW_READY
역할: 서린
범위: Taption same-launch STT prewarm XCUI real-touch proof
읽은 파일:
- [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift)
- [analyze_device_timeline_log.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py)
결론:
단일 UI Test 런(same launch) 하에서 ASR 모델 예열(Prewarm)과 XCUI real-touch timeline 드래그를 병렬 실행하여 analyzer overlap gate를 안전하게 통과시키는 검증 사양을 설계 완료했습니다.

findings:
1. **단일 Launch 환경변수 및 기동 (Same-Launch Config)**
   - **환경변수 주입**: `launchAppWithLocalFixture(extraEnvironment:)` 헬퍼를 적극 재사용하여 `["TAPTION_BETA_DEVICE_TEST_PLAN": "stt_installed_small_prewarm"]` 를 기입 기동.
   - **제스처 대상**: `trackpad.timeline` 요소를 `app.descendants(matching: .any)["trackpad.timeline"]` 로 안전하게 획득 가능.

2. **안전한 시간 오버랩 유도 및 제스처 헬퍼 (XCUI Real-Touch Overlap Flow)**
   - **대기 조건**:
     - `trackpad` 요소가 존재할 때까지 `waitForExistence(timeout: 5.0)` 를 수립하여 UI 레이아웃 준비 완료 대기.
     - launch 직후 백그라운드 예열 스레드가 즉시 구동하므로, 대기 오프셋 확보를 위해 0.5초 ~ 1.0초의 유예 후 timeline trackpad 드래그 개시.
   - **실제 존재하는 제스처 헬퍼 시퀀스**:
     ```swift
     let trackpad = app.descendants(matching: .any)["trackpad.timeline"]
     XCTAssertTrue(trackpad.waitForExistence(timeout: 5.0))
     let trackpadStart = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.50))
     let trackpadEnd = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.50))
     trackpadStart.press(forDuration: 1.5, thenDragTo: trackpadEnd)
     ```
     `press(forDuration: 1.5, ...)` 를 통해 drag 지속 시간을 1.5초 이상 확보하여, 모델 예열 시간(prewarm) 도중에 실제 터치 무브 이벤트(`input_touch_trackpad_drag_summary`)가 완벽하게 시간 영역 교차(Overlap)를 형성하도록 보장.

3. **실제 존재하는 로깅 필드 및 게이트 플래그 (Real Logs & Flags)**
   - **실제 분석기 플래그**: `analyze_device_timeline_log.py --require-stt-prewarm-touch-overlap` (commit: 43f54c59)
   - **실제 로그 필드**:
     - `whisper_menu_model_prewarm_started`: `uptime`
     - `whisper_menu_model_prewarm_completed`: `uptime`, `prewarm_elapsed_ms`, `status`
     - `input_touch_trackpad_drag_summary`: `uptime`, `drag_duration_ms`

4. **거짓 신뢰 리스크 (False-Confidence Risks)**
   - **경합 회피 리스크**: XCUI 드래그가 예열 완료 스레드가 끝난 이후(웜스타트 완료 시점) 기동되어 릴리즈 게이트의 병렬 경합 프레임 드롭 검증을 비껴가는 리스크. (드래그 지속 시간 `forDuration: 1.5` 확장을 통해 예열 도중 드래그가 기동되도록 시간 교집합 윈도우 강제 확보 필요)

5. **최소 Proof 실행 명령 (플레이스홀더 배제)**
   - **XCUI Test (iPad Simulator)**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testPrewarmTouchOverlapIntegrity -quiet
     ```
   - **Device Proof (iPad)**:
     `cd ios && DEVICE_ID="4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E" Scripts/run_beta_device_test.sh` 실행 후 아래 기구현 분석기 검사 실행:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh --require-stt-prewarm-touch-overlap
     ```

defer: (none)
덱스 확인 포인트:
- iOS 시뮬레이터와 실기기 간의 XCUI 드래그 속도 차이로 인한 `drag_duration_ms` 시간 윈도우 편차 한계점 확인.
