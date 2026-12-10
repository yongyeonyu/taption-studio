# Monetization And Help Policy

## 목적
- 첫 공개 출시(iPad)는 **paid upfront 유료 앱**이다(오너 결정 2026-12-06, `RESUB1206`;
  2026-12-01의 출시 기념 무료 결정 `FREREL1201`을 대체한다). 모든 기능을 열고 인앱
  구매·구독·광고가 없다. 가격은 App Store Connect에서 대표님이 정한다(2026-12-04 읽은 값:
  한국 22,000원, 미국 US$14.99).
  광고 기반 플랜은 존재하지 않으며, 광고 기능의 재도입·제안은 금지다(오너 확정).
  수익화는 유료/프리미엄만 검토한다.
- `PaidPublicReleasePolicy.isPaidUpfrontApp=true`는 그대로 둔다.
  이 값이 `isPremiumActive`로 이어져 모든 기능을 여는 스위치이므로, 끄면 기능이 잠긴다.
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
  `iconAlignment`)을 `.enabled`로 반환한다.
  `internalSettings`만 internal build 한정 진단 표면이다
  (`appEnvironment.supportsInternalBuildControls ? .enabled : .hidden`).
- `ProductFeature` enum에는 위 8개 외에
  `speechRecognition` / `subtitleVideoExport` 2케이스가 더 있다. 이 둘은
  `FeatureAccessSnapshot`에 포함되지 않으므로 접근 판정 경로가 아니다
  (`typealias PremiumFeature = ProductFeature`).
- 앱 타깃에는 `FirstPublicReleasePolicy`, `MonetizationState`,
  `MonetizationPolicy`, `RemoveAdsStoreKitClient` 또는 AdMob adapter를 두지
  않는다.
- App Store metadata는 `Paid upfront`, IAP `None`을 따른다. App Store
  Connect 가격은 유료다(00.03.79 (387), 2026-12-08 판매 중 확인). 개인정보 라벨은
  문제 신고가 PostHog로 가므로 "진단 정보, 수집함, 신원과 연결 안 함"이다
  (`BGXPOS1126`; 소스의 `AppStoreSubmissionMetadata.privacyLabel` 문자열은 아직
  `Data Not Collected`이고, 라벨 입력은 대표님이 웹에서 한다).
- 사용 통계 스위치(`PHG1208A01`, 대표 2026-12-08): 설정의 "익명 사용 통계
  보내기"는 기본 켜짐이고, 끄면 사용 이벤트를 한 건도 보내지 않는다. 문제
  신고는 이 스위치와 무관하다.
- 수집 범위(`PHG1208A01`, 대표 2026-12-08): 진단(문제 신고, 사용자가 보낼 때만)
  + **익명 사용 흐름**(앱 시작, 화면 진입, 끝난 기능, 사용자에게 보인 실패,
  오래 걸린 작업). 설치 단위 무작위 ID, 사람 프로필 없음, 세션 리플레이와 자동
  화면 수집 없음. 영상·자막·파일 이름·프로젝트 이름은 보내지 않는다. 허용 속성은
  `FinalierAnalytics.allowedPropertyKeys` 한 곳이 소유한다. 이 변경이 들어간
  빌드를 제출하기 전에 라벨에 "제품 상호작용(분석, 신원과 연결 안 함)"을 더하고
  공개 개인정보 페이지와 심사 노트를 맞춘다(대표님 입력, 초안은
  `ios/Reports/PHG1208A01/result.md`). 첫 유료 출시의 가격과 기기 범위는
  `docs/planning_queue/ACTION_ITEMS.md` `RB-002`가 소유한다.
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
  `fallbackTopics`는 생성 리소스를 못 읽을 때만 쓰는 fail-safe이며 copy의 원본이 아니다.
- Help 첫 화면에는 현재 가능한 기능과 제한사항을 짧게 보여준다.
- Help에는 FINALiER가 유료 앱이고 광고·인앱 구매가 없으며 자동자막 / Auto Caption을 기본 포함한다는 점을 설명한다.
- Export Help는 SRT, video, subtitle-overlay/burn-in export, cancel/retry 상태,
  실패·취소 파일 미노출 조건을 설명한다.
- App Store 공개 설명은 현재 소스 copy와 현재 릴리즈 노트를 기준으로 한다.
- Help 기본 콘텐츠는 데스크탑 Help처럼 주제별 요약, 사용 방법, 예시, 참고사항으로 나누어 관리한다.
- `ios/Scripts/sync_notion_help.py`는 Notion과 `HelpContent.swift` 사이의 개발자 초안
  도구이며 `help.json`을 쓰지 않으므로 앱 copy 파이프라인의 입력이 아니다. 앱 Help copy
  변경에는 실행하지 않는다. Notion은 참고/초안 소스일 수 있지만 앱 copy의 정본이 아니다.
- Xcode Cloud와 배포 빌드는 Notion, 네트워크 또는 외부 secret으로 Help를
  가져오지 않는다. `ci_pre_xcodebuild.sh`는 커밋된 language catalog와 생성
  리소스 및 현재 문서의 정합성만 읽기 전용으로 검사해야 한다.
- Notion에서 초안을 가져오는 작업은 개발자가 명시적으로 실행하고 결과를
  `help.json`에 검토·반영·커밋한 뒤에만 배포 입력이 될 수 있다.
- 기능 추가/삭제/유료 정책 변경 시 Help 업데이트가 없으면 해당 작업은 미완료로 본다.

## 자동 테스트 기준
- `ProductManager.featureAccessSnapshot`이 릴리즈 런타임에서 전 기능 `.enabled`를
  반환하는지, 광고·구매·업셀 표면이 존재하지 않는지 테스트한다.
- Help 화면에 현재 핵심 기능 항목이 존재하는지 테스트한다.
- AppVersion과 Help version 표시가 일치하는지 테스트한다.

## 공식 기준
- Apple App Review Guidelines: https://developer.apple.com/app-store/review/guidelines/
- Apple App Privacy Details: https://developer.apple.com/app-store/app-privacy-details/
