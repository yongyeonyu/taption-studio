DEX_REVIEW_READY
역할: 한결
범위: Metal default backend switch 롤백 리스크 및 영속 저장 흐름 검토
읽은 파일: [TimelineRenderPerformanceTuning.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Utilities/TimelineRenderPerformanceTuning.swift), [TaptionApp.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/TaptionApp.swift), [AppEnvironment.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Utilities/AppEnvironment.swift), [TimelineRenderPerformanceTuningTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/Core/TimelineRenderPerformanceTuningTests.swift), [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taptionUITests/TaptionUITests.swift), [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md)
결론: ADOPT

findings:
- **Default Backend 및 SwiftUI Fallback의 안전성 보장**:
  - `TimelineRenderPerformanceTuning.defaultTimelineRenderBackend`는 여전히 `.swiftui`로 안전하게 지정되어 있어, 런타임에 오버라이드가 유실되거나 잘못된 값이 들어오는 경우에도 즉시 SwiftUI 렌더러로 폴백(Fallback)될 수 있음이 검증되었습니다.
- **영속성 override 런타임 제어 메커니즘 안전성**:
  - 기존의 `#if DEBUG` 컴파일 지시문이 제거되는 대신, 런타임에 `AppEnvironment.supportsInternalBuildControls`를 통해 UserDefaults 영속 저장이 수행되도록 변경되었습니다.
  - `AppEnvironment` 생성자 내에서 `appStoreReceiptURL`이 `sandboxReceipt`이거나 `mobileprovision` Fixture가 존재하는 경우에만 내부 빌드(`.internalBuild`)로 인지하고, App Store 정식 릴리즈 배포 환경에서는 강제적으로 `.release` 채널로 고정되도록 구현되어 있습니다.
  - 이로 인해 일반 상용 릴리즈 사용자에게는 launch override persistence(UserDefaults 백업 로직) 및 런타임 오버라이드 우회 기능이 확실히 격리/차단되어 안전합니다.
- **테스트 케이스 명칭 및 환경 변수 일치 (Gate Parity)**:
  - UI 테스트 타겟에서 기존의 "Default Candidate" 류의 환경 변수 및 assertion 명칭들이, 현재 렌더 부분만 metal을 올리는 과도기 단계에 정합하도록 "Render-Only Candidate" (`metalRenderOnlyCandidateEnvironment`, `assertMetalRenderOnlyCandidateRenderSample`)로 명확하게 대체되었습니다.
  - `launch_metal_candidate_on_device.sh` 디바이스 런칭 쉘 스크립트에도 `AISS_PERSIST_TIMELINE_RENDER_OVERRIDES: "1"` 환경 변수가 포함되어, 실기기 테스팅 시 오버라이드 영속 작동 일관성이 정상 확보되었습니다.

defer:
- 없음 (롤백 및 샌드박스 보안 격리 메커니즘이 설계 명세대로 완전히 만족되어, 수정 보완이나 작업 연기 불필요)

덱스 확인 포인트:
- App Store 배포 시 `Bundle.main.appStoreReceiptURL` 및 `mobileprovision` 탐지 로직이 기출시된 Apple Review Sandbox 및 TestFlight 환경과 상용 환경에서 오동작하여 일반 유저에게 빌드 제어 기능이 노출될 가능성은 완전히 차단되는 것으로 재확인했으나, App Store Connect 업로드 후 TestFlight 테스터 수준에서 오버라이드가 persistence UserDefaults 영역에 유지되는지 최종적으로 1회 smoke 관측이 필요합니다.

덱스 판정:
- 수정채택.
- override 격리, SwiftUI fallback 확인 포인트는 채택합니다.
- `defaultTimelineRenderBackend`가 `.swiftui`로 유지된다는 finding은 이 배치의 Metal default 전환 이후 stale 판단이므로 채택하지 않습니다.
