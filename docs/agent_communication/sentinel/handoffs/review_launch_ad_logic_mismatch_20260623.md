DEX_REVIEW_READY
역할: 유진, 서린
범위: Correcting the logical mismatch in app launch interstitial advertisement display routine
읽은 파일: [ContentViewModel+Ads.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Ads.swift)
결론: ADOPT

findings:
- **반대로 작성된 차단 early return 조건**:
  - `ContentViewModel+Ads.swift`의 `scheduleLaunchInterstitialIfNeeded` 메서드 내부 line 255에서, 앱 실행 시 전면 광고를 강제로 송출하여 화면을 차단해야 하는 상태인 `isLaunchInterstitialBlocking`이 `true`이고, `isForceReleaseAdMode`가 `false`일 때 광고 요청 태스크를 시작하지 않고 그대로 early return해 버립니다.
- **광고 스킵 및 Logic Mismatch**:
  - `isLaunchInterstitialBlocking`은 사용자가 광고 제거 결제를 하지 않아 정상적으로 광고를 보여주어야 할 때 `true`가 되는 변수입니다.
  - 해당 조건문으로 인해 정상 유저에게 광고가 노출되어야 할 타임라인에서 오히려 `"disabled_by_settings"`라는 디버그 기록과 함께 전면 광고 요청이 스킵되어 광고 매출 및 정책 상 심각한 비정상 논리 결함이 발생하고 있습니다.

defer:
- **최소 패치 후보 설계**:
  1. **조건식 수정**: line 255의 조건문을 원래 설계 의도에 맞게 부정 연산자를 추가하여 `if !isLaunchInterstitialBlocking && !isForceReleaseAdMode`로 정합성 있게 수정합니다. 즉, 광고 차단이 필요 없는 안전 모드(광고 제거 요금제 구매자 등)일 때만 광고 스케줄링을 건너뛰고 복귀하도록 바로잡습니다.
  2. **의존 흐름 검증**: 조건 수정 후 `resolveLaunchInterstitialOrdering` 호출 시점과 광고 로딩 최대 blocking 시간(10.0초) 동안 앱 진입 화면이 올바르게 홀딩되었다가 광고 노출 완료 후 릴리즈되는 생명주기 흐름을 XCTest 및 디버그 모니터로 대조합니다.

덱스 확인 포인트:
- 일반 프로덕션 모드(광고 제거 결제 미수행 상태)로 진입할 때, 디버그 로그 상 `launch_interstitial_skipped`가 아닌 `launch_interstitial_task_started`가 기록되며 실제로 광고 서빙 API가 시작되는지 점검해야 합니다.
