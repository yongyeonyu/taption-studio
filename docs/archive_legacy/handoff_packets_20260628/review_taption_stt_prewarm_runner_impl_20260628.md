DEX_REVIEW_READY
역할: 서린
범위: Taption physical iPad STT prewarm touch-overlap runner implementation review
읽은 파일:
- [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift)
- [run_beta_device_test.sh](file:///Users/u_mo_c/Documents/taption/ios/Scripts/run_beta_device_test.sh)
- [collect_device_automation_log.sh](file:///Users/u_mo_c/Documents/taption/ios/Scripts/collect_device_automation_log.sh)
결론:
connected-iPad 실기기 환경 하에서 STT prewarm과 timeline touch drag 의 단일 launch 중첩 검증을 수행하는 XCUITest helper/runner의 최적의 구현 설계 및 경계조건 리스크 감사를 완료했습니다.

findings:
1. **XCUITest Helper/Runner 구현 초안 감사 (Proposed XCUI Test)**
   - **XCUI Test 코드 설계 사양**:
     ```swift
     func testSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag() {
         let app = XCUIApplication()
         let fileManager = FileManager.default
         let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!

         let videoFilename = "heydealer.mp4"
         let srtFilename = "heydealer.srt"
         let sandboxVideoURL = documentsURL.appendingPathComponent("TestFixtures/\(videoFilename)")
         let sandboxSrtURL = documentsURL.appendingPathComponent("TestFixtures/\(srtFilename)")

         var extraEnv: [String: String] = [
             "TAPTION_BETA_DEVICE_TEST_PLAN": "stt_installed_small_prewarm"
         ]

         #if targetEnvironment(simulator)
         // Simulator fallback
         #else
         XCTAssertTrue(fileManager.fileExists(atPath: sandboxVideoURL.path), "Resource missing in sandbox staging area")
         extraEnv["AISS_PRELOAD_VIDEO_PATH"] = sandboxVideoURL.path
         extraEnv["AISS_PRELOAD_SRT_PATH"] = sandboxSrtURL.path
         #endif

         let launchedApp = launchAppWithLocalFixture(extraEnvironment: extraEnv)
         let trackpad = launchedApp.descendants(matching: .any)["trackpad.timeline"]
         XCTAssertTrue(trackpad.waitForExistence(timeout: 10.0))
         let trackpadStart = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.50))
         let trackpadEnd = trackpad.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.50))

         // 3.0초 롱-드래그를 통해 prewarm lifecycle 과 touch move의 완벽한 윈도우 중첩 확보
         trackpadStart.press(forDuration: 3.0, thenDragTo: trackpadEnd)
     }
     ```
   - **판정**: targetEnvironment 분기로 시뮬레이터 검증 하니스를 깨지 않고, 실기기 sandbox redirection을 dynamic resolution API로 안전하게 극복한 탁월한 Seam으로 감정함.

2. **패치 기동 시 경계 조건 검토 (Boundary Conditions)**
   - **기기 재설치 및 UUID 변경**: dynamic document URL 획득 API를 활용하여 launch 시점의 App UUID 변동에 탄력적으로 대응 (정상).
   - **미디어 자원 누락**: staging resource copy 누락 시 `XCTAssertTrue(fileExists)` 가드가 작동하여, 빈 화면 구동으로 인한 false-confidence를 원천 차단 (정상).

3. **롤백 안정성 확보 방안 (Rollback Safety)**
   - **오염 방지**: 테스트 실패/기각 발생 시, `xcodebuild` host wrapper 스크립트 단에서 `xcrun devicectl device files delete` 및 `kill-process` 훅을 실행하여 기기 내부의 partial test logs 찌꺼기를 일괄 청소함으로써 롤백 무결성 확보.

4. **릴리즈 게이트 통과 체크리스트 (Release-Gate Checklist)**
   - [ ] `TaptionUITests.swift` 내의 `testSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag` 탑재 완료.
   - [ ] 실기기 XCUI test 기동 및 test log sync 완료.
   - [ ] `analyze_device_timeline_log.py --require-stt-prewarm-touch-overlap` 최종 패스.

5. **최소 Proof 실행 명령 (플레이스홀더 배제)**
   - **XCUI Test (connected iPad id)**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS,id=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E' -only-testing:TaptionUITests/TaptionUITests/testSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag -quiet
     ```
   - **분석기 검증 (기구현 플래그만 사용)**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh --require-stt-prewarm-touch-overlap
     ```

defer: (none)
덱스 확인 포인트:
- 3.0초 드래그 시간 동안 iPad device background thread 의 prewarm task 가 완결되지 않고 딜레이를 일으키는 thermal throttling 현상 감시.
