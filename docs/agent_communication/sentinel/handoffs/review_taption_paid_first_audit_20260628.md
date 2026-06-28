DEX_REVIEW_READY
역할: 서린 (QA Skepticism)
범위: C105 release-adjacent paid-first audit
읽은 파일:
- [ProductSurfaceGatingPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Monetization/ProductSurfaceGatingPolicy.swift)
- [MonetizationState.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Monetization/MonetizationState.swift)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)

결론:
유료 선결제 앱 출시 정책(`paid-upfront no-ads public product`)에 따른 광고 및 스토어킷 노출 요소를 코드 수준에서 분석한 결과, 정책 플래그(`FirstPublicReleasePolicy.isPaidUpfrontApp = true`)에 의해 런타임 제어는 처리되나 잔존하는 SDK 초기화 코드 및 StoreKit 모듈의 심사 거절 리스크를 식별했습니다. 또한 C105 배치 작업 완료 시 구동해야 할 STT/Full-Validation 트리거 체크리스트를 제안합니다.

findings:
1. **광고/Remove Ads 노출 요소 오딧 결과 (Ad/Upsell Exposure)**
   - **Consent prewarm 리스크**: `ContentView.swift` 에서 `AdMobConsentManager.shared`가 광고 미노출 환경(유료 앱)임에도 prewarm 형태로 초기화되고 있습니다. AdMob SDK의 prewarm 동작이 런타임에 불필요하게 돌게 되어 App Store 개인정보 보호 심사 시 불필요한 트래킹 동의 팝업 유발 등의 리스크가 있습니다.
   - **StoreKit 잔존 스트링 및 파일**: `RemoveAdsStoreKit.swift` 와 `MonetizationPlan.removeAds` 가 타겟에 포함되어 있습니다. 비록 `releaseAllowsRemoveAdsProductSurface` 가 `false`로 차단되어 있으나 스토어 상의 찌꺼기 스트링이나 템플릿 인앱 상품으로 유입될 가능성을 완전히 배제해야 합니다.

2. **C105/NLE 배치 검증용 STT / Full-Validation 트리거 체크리스트 (Draft)**
   - **트리거 조건 1: NLE UI Viewport components 변경**
     - 대상: `SubtitleFrameTrackView`, `TimelinePlayheadView` 등
     - 검증 플랜: `basic` device validation 구동하여 widget out-of-bounds 스크린샷 캡처 및 좌표 정합성 검증.
   - **트리거 조건 2: off-main thread 및 비동기 캐시 최적화 적용**
     - 대상: `StyledSubtitleTextView` 텍스트 레이아웃 계산 오프로딩 적용
     - 검증 플랜: `full` device validation을 트리거하여 실기기 재생 중 `playback_cache_rebuild_events = 0` 및 CPU p95의 피크 수치 개선 통계를 의무적으로 분석기 로그에서 입증.
   - **트리거 조건 3: 실시간 STT + Playback 동시성**
     - 대상: Core 스레드 상의 data model / ContentView 관련 로직 갱신 시
     - 검증 플랜: 실시간으로 자막이 추가되는 progressive STT 구동 중, playback Seek/Scrub 제스처를 동시 실행할 때 데드락이나 UI 스레드 블로킹이 발생하지 않음을 XCUI 수준에서 전체 시뮬레이션(full validation)으로 검증.

defer: (none)
덱스 확인 포인트:
- 유료 버전 앱의 완벽한 Release Closeout을 위해, 단순히 Gating Policy 플래그만 끄는 것이 아니라 앱 진입점(`ContentView`)에서 `AdMobConsentManager.shared` 의 prewarm 초기화 및 AdMob SDK Info.plist Key 의 실존 여부를 심사 전에 완전히 제거해야 합니다.
