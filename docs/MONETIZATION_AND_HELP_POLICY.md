# Monetization And Help Policy

## 목적
- 무료 버전에서도 광고 수익이 발생해야 한다.
- 유료 버전은 광고 제거와 고급 기능으로 추가 수익을 만든다.
- Help 메뉴는 대표님, 사용자, App Store 심사자가 모두 현재 기능을 이해할 수 있는 기준 문서 역할을 한다.

## 현재 상태 모델
- `MonetizationState`는 기본값을 `Free`로 둔다.
- 첫 유료 entitlement는 `Remove Ads`이며, active 상태에서는 상단 banner와 저장/출력 광고 gate가 제거된다. 저장 summary panel은 항상 유지한다.
- 무료 상태 광고 결정은 Home/Help banner, SRT 저장 short interstitial, video export 30초 rewarded ad, subtitle+video export 30초 rewarded ad로 나눈다.
- 출력 광고 정책은 `ExportOutputKind`와 `ExportMonetizationPolicy`를 기준으로 확정한다. 실제 export 상태 모델은 SRT, video, subtitle+video 모드별로 이 정책 request를 먼저 만든 뒤 광고 gate 또는 render 단계로 진입한다.
- `Remove Ads` active 상태는 Home/Help banner와 SRT/video/subtitle-video export gate를 모두 `none`으로 억제한다.
- Local StoreKit Testing 상품은 `Taption/Resources/StoreKit/RemoveAds.storekit`에 둔다.
- 실제 App Store Connect 상품 ID가 확정되기 전까지 `com.soseolgayumossi.easycaption.removeads`를 테스트 상품 ID로 사용한다.
- 현재 배치는 StoreKit 2 client 경계, local `.storekit` 상품, 구매/복원/current entitlement 결과 mapping, 앱 시작 entitlement 복원, transaction update listener, Taption AdMob app ID + Home Top Banner ad unit 기반 real Google Mobile Ads + UMP Home banner, SRT export ad gate placeholder, 로그/테스트 경계를 유지한다. 실제 App Store Connect 상품 연결은 이후 작업에서 다룬다.

## 무료 버전
- 기본 SRT 편집, 영상 열기, 기본 SRT 저장/공유를 제공한다.
- Home과 Help에는 상단 1줄 persistent banner 광고를 둔다.
- 전역 상단 banner는 Free 상태에서만 `panel.ad.banner` 실제 Google Mobile Ads anchored adaptive banner를 사용한다. 현재는 Taption AdMob app ID와 `Home Top Banner` ad unit으로 개발 중이며, `Remove Ads` active 상태에서는 hidden presentation으로 전환한다.
- SRT 저장/공유 전에는 changed subtitle count를 보여주는 save summary를 먼저 띄우고, Free 상태에서만 사용자의 Save/Save As 선택 뒤 짧은 interstitial 또는 rewarded ad gate를 둘 수 있다.
- 실제 AdMob SDK 도입 전 SRT 저장은 `panel.ad.export_gate` save summary를 먼저 보여주고, 사용자가 `Save` 또는 `Save As`를 고른 뒤 direct save 또는 iOS 문서 저장 시트로 진행한다.
- 일반 영상 출력과 자막+영상 출력은 무료 상태에서 30초 rewarded ad gate를 사용한다.
- 편집 중 세그먼트 드래그, Pencil split, 영상 재생 흐름에는 광고를 끼워 넣지 않는다.
- 광고가 로드되지 않아도 앱의 핵심 편집 데이터는 손상되면 안 된다.
- `Remove Ads` active 상태에서도 같은 save summary는 먼저 표시하되, short save ad decision은 `none`으로 억제된다.

## 유료 버전
- 첫 유료 상품은 `Remove Ads` non-consumable IAP로 둔다.
- 구매자는 상단 banner, short save, interstitial, rewarded export ad gate를 건너뛴다.
- 구매 복원은 앱 안에서 항상 가능해야 한다.
- Apple Speech auto-caption beta는 `Remove Ads`에 포함하지 않고, 추후 separate `Pro` feature로 분리한다.
- 향후 Pro 기능 후보는 MOV export, style presets, batch export, Apple Speech auto-caption, advanced waveform tools다.
- 구독은 지속적 가치가 명확해질 때만 검토하고, 단순 광고 제거는 일회성 구매를 우선한다.

