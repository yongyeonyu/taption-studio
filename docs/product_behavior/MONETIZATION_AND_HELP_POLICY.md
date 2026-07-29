# Monetization And Help Policy

## 목적
- Taption은 paid upfront 유료 앱으로 출시한다. 광고 기반 무료 플랜은 존재하지 않으며,
  광고 기능의 재도입·제안은 금지다(오너 확정). 수익화는 유료/프리미엄만 검토한다.
- 릴리즈에서 광고, 광고 동의, ATT, `Remove Ads` IAP를 사용자에게 노출하지 않는다.
- Help 메뉴는 대표님, 사용자, App Store 심사자가 모두 현재 기능을 이해할 수 있는 기준 문서 역할을 한다.

## 현재 상태 모델
- 소스 오너: `ios/Taption/Core/Common/Monetization/ProductManager.swift`와
  `ios/Taption/Core/Common/Monetization/FeatureAccessResolver.swift`.
- 정책 상수 오너는 `ProductManager.swift`의 `PaidPublicReleasePolicy`다
  (`isPaidUpfrontApp=true`, `includesOnDeviceRecognition=true`,
  `releaseAllowsAdSurfaces=false`, `releaseAllowsRemoveAdsProductSurface=false`,
  `releaseAllowsAdConsentSurfaces=false`).
- 유료 앱이므로 무료/유료 tiering이 없다. `ProductManager.featureAccessSnapshot`은
  `internalSettings`를 제외한 7개 기능(`voiceTools`, `finalCutProjectExport`,
  `lumaTools`, `videoWithSubtitlesExport`, `customFontImport`, `speakerSettings`,
  `iconAlignment`)을 `.enabled`로 반환한다(오너 2026-07-21 확정).
  `internalSettings`만 internal build 한정 진단 표면이다
  (`appEnvironment.supportsInternalBuildControls ? .enabled : .hidden` — 2026-07-30
  재확인, 심볼명 `isInternalBuild`는 오기였다).
- `ProductFeature` enum에는 위 8개 외에 구 `PremiumFeature`에서 병합된
  `speechRecognition` / `subtitleVideoExport` 2케이스가 더 있다. 이 둘은
  `FeatureAccessSnapshot`에 포함되지 않으므로 접근 판정 경로가 아니다
  (`typealias PremiumFeature = ProductFeature` 하위호환 심).
- 구 `FirstPublicReleasePolicy` / `MonetizationState` / `MonetizationPolicy` /
  `RemoveAdsStoreKitClient` / AdMob adapter 경계 코드는 앱 타깃에서 전부 삭제되었고
  되살리지 않는다. 필요 시 Git 이력에서만 조회한다.
- App Store metadata는 `Paid upfront`, IAP `None`, privacy label
  `Data Not Collected` 방향을 따른다.
- 릴리즈 표면 감사 스크립트: `python3 ios/Scripts/audit_paid_public_release_surface.py`
  (금지 토큰 `NSUserTrackingUsageDescription`, `SKAdNetworkItems`, `GoogleMobileAds` 등과
  위 `PaidPublicReleasePolicy` 상수값을 함께 검사).

## 광고·IAP 정책 (확정)
- 광고 SDK(GoogleMobileAds/UMP), ATT usage string, SKAdNetwork metadata, ad unit
  plist key는 코드·빌드 타깃 어디에도 존재하지 않으며 다시 추가하지 않는다.
- `Remove Ads` 류 구매/복원 UI와 IAP 흐름은 없다.
- 향후 Pro 기능 후보는 광고가 아니라 별도 paid add-on 또는 업데이트로만 검토하며,
  IAP를 추가하는 배치는 App Store metadata, review notes, Help, privacy copy,
  테스트를 같은 배치에서 함께 갱신해야 한다.

## Help 정책
- 앱에는 `Help` 메뉴 또는 Help 화면이 항상 있어야 한다
  (`ios/Taption/UI/Release/Components/Help/HelpScreenView.swift`).
- Help 본문 copy의 원본은 `Language/screens/help.json`이고, `ios/Scripts/build_localization.py`
  파이프라인으로 앱 번들 리소스가 된다. `ios/Taption/Core/Common/Help/HelpContent.swift`의
  `fallbackTopics`는 생성 리소스를 못 읽을 때만 쓰는 fail-safe다
  (따라서 현재 fallback 배열은 한국어·영어가 섞여 있다 — 다국어 원본은 `help.json`이 기준).
- Help 첫 화면에는 현재 가능한 기능과 제한사항을 짧게 보여준다.
- Help에는 Taption이 paid upfront/no-ad 앱이며 자동자막 / Auto Caption을 기본 포함한다는 점을 설명한다.
- Export Help는 SRT save, future video/subtitle-video export, cancel/retry 상태, 실패/취소 파일 미노출 조건을 설명한다.
- App Store 공개 설명은 현재 소스 copy와 현재 릴리즈 노트를 기준으로 한다.
- Help 기본 콘텐츠는 데스크탑 Help처럼 주제별 요약, 사용 방법, 예시, 참고사항으로 나누어 관리한다.
- Notion DB 기반 live Help 반영은 각 페이지의 `public_url`이 실제로 생성된 경우에만 동작한다. DB 업데이트 후 앱 반영이 필요하면 페이지를 웹에 게시한 뒤 `python3 ios/Scripts/sync_notion_help.py --import`로 공개 URL을 다시 흡수한다(`--import` / `--export` 2모드).
  - ⚠️ 미확인: 이 Notion 경로는 `HelpContent.swift`를 직접 갱신하도록 작성돼 있는데, 현재 copy 원본은 `Language/screens/help.json`이다. 두 경로 중 어느 쪽이 정본인지 오너 확인 필요.
- 기능 추가/삭제/유료 정책 변경 시 Help 업데이트가 없으면 해당 작업은 미완료로 본다.

## 자동 테스트 기준
- `ProductManager.featureAccessSnapshot`이 릴리즈 런타임에서 전 기능 `.enabled`를
  반환하는지, 광고·구매·업셀 표면이 존재하지 않는지 테스트한다.
- Help 화면에 현재 핵심 기능 항목이 존재하는지 테스트한다.
- AppVersion과 Help version 표시가 일치하는지 테스트한다.

## STT / full-test trigger checklist
- paid-first/no-ads code audit만으로 STT 또는 full regression을 자동 실행하지 않는다.
- STT-focused test는 `ios/Taption/Core/Release/Speech`, Whisper/Recognition ViewModel, Voice Input, STT progress/proof parser 등 speech owner 파일이 바뀐 경우에 실행한다.
- full simulator/device regression은 release-closeout proof gate가 명시적으로 요구하거나, speech/NLE/playback 변경이 public release behavior proof 범위를 넓힌 경우에만 실행한다.
- 이 배치처럼 monetization/help/copy/test surface만 바뀐 경우에는 focused monetization/help policy test를 우선하고, STT/full은 추천하지 않는다.

## 공식 기준
- Apple App Review Guidelines: https://developer.apple.com/app-store/review/guidelines/
- Apple App Privacy Details: https://developer.apple.com/app-store/app-privacy-details/
