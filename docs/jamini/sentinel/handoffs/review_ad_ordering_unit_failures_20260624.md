DEX_REVIEW_READY
역할: 한결
범위: launch/autosave ad-ordering unit failures 테스트 실패 원인 진단 및 안전한 대응/리베이스라인 제안
읽은 파일: [ContentViewModel+Ads.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Ads.swift), [ContentViewModel+Autosave.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Autosave.swift), [ContentViewModel+Monetization.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Monetization.swift), [ContentViewModelTests+Monetization.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+Monetization.swift)
결론: ADOPT

findings:
- **시작 광고 조기 풀림 결함 (`onAppearRestoresFromPersistedPaidStateThenLaunchInterstitialPlays` 실패 원인)**:
  - `ContentViewModel.swift` 내 `onAppear()` 기동 시점에 `scheduleLaunchInterstitialIfNeeded`가 첫 번째 광고 Task를 띄우면서 `didAttemptLaunchInterstitialThisSession = true`가 선점 설정됩니다.
  - 뒤이어 비동기 premium restore Task(`restoreRemoveAdsEntitlementIfNeeded()`)가 완료되면, `applyRemoveAdsStoreKitResult`가 `context: "launch"`로 실행되면서 `scheduleLaunchInterstitialIfNeeded`를 재차 호출하게 됩니다.
  - 이 재귀적 재호출 시점에서 이미 `didAttemptLaunchInterstitialThisSession` 플래그가 `true`이므로, `scheduleLaunchInterstitialIfNeeded` 내부 분기에 있는 `if didAttemptLaunchInterstitialThisSession` 조건에 걸려 `resolveLaunchInterstitialOrdering()`이 즉시 실행되고 `isLaunchInterstitialBlocking`을 `false`로 조기 해제(풀어버림)합니다.
  - 결과적으로 `isLaunchInterstitialBlocking`이 계속 `true`로 차단 상태를 유지할 것을 기대하는 테스트 단언(assert) 조건이 조기 해제로 인해 실패하게 됩니다.
- **자동저장 복구 광고 차단 오버랩 결함 (`requestingAutosaveRecoveryRestoreWaitsForAdBeforeApplyingBackup` 실패 원인)**:
  - 첫 번째 런칭 광고 Task가 펜딩 중(즉, `activeFullScreenAdPlacement = .appLaunchInterstitial`로 showAd 내부에서 대기 중인 상태)일 때, 복구 복원 요청인 `secondLaunch.requestSubtitleAutosaveRecoveryRestore()`를 호출합니다.
  - 복구 요청은 `MonetizationPolicy.decision(for: .autosaveRecovery, state: monetizationState)`를 거쳐 복구용 전면 광고 재생을 요청하지만, 이미 런칭 광고가 실행 중이라 `activeFullScreenAdPlacement`가 선점된 상태이기 때문에, `showFullScreenAdRequest` 내부의 중복 차단 로직에 의해 `AdMobAdapterResult`가 `.failed` (duplicateFullScreenAdMessage)로 즉시 반환됩니다.
  - `handleAutosaveRecoveryAdGateResult`에서는 광고가 무효하거나 실패했을 때 복구 진행을 보장하는 `shouldContinueWithoutAd` 분기가 `true`로 활성화되어, 복구 전면 광고가 정상 대기 및 실행되지 않고 즉시 `restoreSubtitleAutosaveRecovery()`를 호출하여 자막을 조기 복구해버려 테스트 예측 범위를 벗어나며 실패합니다.

adopt:
- **런칭 광고 재귀 호출 안전성 개선**:
  - `ContentViewModel+Ads.swift` 내의 `scheduleLaunchInterstitialIfNeeded` 재귀 호출 시, 이미 런칭 광고 Task가 진행 중이거나 요청된 상태(`didRequestLaunchInterstitial` 또는 `launchInterstitialTask != nil`)라면, `resolveLaunchInterstitialOrdering()`을 호출해 강제로 blocking을 푸는 대신 분기를 조기 탈출(`return`)하도록 보호막 조건을 추가합니다.
- **테스트 시나리오 Rebaseline 및 런칭 광고 완료 보장**:
  - `requestingAutosaveRecoveryRestoreWaitsForAdBeforeApplyingBackup` 테스트 시나리오 상에서, `secondLaunch.requestSubtitleAutosaveRecoveryRestore()`를 호출하기 전에 첫 번째 런칭 광고의 생명주기가 완전히 종료될 수 있도록 `adProbe.completeShow()`를 먼저 호출해 런칭 광고를 정상 완료 처리해 두어야, 복구 전면 광고가 duplicate error로 무산되지 않고 정상 대기 플로우를 탑니다.

덱스 확인 포인트:
- `scheduleLaunchInterstitialIfNeeded` 내부의 중복 보호 처리가 실제 기동 시(특히 비동기 restore Task와 updates transaction 스트림이 경합할 때) 런칭 광고의 blocking overlay가 영구히 풀리지 않는 lock 상태를 방지하는지 확인이 필요합니다.
