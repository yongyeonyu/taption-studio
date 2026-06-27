DEX_REVIEW_READY
역할: 서린 (QA / false confidence / fixture truth)
범위: autosave recovery popup removal and project list temp-save info
읽은 파일:
- [ios/Taption/ContentView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/ContentView.swift)
- [ios/Taption/Core/Common/Utilities/AppUIStrings.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Utilities/AppUIStrings.swift)
- [ios/Taption/UI/Common/SharedEditorPopupViews.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Common/SharedEditorPopupViews.swift)
- [ios/Taption/UI/Release/ContentViewModel+Autosave.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Autosave.swift)
- [ios/Taption/UI/Release/ContentViewModel+Ads.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Ads.swift)

결론:
마지막 임시저장 복구 팝업창 및 복구/나중에(Later) 동작을 제거하고 프로젝트 목록 상에 임시저장 시각을 노출하기 위한 **삭제 대상 owner 파일 매핑**과 **기존 자동저장 쓰기 엔진의 잔류 경계**, 그리고 테스트 코드에 미칠 심각한 컴파일/런타임 실패 영향성 분석을 마쳤습니다.

findings:
1. **삭제 및 리팩토링 대상 Owner 파일 리스트**
   - **UI 팝업 제거**: `SharedEditorPopupViews.swift` 내의 `SubtitleAutosaveRecoveryPopupView` 구조체를 삭제합니다.
   - **ContentView 바인딩 정리**: `ContentView.swift`의 `subtitleAutosaveRecoveryPrompt` 및 `onRestoreSubtitleAutosaveRecovery` 등 팝업 뷰 호출부와 액션 바인딩을 제거합니다.
   - **뷰모델 복구 액션 스터빙/삭제**:
     - `ContentViewModel+Autosave.swift` 내의 `restoreSubtitleAutosaveRecovery()`, `dismissSubtitleAutosaveRecoveryPrompt()`, `checkSubtitleAutosaveRecoveryIfNeeded()` 메서드를 소거하거나, 내부적으로 팝업 표시 플래그(`subtitleAutosaveRecoveryPrompt`)를 건드리지 않도록 정리합니다.
     - `ContentViewModel+Ads.swift` 내의 `checkSubtitleAutosaveRecoveryAfterLaunchInterstitialIfReady()` 등 런칭 광고 완료 후의 복구 트리거 연쇄를 제거합니다.

2. **반드시 남겨야 할 Autosave Tracking 시스템 보존 경계**
   - 사용자 편집 중 예기치 않은 크래시나 백그라운드 강제 종료에 대비하기 위해, `ContentViewModel+Autosave.swift`의 디스크 자동 백업 루프(`scheduleAutosave()`, `writeAutosaveBackup()`)는 **온전히 살려서 계속 동작시켜야 합니다.**
   - **프로젝트 목록 브라우저 연동**:
     - [ProjectBrowserView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ProjectBrowserView.swift) (또는 `ProjectBrowserEntry` 구조체)에서 디스크상의 임시 저장본 메타데이터 타임스탬프(`lastAutosavedAt`)를 받아와 목록에 시간 정보("Temp Saved: HH:MM")로 포맷팅해 렌더링해야 합니다.

3. **테스트 코드 영향도 (XCTest Failures Warning)**
   - `ContentViewModelTests.swift` 에 수록된 복구 팝업 및 복구 대기 흐름 테스트(e.g., `testLaunchSkipsAutosaveRecoveryPromptWhenBackupHasNoSubtitles`, `testRequestingAutosaveRecoveryRestoreWaitsForAdBeforeApplyingBackup`)가 빌드 컴파일 에러 및 Assert 실패를 유발하게 됩니다.
   - **해결 방안**: 해당 팝업 트리거 단언문(Assert)들을 제거하고, 디스크에 임시저장 파일이 존재할 때 `ProjectBrowser`에 알맞은 최근 임시저장 시각 데이터가 반영되고 자동 로드에 정상 진입하는지를 검증하는 **신규 Rebaseline 테스트 케이스**로 대체 설계가 강제됩니다.

defer:
- 팝업이 제거됨에 따라, 복구 결합용 다국어 리소스(`AppUIStrings.subtitleAutosaveRecoveryTitle` 등)는 릴리즈 마이너 빌드 정리 시점에 일괄 청소하도록 보류(defer)합니다.

덱스 확인 포인트:
- **자동 복구 정책 결정**: 프로젝트 목록에서 사용자가 임시 저장된 프로젝트를 탭하여 진입할 때, 경고 창 없이 최신 임시저장 본을 자동으로 덮어써서 로드(Silent auto-restore)할 것인지, 혹은 진입 순간에만 국소적으로 복구 의사를 물어볼 것인지 UX 가이드라인 확정 필요.
