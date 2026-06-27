DEX_REVIEW_READY
역할: 서린, 한결
범위: TaptionTests 유닛 테스트 실패 분석 및 대응 제안
읽은 파일: [TaptionTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/TaptionTests.swift), [ContentViewModelTests+Monetization.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+Monetization.swift), [ContentViewModelTests+Import.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+Import.swift), [ContentViewModel+Ads.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Ads.swift), [ContentViewModel+Export.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Export.swift), [EditorTextInputNavigationControllerTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/EditorTextInputNavigationControllerTests.swift)
결론: ADOPT

findings:
- **최근 프로젝트 항목 스캔 최적화로 인한 실패 (`localProjectFolderEntriesAppearInRecentProjectsOnLaunch`)**:
  - `RecentProjectStore`의 기동 성능 최적화 과정에서 앱 실행 시 매번 로컬 디렉토리 파일들을 동기식으로 스캔하여 `recentProjects`에 병합하던 연산이 lazy-loaded `projectBrowserEntries` 계산 프로퍼티로 이관 및 격리되었습니다.
  - 이로 인해 테스트 코드에서 기존처럼 `model.recentProjects`를 직접 조회하여 로컬 파일 시스템에 임의로 추가한 Mock 파일들이 반영되었는지 확인하려 할 때, 파일 시스템 스캔이 유발되지 않아 실패가 발생했습니다.
- **시작 전면 광고 조기 차단 해제 결함 (`onAppearRestoresFromPersistedPaidStateThen...`, `requestingAutosaveRecovery...`)**:
  - `ContentViewModel+Ads.swift` 내 `scheduleLaunchInterstitialIfNeeded` 메서드에서 시작 전면 광고 노출 여부를 판단할 때 조건식 오류가 발생했습니다.
  - `if isLaunchInterstitialBlocking && !isForceReleaseAdMode` 조건에서 `isLaunchInterstitialBlocking`이 `true`이고 강제 광고 모드가 아닌 일반 사용자 모드일 때, 광고를 띄우지 않고 early return(`resolveLaunchInterstitialOrdering`)해 버립니다.
  - 원래 기획 및 설계 의도는 광고 차단 상태가 아닐 때(`!isLaunchInterstitialBlocking`) 우회 리턴하는 것이었으나, 부정 연산자(`!`)의 누락/오류로 인해 광고 재생이 무시되고 차단(blocking) 상태가 조기 갱신/해제되어, 광고 송출 및 대기를 전제로 작성된 테스트 시나리오들이 무참히 실패하게 되었습니다.
- **광고 스킵 조건 및 화자 컬러 태그 지정 프롬프트 충돌 (`requestSRTExportUses20PercentProbabilitySkip...`, `premiumSRTExportPrompts...`, `freeSRTExportSkips...` 등)**:
  - `requestSRTExportUses20PercentProbabilitySkipWithoutOverride` 테스트 등에서 광고 랜덤 스킵 확률 20% 경계 조건(`random < 0.20` 등)에 따라 광고 노출을 우회하여 즉시 Exporter 시트가 호출되기를 기대했으나 실패했습니다.
  - 원인은 프리미엄 활성화(`removesAds == true`) 및 자막에 화자 정보가 할당된 경우(`hasSpeakerAssignedSubtitles` == true), `routeConfirmedSRTSave` 메서드가 Exporter를 바로 띄우는 대신 화자 컬러 태그 지정용 프롬프트 창(`subtitleSpeakerSavePrompt`)을 활성화하고 `return`해 버렸기 때문입니다.
  - 이로 인해 테스트에서 기대했던 `#expect(model.isSRTExportPresented == true)`를 만족하지 못하고 실패했습니다.
- **키보드 포커스 보존 컨트롤러 비비동기 딜레이 검증 실패 (`EditorTextInputNavigationControllerTests` 6개 실패)**:
  - `subtitleEditorTransferPreservesKeyboard...` 등을 포함한 6개 유닛 테스트가 `Task.sleep` 대기 완료 이후에도 상태 해제 단언(`!controller.isKeyboardRetentionActive`)이 수행되지 않아 실패했습니다.
  - 프로덕션의 해제 딜레이(1.35초, 0.65초 등)보다 테스트의 sleep 시간(1.7초, 0.8초 등)이 충분히 크게 설정되어 있으나, MainActor 단일 스레드 테스트 실행 환경 특성상 `Task.sleep`에서 깨어난 직후 MainActor에 스케줄링된 해제 Task가 실제로 완료되기 전에 `#expect` 검증 코드가 먼저 인터셉트하여 평가된 것이 원인입니다. (비동기 지연 경쟁 상태)

adopt:
- **최근 프로젝트 테스트 정합성 조정**:
  - `localProjectFolderEntriesAppearInRecentProjectsOnLaunch` 테스트 내부의 검증 대상을 `model.recentProjects` 대신 lazy-loaded된 결과물인 `model.projectBrowserEntries`로 변경하여 현행 최적화 설계 아키텍처에 맞게 튜닝(Rebaseline)합니다.
- **시작 전면 광고 early return 조건식 수정**:
  - `ContentViewModel+Ads.swift` 내의 `scheduleLaunchInterstitialIfNeeded` 분기문을 `if !isLaunchInterstitialBlocking && !isForceReleaseAdMode`로 정정하여, 본래 기획대로 광고 차단 상태가 아닐 때에만 early return하도록 수정합니다.
- **SRT Export 테스트 Fixture 및 Mock 상태 정비**:
  - 광고 스킵 및 Exporter 노출 관련 테스트 셋업 시, 화자 프롬프트 노출 분기(`shouldPromptForSpeakerTaggedSRTSave`)를 타지 않도록 Mock 자막의 화자 할당 데이터(`segment.speaker`)를 비워두거나, `monetizationState.removesAds == false`로 정교하게 셋업하여 테스트 정합성을 확보합니다.
- **키보드 보존 비비동기 테스트 하니스 보완**:
  - `EditorTextInputNavigationControllerTests`에서 `Task.sleep` 이후 `await Task.yield()`를 수차례 실행하거나 폴링 방식으로 최대 대기 시간 내에서 상태 해제를 관측하는 헬퍼를 적용하여, MainActor 큐의 작업 처리를 보장하는 방식으로 Flaky Test를 보완합니다.

덱스 확인 포인트:
- `ContentViewModel+Ads.swift` 내의 조건식 수정 시, 기 출시된 광고 비활성화 조건(`AISS_FORCE_LAUNCH_AD_MODE` 등)과의 결합 사이드 이펙트가 없는지 확인해야 합니다.
- `localProjectFolderEntriesAppearInRecentProjectsOnLaunch` 검증 대상을 `projectBrowserEntries`로 바꿀 때, 테스트 내에서 `projectBrowserEntries`가 lazy-loaded 되는 런타임 수명 주기가 정상적으로 보장되는지 검토가 필요합니다.
