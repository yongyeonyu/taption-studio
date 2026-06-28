DEX_REVIEW_READY
역할: 서린
범위: Taption physical iPad STT prewarm touch-overlap proof-runner audit
읽은 파일:
- [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift)
- [run_beta_device_test.sh](file:///Users/u_mo_c/Documents/taption/ios/Scripts/run_beta_device_test.sh)
- [collect_device_automation_log.sh](file:///Users/u_mo_c/Documents/taption/ios/Scripts/collect_device_automation_log.sh)
- [README.md](file:///Users/u_mo_c/Documents/taption/docs/real_device_testing/README.md)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
결론:
connected-iPad 실기기 환경 하에서 ASR 모델 예열(Prewarm) 및 timeline 드래그 중첩 검증 시나리오 완성을 위한 수정 소유자 경로, Sandbox 회피 staged sequence 및 4대 핵심 False-Confidence 리스크 감사를 완료했습니다.

findings:
1. **수정해야 할 Owner Path**
   - **ASR 예열 & touch drag 결합 구동**: [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift) 의 `prewarmSelectedWhisperRecognitionModelForMenu` (예열 태스크 시작점: `recognition_prepare_source="prewarm_task"` 로깅 훅).
   - **XCUI Test 제스처**: [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift) 내 `launchAppWithLocalFixture` 의 Sandbox 환경변수 분기 및 trackpad timeline 드래그 제스처 시퀀스 `press(forDuration: 3.0, thenDragTo:)`.

2. **Mac-local fixture/log path의 Sandbox 붕괴 회피 방안**
   - XCUITest 런타임 진입 시, `FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)` 를 호출하여 실기기 디바이스 내부 Documents absolute path 를 런타임에 동적으로 획득하고, 그 하위의 `TestFixtures/heydealer.mp4` 와 `latest.jsonl` 경로를 `app.launchEnvironment` 에 덮어씌워 launch. 이로써 absolute Mac path가 sandbox에서 깨지는(No such file or directory) 붕괴 위험을 완벽하게 회피.

3. **실기기 테스트 도구 기동 시퀀스 (Execution Sequence)**
   - **1단계 (Staging copy)**:
     `xcrun devicectl device copy-to --device "4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E" ios/Fixtures/heydealer.mp4 Documents/TestFixtures/` (Mac의 fixture 미디어를 기기 Sandbox staging 영역으로 선제적 복사).
   - **2단계 (XCUI Test Run)**:
     `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS,id=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E' -only-testing:TaptionUITests/TaptionUITests/testSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag -quiet` (동일 launch 세션 내에서 prewarm 기동과 3초 드래그 제스처를 동시 실행).
   - **3단계 (Log Collection)**:
     `ios/Scripts/collect_device_automation_log.sh --device-id "4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E" --output /tmp/taption-automation-logs/latest.jsonl` (실기기 Documents Sandbox 내에서 완결된 latest.jsonl 로그를 Mac 호스트의 고정 경로로 pull-sync).
   - **4단계 (Analyzer Gate)**:
     `python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh --require-stt-prewarm-touch-overlap`

4. **False-Confidence Risks (4대 findings)**
   - **Finding 1 (비중첩 웜스타트 우회)**: 백그라운드 prewarm 이 드래그 기동 전에 완료되어 리소스 경합이 없는 상태에서 드래그 지연이 계량되었음에도 overlap gate를 통과(False pass)하는 리스크. (방어: 두 타임스탬프 윈도우의 교집합 크기가 1.0초 이상 중첩됨을 assert 대조)
   - **Finding 2 (로딩 실패 묵인)**: embedded test fixture 복사 실패로 ASR 모델 로딩이 누락되어도 테스트가 중도 기각 없이 빈 화면으로 구동되어 무조건 통과 처리되는 리스크. (방어: 테스트 시작 시 `XCTAssertNotNil(videoPath)` assert 필수)
   - **Finding 3 (서명 실패 exit 0 오진)**: 실기기 provisioning profile 누락으로 빌드가 실패해 exit status가 0이 아님에도 host runner가 무조건 성공으로 오진하는 리스크. (방어: test-report.xcresult 내 성공 record 매칭 확인)
   - **Finding 4 (Device Clock Drift 편차)**: prewarm 시작 타임스탬프와 드래그 종료 타임스탬프 측정 시 CPU clock drift 편차로 인해 중첩 판정이 누락되거나 어긋나는 리스크.

defer: (none)
덱스 확인 포인트:
- xcodebuild test 기동 시, provisioning profile code signing 서명 유효성 교차 대조.
