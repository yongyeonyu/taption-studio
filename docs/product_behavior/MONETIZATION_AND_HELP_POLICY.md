# Monetization And Help Policy

## 목적
- 첫 공개 릴리즈는 무료 광고 기반 앱이 아니라 paid upfront 앱으로 출시한다.
- 첫 공개 릴리즈에서는 광고, 광고 동의, ATT, `Remove Ads` IAP를 사용자에게 노출하지 않는다.
- Help 메뉴는 대표님, 사용자, App Store 심사자가 모두 현재 기능을 이해할 수 있는 기준 문서 역할을 한다.

## 현재 상태 모델
- `FirstPublicReleasePolicy`가 첫 공개 릴리즈의 source of truth다.
- 릴리즈 런타임에서 `MonetizationState.free`는 `paid_upfront_app` source의 `remove_ads` 상태로 해석된다.
- `MonetizationPolicy`, `ExportOutputKind`, `ExportMonetizationPolicy`, StoreKit, AdMob adapter 경계는 legacy/future 검증용으로 보존하지만 첫 공개 릴리즈 critical path가 아니다.
- XCTest에서는 기존 무료 광고 플랜 테스트를 유지하기 위해 free/ad/IAP 경로를 계속 호출할 수 있다. 이는 release runtime truth가 아니라 regression boundary다.
- 첫 공개 릴리즈 App Store metadata는 `Paid upfront`, IAP `None for first public release`, privacy label `Data Not Collected` 방향을 따른다.

## 무료 버전
- 첫 공개 릴리즈에는 무료 광고 버전을 두지 않는다.
- 향후 무료/광고 플랜을 되살리려면 App Privacy, ATT, UMP, AdMob unit, Help, App Review notes를 새 배치에서 다시 승인해야 한다.

## 유료 버전
- 첫 유료 모델은 앱 자체의 paid upfront 가격이다.
- 앱 안에서는 `Remove Ads` 구매/복원 UI를 첫 공개 릴리즈에 노출하지 않는다.
- 구매자는 광고를 제거하는 것이 아니라 광고 없는 앱을 처음부터 구매한다.
- 자동자막 / Auto Caption은 paid upfront 앱의 기본 포함 기능으로 본다.
- 향후 Pro 기능 후보는 별도 paid add-on 또는 업데이트로만 검토한다.

## 광고 SDK 정책
- 첫 공개 릴리즈 런타임에서는 `allowsAdSurfaces == false`다.
- 앱 시작 interstitial, Home banner, Help banner, SRT export gate, video export rewarded gate, subtitle-video rewarded gate는 모두 release runtime에서 꺼진다.
- AdMob/UMP/ATT 문서는 legacy/future reference이며, first public build의 active App Review path가 아니다.
- AdMob SDK 경계 코드는 future regression boundary로 남기되, first public build target에는 GoogleMobileAds/UMP package link, AdMob app id, ad unit plist key, ATT usage string, SKAdNetwork metadata를 포함하지 않는다.
- 향후 ad-supported/free build를 다시 열려면 SDK/package link, Info.plist metadata, privacy copy, Help, review notes, account proof를 같은 명시적 배치에서 재도입한다.

## StoreKit 정책
- 첫 공개 릴리즈에서는 `RemoveAdsStoreKitClient`를 사용자 흐름에 연결하지 않는다.
- StoreKit Testing과 `RemoveAds.storekit`은 legacy/future regression boundary로 보존한다.
- 향후 IAP를 추가하려면 App Store metadata, review notes, Help, privacy copy, 테스트를 같은 배치에서 다시 갱신한다.

## Help 정책
- 앱에는 `Help` 메뉴 또는 Help 화면이 항상 있어야 한다.
- Help UI 문구는 영어로 작성한다.
- Help 첫 화면에는 현재 가능한 기능과 제한사항을 짧게 보여준다.
- Help에는 첫 공개 릴리즈가 paid upfront/no-ad 앱이며 자동자막 / Auto Caption을 포함한다는 점을 설명한다.
- Export Help는 SRT save, future video/subtitle-video export, cancel/retry 상태, 실패/취소 파일 미노출 조건을 설명한다.
- App Store 공개 설명 초안은 archived `docs/archive_legacy/APP_STORE_COPY_DRAFT.md`에 보관한다. 실제 현재 shipping copy 판단은 active release note와 현재 기능 상태를 우선한다.
- Help 기본 콘텐츠는 데스크탑 Help처럼 주제별 요약, 사용 방법, 예시, 참고사항으로 나누어 관리한다.
- Notion DB 기반 live Help 반영은 각 페이지의 `public_url`이 실제로 생성된 경우에만 동작한다. DB 업데이트 후 앱 반영이 필요하면 페이지를 웹에 게시한 뒤 `python3 Scripts/sync_notion_help.py --import`로 공개 URL을 다시 흡수한다.
- 기능 추가/삭제/유료 정책 변경 시 Help 업데이트가 없으면 해당 작업은 미완료로 본다.

## 자동 테스트 기준
- `FirstPublicReleasePolicy`가 release runtime에서 `.paidUpfrontActive`를 반환하고 모든 광고 decision을 `none`으로 만드는지 테스트한다.
- ViewModel paid-first 상태에서 SRT export ad request, home banner, launch interstitial, premium upsell이 노출되지 않는지 테스트한다.
- legacy free/ad/IAP 테스트는 XCTest regression boundary로 유지하되 release runtime proof와 섞어 보고하지 않는다.
- Help 화면에 현재 핵심 기능 항목이 존재하는지 테스트한다.
- AppVersion과 Help version 표시가 일치하는지 테스트한다.

## STT / full-test trigger checklist
- paid-first/no-ads code audit만으로 STT 또는 full regression을 자동 실행하지 않는다.
- STT-focused test는 `ios/Taption/Core/Common/Speech`, Whisper/Recognition ViewModel, Voice Input, STT progress/proof parser 등 speech owner 파일이 바뀐 경우에 실행한다.
- full simulator/device regression은 release-closeout proof gate가 명시적으로 요구하거나, speech/NLE/playback 변경이 public release behavior proof 범위를 넓힌 경우에만 실행한다.
- 이 배치처럼 monetization/help/copy/test surface만 바뀐 경우에는 focused monetization/help policy test를 우선하고, STT/full은 추천하지 않는다.

## 공식 기준
- Apple App Review Guidelines: https://developer.apple.com/app-store/review/guidelines/
- Apple StoreKit: https://developer.apple.com/documentation/storekit
- Apple App Privacy Details: https://developer.apple.com/app-store/app-privacy-details/
- Google AdMob iOS Quick Start: https://developers.google.com/admob/ios/quick-start
