DEX_REVIEW_READY
역할: 한결
범위: Taption connected-iPad same-launch STT touch proof feasibility
읽은 파일:
- [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift)
- [analyze_device_timeline_log.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py)
결론:
실기기 connected-iPad 환경에서 `stt_installed_small_prewarm`과 XCUI timeline 드래그를 병렬 실행하여 입증하기 위한 Mac-local fixture 경로 장벽, 디바이스 staging path 가용성 및 timeout 단축 사양을 감사 완료했습니다.

findings:
1. **Mac-local fixture path의 physical iPad 유효성**
   - **한계**: [TaptionUITests.swift L69 ~ L70](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift#L69-L70)의 `AISS_PRELOAD_VIDEO_PATH` 및 `AISS_PRELOAD_SRT_PATH` 가 Mac 호스트의 절대경로로 주입되어 있어 physical iPad 상의 App Sandbox 격리로 인해 파일 접근이 원천 불가함.
   - **해결 Feasibility**: UI Test Target bundle 내에 테스트 미디어를 embedded 리소스로 기패키징한 뒤, 런타임에 `bundle.path(forResource:)` 경로를 환경변수에 대입하거나, 기기 내부 `Documents/` staging 영역에 사전 복사하여 접근해야 함.

2. **기존 App Documents/Test Staging Path 및 Real-device Helper**
   - **staging path**: [check_local_fixtures.sh](file:///Users/u_mo_c/Documents/taption/ios/Scripts/check_local_fixtures.sh) 및 [install_connected_device.sh](file:///Users/u_mo_c/Documents/taption/ios/Scripts/install_connected_device.sh) 에 의해 기기 내부 temp 디버그 로깅 및 local fixtures 수합 분기가 수립되어 있음.
   - **diagnostics root**: `TaptionUITests.swift` 내의 `uiTestDiagnosticsBaseRoot()` 헬퍼가 디바이스 sandbox 유무에 따른 file path 동적 치환을 일부 처리 중.

3. **Connected-iPad XCUITest timeout 단축 전처리/명령**
   - **빌드 오버헤드 단축**: 빌드/서명/설치 단계를 테스트 가동과 격리하여, 설치된 바이너리에 바로 테스트만 꽂아 돌릴 수 있도록 `xcodebuild test-without-building` 명령 활용.
   - **파싱 지연 단축**: `AISS_MAX_PRELOAD_SEGMENTS = "5"` 환경변수를 `extraEnvironment` 에 명시하여 launch 초기 시점의 srt parsing 및 UI 세그먼트 생성 오버헤드를 줄여서 에디터 캔버스 진입 속도를 최대화.

4. **False-Confidence가 없는 최소 Proof**
   - **XCUI Test (Build & Install step 분리)**:
     ```bash
     cd ios && xcodebuild test-without-building -project taption.xcodeproj -scheme Taption -destination 'platform=iOS,id=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E' -only-testing:TaptionUITests/TaptionUITests/testSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag -quiet
     ```
   - **실기기 sandbox 로그 동기화**:
     ```bash
     python3 ios/Scripts/pull_device_diagnostics.py --device-id "4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E"
     ```
   - **릴리즈 게이트 analyzer 검사 (실제 존재하는 플래그만 사용)**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh --require-stt-prewarm-touch-overlap
     ```

defer: (none)
덱스 확인 포인트:
- physical iPad 내부 App Target Bundle 에 heydealer.mp4 및 srt 리소스를 Embedded Resource로 staging 처리하는 Xcode Build Phase 셋업 무결성 점검.
