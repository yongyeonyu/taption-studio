DEX_REVIEW_READY
역할: 한결
범위: state ownership, lifecycle, rollback-risk (ContentViewModel.swift, EditorCanvasView.swift, AppEnvironment.swift, AdminEnvironment.swift)
읽은 파일:
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
- [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)
- [AppEnvironment.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Utilities/AppEnvironment.swift)
- [AdminEnvironment.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/AdminEnvironment.swift)

결론:
`AppEnvironment` 메모리 내 1회성 상태(admin override) 관리의 스레드 안전성 취약점, 비동기 Blur 신호와 포커스 전이 시의 롤백 레이스 위험성, 그리고 deinit 시 background task 및 partial output의 완벽한 리소스 회수 흐름을 감사했습니다.

findings:

### 1. State Ownership 및 Thread Safety (AppEnvironment & AdminEnvironment)
- **현황**:
  - `AppEnvironment.swift` 의 `isInternalBuild`와 `adminModeOverride` 속성은 `AdminEnvironment.swift` 의 `nonisolated(unsafe) public static var adminModeOverride: Bool?` 상태를 직접 참조하여 1회성 메모리 플래그로 동작합니다.
- **리스크**:
  - `@MainActor`가 아닌 백그라운드 스레드에서 `AppEnvironment.current.isInternalBuild` 또는 `isInternalBuild`에 접근할 때, 스레드 안전성 가드 없이 `nonisolated(unsafe)` 변수를 직접 리드/라이트하므로 데이터 레이스 및 Swift 6 엄격 동시성 위반 가능성이 잠재되어 있습니다.
- **대응 방향**:
  - `adminModeOverride`를 OS-level atomic boolean 또는 MainActor-isolated configuration으로 격상시키는 조치가 필요합니다. (Release build에서는 override 자체가 비활성화되어 무결하지만, Internal build 테스트 시 락 레이스 유발 가능)

### 2. Lifecycle & Resources Cleanups (ContentViewModel)
- **현황**:
  - `ContentViewModel` 초기화 시 App Store 배포 빌드의 안전을 위해 `AppEnvironment.adminModeOverride = nil` 및 `ProductManager`/`MonetizationManager` Defaults 강제 초기화(`resetToChannelDefaults()`)가 기동되어 어드민 상태 오염을 철저하게 방지하고 있습니다.
  - `deinit` 블록에서 `mediaOpenPreparationTask`, `waveformLoadTask`, `activeAV1TranscodeTask` 등의 background Task를 명시적으로 cancel하고, partial output URL 고아 파일 삭제를 Task 컨텍스트를 분리하여 수행하고 있습니다.
- **리스크**:
  - `deinit` 중 `MainActor` context 비동기 cleanup Task가 기동될 때 `transcodeService` 등 deallocating 객체를 강한 참조 캡처할 경우, 객체 완전 해제 시점이 꼬이는 lifecycle reference cycle 리스크가 존재할 수 있습니다.

### 3. Rollback Risk (Editor Canvas & Fast Navigation)
- **현황**:
  - 플로팅 `<<` / `>>` 버튼 탭을 통한 빠른 세그먼트 간 이동 시, `beginSubtitleTextEditingCommon`이 실행되어 `editorMode`는 신규 ID로 선제 갱신되지만, 이전 텍스트 필드의 focus 해제에 따른 비동기 blur 노티피케이션(`handleTextFocusChanged`)이 뒤늦게 메인 런루프에 도달합니다.
- **리스크**:
  - 이 스탈(stale)한 blur 노티가 이전 ID를 전달하므로 `keepsKeyboardLockedDuringTextEditing` 방어 분기를 타지 못하고, `textInputNavigationController`의 Interaction이 조기 강제 해제되어 `editorMode = .normal`로 튕기는 롤백 위험이 남아 있습니다.

---

safe-now vs defer:
- **Safe-now (즉시 조치 권장)**:
  - `ContentViewModel`의 `deinit` 캡처 리스트에 `[weak transcodeService = activeAV1TranscodeService]` 처럼 약한 참조로 background cleanup task를 기동하도록 하여 lifecycle leak 방지.
- **Defer (유보 가능)**:
  - `AdminEnvironment` 내 static configuration 상태의 complete MainActor isolation 또는 lock 동기화는 post-release 시점으로 유보 가능.

validation hints:
- **자동화 단위 테스트**:
  - `FeatureAccessResolverTests.swift` 내의 adminModeOverride mock context가 clean setup 상태인지 검증.
  - `ContentViewModelTests+Monetization.swift` 에서 `adminModeOverrideResetEnabledInTests` 활성 시 adminMode가 `nil`로 붕괴 복귀하는지 단언 검증.
