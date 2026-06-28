DEX_REVIEW_READY
역할: 서린
범위: release-critical refactor batch around input/lifetime/gating (EditorCanvasView.swift, ContentViewModel.swift, AppEnvironment.swift)
읽은 파일:
- [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
- [AppEnvironment.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Utilities/AppEnvironment.swift)

결론:
정적 메모리 누수 취약점(Leak Candidates), 앱스토어 심사 대비 기능 제한 게이팅(Gating), 그리고 단위/통합 테스트에서 검출하기 힘든 시뮬레이터 상의 False-confidence 리스크에 대하여 철저한 검증 관점(QE skepticism)으로 분석하여 요약했습니다.

findings:

### 1. Leak Candidates (메모리 누수 의심 경로)
- **Coordinator & Closure Capture**:
  - `EditorCanvasView.swift` 내의 `updateTextInputNavigationClosures()` (747~764줄)는 `@StateObject textInputNavigationController`의 callback 클로저인 `onMoveUp`, `onMoveDown`, `onCommitQueuedVerticalNavigation` 등에 `self.moveKeyboardNavigationUp()` 형태로 struct self(또는 coordinate context)를 캡처하고 있습니다.
  - Swift 구조체(View) 자체는 값 복사되므로 순환 참조가 생기지 않는 것처럼 보이지만, SwiftUI가 내부적으로 View를 갱신할 때 StateObject가 클로저를 통해 이전 View 렌더 트리를 강하게 쥐고 있어 메모리가 불필요하게 유지되거나 Churn이 발생하는 leak candidate입니다.
- **Combine Notification Observation**:
  - `ContentViewModel.swift` 의 `progressObserver` (570~582줄)는 NotificationCenter 클로저 안에서 `[weak self]`로 캡처하여 안전하지만, View Disappear 시 `onDisappear` 체인에서 `pendingSubtitleEditTextFocusTask`가 명시적으로 취소(cancel)되지 않고 방치되면 late execution 시점에 무효화된 UI 상태를 붙잡는 leak을 초래할 수 있습니다.

### 2. Gating Risks (베타 및 관리자 기능 노출 리스크)
- **supportsInternalBuildControls vs isInternalBuild**:
  - `supportsInternalBuildControls`는 `channel == .internalBuild` 조건만 충족하면 어드민 오버라이드 여부에 무관하게 `true`가 됩니다.
  - 만약 Settings 화면 이외의 core 기능(예: Luma Project 스트리밍 ZIP export 등)에 `isInternalBuild` 대신 `supportsInternalBuildControls`를 사용해 gating할 경우, 어드민 승인이 없는 TestFlight 테스트 유저들에게 베타 기능이 노출될 심각한 리스크가 존재합니다.

### 3. False-Confidence Risks (단위 테스트의 맹점)
- **shouldResetAdminMode 가드 우회**:
  - `ContentViewModel.swift` 442줄에서 `shouldResetAdminMode` 판정 시 `XCTestCase`가 감지되면 어드민 리셋을 생킵(우회)합니다.
  - 이로 인해 단위 테스트 중 테스트 메서드 간에 `AppEnvironment.adminModeOverride` 상태가 공유되어, 이전 테스트의 오염된 어드민 상태가 다음 테스트에 영향을 줌에도 불구하고 테스트 슈트 전체가 통과하는 False-confidence 위험이 높습니다.

---

defer:
- `updateTextInputNavigationClosures` 의 클로저 바인딩 구조를 `@MainActor` isolated weak coordinator delegate 방식으로 완전히 교체하는 리팩토링은 1차 출시 이후(Post-release)로 유보합니다.

덱스 확인 포인트:
1. 배포 직전 `supportsInternalBuildControls` 가 사용된 모든 코드 검색(`rg`)을 수행하여, core business logic이나 UI 노출 영역에 잘못 쓰이지 않고 오직 `TaptionAppDelegate` 또는 내부 디버그 설정 화면 진입점에만 엄격하게 한정되어 쓰이고 있는지 교차 검증 필요.
2. `ContentViewModelTests` 의 `tearDown` 단계에서 `AppEnvironment.adminModeOverride = nil`을 글로벌 가드로 강제하여 테스트 오염 원천 차단 여부 점검.