## 광고 SDK 정책
- 우선 후보는 Google AdMob iOS SDK다.
- export gate용 `AdMobAdServing` adapter/protocol 경계는 그대로 유지하고, 현재 real SDK 연결은 Home top banner와 consent flow에만 먼저 적용한다.
- export gate placeholder adapter는 placement, ad format, required watch seconds, test unit id, result status만 반환하고 외부 광고 SDK를 호출하지 않는다. top banner만 실제 SDK 요청을 보낸다.
- 실제 AdMob SDK를 붙일 때는 placeholder adapter를 SDK adapter로 교체하되, `MonetizationPolicy`와 편집 UI는 같은 request/result 모델을 유지한다.
- Taption AdMob 계정의 live ad unit을 사용하되, 계정 승인 / 앱 검토 완료 전까지 실제 광고 게재가 제한될 수 있음을 전제로 검증한다.
- SDK 도입 시 `Info.plist`, SKAdNetwork, App Privacy, ATT 여부를 같은 배치에서 업데이트한다.
- 기본 방향은 non-personalized/contextual 광고 우선이다.
- ATT 결정은 archived `docs/old/ATT_DECISION.md`의 결론을 참고하되, 이 문서는 마지막 순위 historical draft로만 본다. v1은 ATT를 요청하지 않고,
  IDFA 접근과 `NSUserTrackingUsageDescription` 추가를 금지한다.
- App Privacy 초안은 archived `docs/old/APP_PRIVACY_DRAFT.md`에 보관한다. 현재 repo build는 real AdMob/UMP batch로 넘어왔으므로 archived draft를 live source of truth처럼 사용하면 안 된다.

## StoreKit 정책
- 앱 안 기능 해제와 광고 제거는 StoreKit 기반 In-App Purchase로 구현한다.
- StoreKit Testing으로 구매, 복원, 실패, 환불 상태를 먼저 검증한다.
- StoreKit 2 `Product.products(for:)`, purchase result, and current entitlements are wrapped behind `RemoveAdsStoreKitClient`.
- 앱 시작 시 `Transaction.currentEntitlements`를 한 번 확인해 새 기기/재설치 상태를 복원하고, 실행 중에는 `Transaction.updates`를 들어 외부 구매/취소/환불성 변경을 반영한다.
- 실제 상품 ID는 App Store Connect 앱 생성 후 확정한다.
- 유료 상태는 UI/UX/Core와 분리된 entitlement 모델로 관리한다.

## Help 정책
- 앱에는 `Help` 메뉴 또는 Help 화면이 항상 있어야 한다.
- Help UI 문구는 영어로 작성한다.
- Help 첫 화면에는 현재 가능한 기능과 제한사항을 짧게 보여준다.
- Help에는 광고 표시 시점과 `Remove Ads`의 효과를 명확히 설명한다.
- Export Help는 SRT save, future video/subtitle-video export, 30초 rewarded gate, cancel/retry 상태, 실패/취소 파일 미노출 조건을 설명한다.
- App Store 공개 설명 초안은 archived `docs/old/APP_STORE_COPY_DRAFT.md`에 보관한다. 실제 현재 shipping copy 판단은 active release note와 현재 기능 상태를 우선한다.
- Help 기본 콘텐츠는 데스크탑 Help처럼 주제별 요약, 사용 방법, 예시, 참고사항으로 나누어 관리한다.
- Notion DB 기반 live Help 반영은 각 페이지의 `public_url`이 실제로 생성된 경우에만 동작한다. DB 업데이트 후 앱 반영이 필요하면 페이지를 웹에 게시한 뒤 `python3 Scripts/sync_notion_help.py --import`로 공개 URL을 다시 흡수한다.
- 기능 추가/삭제/유료 정책 변경 시 Help 업데이트가 없으면 해당 작업은 미완료로 본다.

## 자동 테스트 기준
- 무료 상태에서 save summary가 먼저 표시되고, Save/Save As 선택 뒤에만 export ad gate가 호출되는지 테스트한다.
- 광고 제거 상태에서 같은 save summary는 표시되지만 ad gate는 `none`/skipped인지 테스트한다.
- `ExportOutputKind.srtDocument`는 Free에서 `short_interstitial`, `video`와 `subtitleVideo`는 Free에서 `rewarded_30s`와 required watch seconds `30`을 반환해야 한다.
- SRT save summary placeholder는 Free/Remove Ads 모두 표시되고, Free에서는 Save/Save As 선택 뒤 placeholder ad result를 기록한 후 direct save 또는 저장 시트를 열어야 한다.
- 실제 AdMob SDK 도입 전에는 placeholder adapter가 Free/Remove Ads 광고 결정을 올바른 request/result로 바꾸는지 테스트한다.
- local `.storekit` 파일에 `Remove Ads` non-consumable 상품이 있는지 테스트한다.
- StoreKit purchase/restore/pending/cancelled 결과가 `MonetizationState`로 올바르게 매핑되는지 테스트한다.
- 앱 시작 current entitlement 복원과 StoreKit transaction update가 `MonetizationState`와 광고 결정을 갱신하는지 테스트한다.
- Help 화면에 현재 핵심 기능 항목이 존재하는지 테스트한다.
- AppVersion과 Help version 표시가 일치하는지 테스트한다.

## 공식 기준
- Apple App Review Guidelines: https://developer.apple.com/app-store/review/guidelines/
- Apple StoreKit: https://developer.apple.com/documentation/storekit
- Apple App Privacy Details: https://developer.apple.com/app-store/app-privacy-details/
- Google AdMob iOS Quick Start: https://developers.google.com/admob/ios/quick-start
