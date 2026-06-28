DEX_REVIEW_READY
역할: 서린
범위: Taption physical iPad XCUI fixture staging proof
읽은 파일:
- [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift)
- [BetaDeviceTestRunner.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/test/BetaDeviceTestRunner.swift)
- [run_beta_device_test.sh](file:///Users/u_mo_c/Documents/taption/ios/Scripts/run_beta_device_test.sh)
- [collect_device_automation_log.sh](file:///Users/u_mo_c/Documents/taption/ios/Scripts/collect_device_automation_log.sh)
- [Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
결론:
실기기 connected-iPad 환경에서 XCUI same-launch 테스트 구동 시, 호스트 절대경로 차단 문제를 극복하고 미디어를 안전하게 staging하기 위한 최소 변경 경로 및 수합 검증 체크리스트를 설계했습니다.

findings:
1. **Staging 방식 비교 및 최소 변경 경로 (Staging Decisions)**
   - **UI Test target bundle resource 방식**: 매 빌드/배포 시 대용량 테스트용 비디오 리소스를 서명 패키징하여 설치하므로 기기 배포 시간 지연 극심.
   - **Documents/test devicectl staging 방식**: `xcrun devicectl` 을 이용해 앱 컨테이너 내부 `Documents/TestFixtures/` 에 일회성 복사 staging 해두고, UI 테스트 런처가 기기 로컬 Documents 디렉토리 내의 heydealer.mp4 및 srt 를 찾아가도록 치환.
   - **판정**: 기기 빌드/설치 오버헤드를 유지하며 기존 기기 관리 체계와 어우러지는 **Documents/test devicectl staging 방식**이 최소 변경 경로임.

2. **devicectl launch vs XCUI same-launch proof 한계**
   - **한계 명시**: [run_beta_device_test.sh](file:///Users/u_mo_c/Documents/taption/ios/Scripts/run_beta_device_test.sh) 는 `xcrun devicectl device process launch` 를 통해 앱 프로세스를 단독 실행하고 로그만 모으는 방식임. 이 방식으로는 XCUI 드라이버가 동일 런타임에서 터치 좌표를 press(forDuration:thenDragTo:)로 찌르고 통제하는 XCUI same-launch proof를 대체하거나 수행할 수 없음.

3. **실제 존재하는 collector/analyzer 명령 기반 proof checklist**
   - [ ] **디바이스 sandbox staging**:
     `xcrun devicectl device copy-to --device "4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E" ios/Fixtures/heydealer.mp4 /var/mobile/Containers/Data/Application/<App-UUID>/Documents/TestFixtures/` (전처리)
   - [ ] **XCUI Test 기동**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS,id=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E' -only-testing:TaptionUITests/TaptionUITests/testSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag -quiet
     ```
   - [ ] **실기기 로그 수집 (Existing Script)**:
     ```bash
     cd ios && Scripts/collect_device_automation_log.sh --device-id "4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E" --output /tmp/taption-automation-logs/latest.jsonl
     ```
   - [ ] **릴리즈 게이트 analyzer 검사**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh --require-stt-prewarm-touch-overlap
     ```

4. **기존 Simulator Proof를 깨지 않는 조건**
   - `launchAppWithLocalFixture` 의 환경변수 셋업 시:
     - `#if targetEnvironment(simulator)` 환경이거나 호스트 절대경로가 유효한 로컬 경로인 경우 기존 환경변수를 우선 유지하고,
     - 실기기 환경인 경우 Documents 디렉토리 내의 `TestFixtures/heydealer.mp4` 상대 경로를 기기 내부 absolute path로 동적 갱신하도록 조건부 분기(Fallback route)를 작성하여 시뮬레이터 하니스 정합성을 그대로 보존.

defer: (none)
덱스 확인 포인트:
- physical iPad Sandbox path 획득 시, Sandbox UUID 가 기기 launch 마다 매번 바뀌는 특성을 고려하여 `FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)` 동적 런타임 바인딩 점검.
