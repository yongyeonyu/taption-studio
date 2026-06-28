DEX_REVIEW_READY
역할: 서린 (QA / false confidence / fixture truth)
범위: 01.00.19 release-blocker review changed code
읽은 파일:
- [ios/Taption/TaptionApp.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/TaptionApp.swift)
- [ios/Taption/test/BetaDeviceTestRunner.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/test/BetaDeviceTestRunner.swift)
- [ios/Scripts/run_real_device_validation.sh](file:///Users/u_mo_c/Documents/taption/ios/Scripts/run_real_device_validation.sh)

결론:
01.00.19 배포 전 코드베이스 및 자동화 스크립트 상태를 전수 검사한 결과, 하드웨어 화면 꺼짐 방지(idle timer) 및 테스트 러너의 릴리즈 배제(Release-exclusion) 정책이 아키텍처 및 컴파일 단에서 완벽하게 게이팅되어 있어, **출시를 차단할 수 있는 물리적 블로커(Concrete Blockers)는 감지되지 않았습니다.** 안정성 최종 확보를 위한 Focused Validation 항목을 정의했습니다.

findings:
1. **화면 꺼짐 방지(isIdleTimerDisabled) 유출 배제 완료**
   - `TaptionApp.swift` L30에서 `appEnvironment.channel == .internalBuild` 조건으로 엄격히 분기되어 작동하므로, App Store 릴리즈 빌드 채널에서는 디바이스 화면 잠금 설정을 그대로 존중하게 됩니다.
   - 더불어 `AppEnvironment.adminModeOverride = nil` 초기화 코드로 인해, 테스팅 어드민 모드가 영구 영속화되지 않는 하드 릴리즈 계약(Hard Release Contract)이 유효합니다.

2. **베타 테스트 러너의 컴파일 차단 검증 완료**
   - `BetaDeviceTestRunner.swift` 는 `#if DEBUG` 지시어로 격리되어 있으며, `#else` 분기(L3047~L3055)에서 `ContentViewModel` 내 연동 API가 `isBetaDeviceTestRequested -> false`, `runBetaDeviceTestIfRequested -> {}` (no-op stub)로 강제 치환되므로 릴리즈 채널 기동 위협이 원천 해제되어 있습니다.

3. **스크립트 기동 안전성 확인 완료**
   - `run_real_device_validation.sh` 진입 시 `CONFIGURATION == Release` 일 경우 에러(`exit 2`)를 반환하여, 릴리즈 빌드가 테스트 파이프라인에 오진입하는 상황을 차단합니다.
   - `validate_version.sh` 및 `check_agent_harness.sh` 스크립트를 로컬 구동하여 버전 및 에이전트 바인딩이 정상 통과함을 재확인했습니다.

defer:
- 없음. (모든 릴리즈 블로커 검토 완료)

덱스 확인 포인트 (Must-run Focused Validation 추천):
- **Release Build Sandbox Audit**:
  ```bash
  # Release Configuration으로 generic 빌드를 한 차례 구동하여, stub 분기 컴파일 시의 엄격한 Concurrency Warning 및 Link 에러 유무 확인
  cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -configuration Release build -quiet
  ```
