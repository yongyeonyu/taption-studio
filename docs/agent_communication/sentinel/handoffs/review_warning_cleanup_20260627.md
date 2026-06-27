DEX_REVIEW_READY
역할: 유진 (editor workflow / interaction clarity)
범위: test gap / warning cleanup candidate review
읽은 파일:
- [docs/planning_queue/lesson_n_learned.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/lesson_n_learned.md)
- [docs/release_notes/RELEASE_v01.00.08.md](file:///Users/u_mo_c/Documents/taption/docs/release_notes/RELEASE_v01.00.08.md)
- [ios/Reports/Logs/device-build.log](file:///Users/u_mo_c/Documents/taption/ios/Reports/Logs/device-build.log)

결론:
Taption iOS 빌드 및 테스트 환경에 존재하는 SDK Deprecated 경고와 비동기 동시성(non-Sendable) 캡처 리스크를 분석하고, 릴리즈 빌드의 안정성을 극대화하기 위해 즉각 적용할 수 있는 **작은 follow-up 숙제 3개**를 우선순위 순으로 수립했습니다.

findings:
### [우선순위 1] AVAssetExportSession 비동기 API 전환 및 Non-Sendable 클로저 경고 수리
- **발견된 경고**: `BurnedSubtitleVideoExportRenderer.swift` 등에서 비디오 자막 합성 내보내기 수행 시, `exportAsynchronously(completionHandler:)`, `status`, `error` 속성의 iOS 18.0 deprecation 경고가 다량 수반됩니다. 또한 이들을 Swift Task 클로저 내에서 참조할 때 `@Sendable` 캡처에 따른 non-Sendable type 경고가 추가로 잔류합니다.
- **숙제 범위**:
  - `AVAssetExportSession` 내보내기를 `export(to:as:) async throws` 기반의 iOS 18 API로 교체합니다.
  - 내보내기 컴플리션 단의 상태 확인 논리를 비동기 await 구문으로 통합하고, 세션 인스턴스를 동시성 캡처 범위 바깥으로 격리시켜 스레드 안전성(Race Condition)을 보장합니다.

### [우선순위 2] AVMetadataItem 비동기 프로퍼티 로드 적용 (메인스레드 블로킹 해소)
- **발견된 경고**: `VideoFileMetadata.swift` 등에서 로드된 미디어의 세부 스펙(해상도, 코덱 정보 등)을 가져올 때 `stringValue`, `numberValue` 등 동기 프로퍼티에 접근함으로써 iOS 18+ deprecated 경고를 유발합니다. 이는 대용량 미디어 임포트 시 메인 스레드 멈춤(Hitch) 현상을 유발하는 Test Gap입니다.
- **숙제 범위**:
  - `metadataItem.load(.value)` 및 `load(.commonKey)` 비동기 메서드를 사용하여 메타데이터 수집 단계를 async-await 패턴으로 리팩토링합니다.
  - 미디어 브라우저 임포트 직후의 UI 레이아웃 갱신 흐름이 메타데이터 추출 지연에 간섭받지 않도록 비동기 처리를 정비합니다.

### [우선순위 3] Bundle appStoreReceiptURL Deprecation 및 Billing API 이주
- **발견된 경고**: `MonetizationManager` 또는 Receipt validation 코드 단에서 결제 영수증 조회를 위해 `Bundle.main.appStoreReceiptURL` 에 동기 접근함으로써 deprecation warning이 누적됩니다.
- **숙제 범위**:
  - StoreKit 1 기반의 레거시 영수증 조회 코드 경로를 StoreKit 2 (`Transaction.currentEntitlements`) 기반의 모던 API로 전환합니다.
  - paid-first 출시에 맞게 App Store 결제 영수증 검증 단위를 non-consumable 검사 대신 최신 dynamic entitlement query로 단일화합니다.

defer:
- GoogleMobileAds umbrella header 관련 경고는 Taption의 소스코드가 아닌 AdMob 외부 CocoaPods SDK 내부 헤더에서 기인한 것이므로, 자체 코드 수정 범주에서 제외하고 추후 SDK patch 릴리즈 시 업데이트하도록 보류(defer)합니다.

덱스 확인 포인트:
- **iOS Target Baseline**: 릴리즈 경고를 완벽히 제거하기 위해 iOS 18.0 미만 하위 호환성 분기를 과감히 배제하고, `load(.value)` 및 async export API를 unconditional하게 적용할 것인지 합의 필요.
- **테스트 케이스 커버리지**: 비동기 메타데이터 전환 후 `ContentViewModelTests`의 미디어 로드 검증 Assert에서 타임아웃 마진을 비동기 주기에 맞춰 재조정할 것인지 결정.
