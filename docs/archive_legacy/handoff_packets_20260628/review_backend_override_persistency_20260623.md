DEX_REVIEW_READY
역할: 한결
범위: Backend override loss in Release/TestFlight builds due to #if DEBUG compiler directives
읽은 파일: [TimelineRenderPerformanceTuning.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Utilities/TimelineRenderPerformanceTuning.swift)
결론: ADOPT

findings:
- **DEBUG 매크로 종속 영속성**:
  - `TimelineRenderPerformanceTuning.swift` 내부에서 devicectl 주입 세팅을 UserDefaults로 캐싱하여 유지시키는 `persistLaunchEnvironmentOverrides`, `clearPersistedLaunchEnvironmentOverrides` 및 `persistedEnvironmentValue` 메서드가 전체적으로 `#if DEBUG` 매크로에 둘러싸여 있습니다.
- **테스트플라이트 및 실기기 배포 시 유실**:
  - 이로 인해, Release/TestFlight 구성으로 빌드된 디바이스에 `launch_metal_candidate_on_device.sh` 스크립트를 사용하여 일회성으로 `AISS_PERSIST_TIMELINE_RENDER_OVERRIDES=1` 환경변수를 전달하더라도, 실제 단말에서는 컴파일 제외로 인해 UserDefaults 데이터베이스에 세팅이 저장되지 않고 무시되어 매 실행마다 디폴트 세팅으로 롤백되는 유실 현상이 유발됩니다.

defer:
- **최소 패치 후보 설계**:
  1. **#if DEBUG 조건 제거**: 해당 영속성 관련 핵심 헬퍼들(`persistLaunchEnvironmentOverrides` 등)에서 `#if DEBUG` 분기를 안전하게 제거하여 TestFlight/AdHoc 빌드 구성에서도 로직이 정상 작동하도록 환경을 통합합니다.
  2. **Internal 빌드 게이팅 적용**: 프로덕션 실전 스토어 릴리즈 유저에게 영속 백엔드 변조 기능이 열리는 것을 제한하기 위해, `AppEnvironment.shared.isInternalBuild` 또는 `AppUILocalization.isBetaOrInternal` 조건을 확인하여 검증 단말에서만 활성화될 수 있게 조건식을 격리합니다.

덱스 확인 포인트:
- TestFlight 빌드에서 devicectl을 통해 Metal backend 지시를 1회 주입하고 기기를 완전히 껐다 켰을 때, UserDefaults로부터 설정을 정상 로드하여 Metal Timeline 모드가 유지되는지 확인해야 합니다.
