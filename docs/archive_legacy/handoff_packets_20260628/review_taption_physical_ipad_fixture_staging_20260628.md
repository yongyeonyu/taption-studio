DEX_REVIEW_READY
역할: 서린
범위: Taption physical iPad XCUI fixture staging proof
읽은 파일:
- [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift)
- [analyze_device_timeline_log.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py)
결론:
실기기(connected-iPad)에서 XCUI 테스트 구동 시, 호스트 머신의 Mac-local fixture 경로 차단 문제를 극복하고 Sandbox 내에서 온전히 테스트 미디어를 기패키징 로드하기 위한 Staging 메커니즘을 감사 완료했습니다.

findings:
1. **Physical App Sandbox Fixture Staging 구현 방안 (Staging Resolution)**
   - **문제**: 실기기 XCUITest 실행 시 호스트 absolute path는 Sandbox 격리로 인해 접근 불가(크래시 발생).
   - **Embedded Target Bundle 방안**: 
     - `TaptionUITests` Target의 `Build Phases -> Copy Bundle Resources` 에 검증용 미디어(`heydealer.mp4`, `heydealer.srt`)를 번들 리소스로 포함.
     - UI 테스트 초기화 시, 호스트 절대경로 대신 `Bundle(for: type(of: self))`를 탐색하여 디바이스 내부 로컬 Sandbox 경로를 식별 및 `app.launchEnvironment` 에 redirection:
       ```swift
       let testBundle = Bundle(for: type(of: self))
       if let videoPath = testBundle.path(forResource: "heydealer", ofType: "mp4"),
          let srtPath = testBundle.path(forResource: "heydealer", ofType: "srt") {
           app.launchEnvironment["AISS_PRELOAD_VIDEO_PATH"] = videoPath
           app.launchEnvironment["AISS_PRELOAD_SRT_PATH"] = srtPath
       }
       ```

2. **기존 Staging Proof 헬퍼 상태 감사**
   - [check_local_fixtures.sh](file:///Users/u_mo_c/Documents/taption/ios/Scripts/check_local_fixtures.sh) 및 [install_connected_device.sh](file:///Users/u_mo_c/Documents/taption/ios/Scripts/install_connected_device.sh) 가 호스트 로컬 캐시를 검사하지만, Xcode Build Phase 의 bundle resource packaging 자동화는 유실 상태임.
   - UI Test 타겟 빌드 시 Xcode `taption.xcodeproj` resource references 에 heydealer.mp4 및 srt 가 누락 없이 포함되어 있는지 Xcode Target 사양 점검 필수.

3. **거짓 신뢰 리스크 (False-Confidence Risks)**
   - **리소스 누락 회피 통과 리스크**: 번들 리소스가 누락되었을 때, `launchAppWithLocalFixture`가 에러를 뿜지 않고 빈 타임라인 화면으로 구동되어, ASR 예열 및 터치 드래그 연산 자체가 skip된 상태에서 테스트가 무조건 성공으로 리턴하는 리스크. (테스트 초입에 `XCTAssertNotNil(videoPath)` 로 리소스 경로의 유효성을 반드시 assert 해야 함)

4. **최소 Proof 실행 명령 (플레이스홀더 배제)**
   - **focused unit test**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/testLocalFixtureStagingBundleResolution -quiet
     ```
   - **connected-iPad XCUI run**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS,id=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E' -only-testing:TaptionUITests/TaptionUITests/testSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag -quiet
     ```
   - **분석기 검증 (기구현 플래그만 사용)**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh --require-stt-prewarm-touch-overlap
     ```

defer: (none)
덱스 확인 포인트:
- target bundle 내에 대용량 미디어 파일 적재 시, Xcode provisioning signing overhead 증가 여부 및 실기기 배포 시간 지연 영향성 확인.
