# Phase 15 — Release Readiness Gate (Paid-Upfront, No-Ads First Public Release)

목적: 첫 공개 릴리즈(유료 선불·무광고, iPad) 표면 클린업의 **현재 구현 상태를
검증(verify-before-edit)** 하고, 남은 작업을 **오너 결정**과 **Dex 기기검증**으로
분리해 게이트한다. 정책 근거는 [`docs/product_behavior/MONETIZATION_AND_HELP_POLICY.md`](../../docs/product_behavior/MONETIZATION_AND_HELP_POLICY.md).

> 핵심 결론: Phase 15 "표면 클린업"의 소스·카피·App Store 메타·테스트·빌드
> 링크 정책은 **이미 코드베이스에 구현·검증되어 있다**. 신규 소스 편집은 필요
> 없으며(코드베이스가 문서보다 앞섬), 남은 것은 오너 확정 값과 실기기 검증이다.

## A. 검증 완료 — 소스/카피/빌드 (KPD, device-free)

`FirstPublicReleasePolicy`가 첫 공개 릴리즈의 single source of truth이며 릴리즈
런타임에서 모든 광고/Remove Ads/동의 표면을 끈다.

| 표면 | 릴리즈 동작 | 근거 (file:line) |
|---|---|---|
| 릴리즈 런타임 상태 | `.free` → `.paidUpfrontActive`(removesAds) | `Taption/Core/Common/Monetization/MonetizationState.swift:110` |
| Ad surfaces 플래그 | `releaseAllowsAdSurfaces = false` | `MonetizationState.swift:106` |
| Remove Ads 제품 표면 | `releaseAllowsRemoveAdsProductSurface = false` | `MonetizationState.swift:107` |
| 광고 동의/ATT/UMP | `releaseAllowsAdConsentSurfaces = false` | `MonetizationState.swift:108`, `AdMobConsentManager.swift:27` |
| 앱시작 인터스티셜 | `allowsAdSurfaces` 게이트로 억제 | `ContentViewModel+Ads.swift:11,48,312,326` |
| 홈 배너 | `decision.shouldShowAd=false` → `isVisible=false` | `ContentViewModel+Export.swift:402`; presentation source |
| Remove Ads 구매/복원/프롬프트/복원루프 | 전 진입점이 `allowsRemoveAdsProductSurface` 게이트 | `ContentViewModel+Monetization.swift:122,155,182,211,235,254,276` |
| 세션 종료 광고 | resolved `paidUpfrontActive`에서 no-ad | `ContentViewModel+Ads.swift:379` |
| Ad SDK 링크 | GoogleMobileAds/UMP **미링크** → `canImport`=false로 전부 컴파일 아웃 | pbxproj·Package.resolved 0 hits; `AdMobConsentManager.swift:3,6` 등 전 `#if canImport` 가드 |

App Store 제출 표면(카피·메타·리뷰노트·스크린샷 캡션)도 소스에 완비:
- `Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift` — displayName,
  가격 티어("Paid upfront"), IAP("None for first public release"), privacy
  label("Data Not Collected"), description, reviewNotes, screenshotCaptions,
  marketing/support/privacy URL.
- Help privacy/광고 페이지(paid-upfront·무광고 명시): `HelpContent.swift:239–263`.
- 제품 문자열 영어 원문 + `ko.lproj` 분리 정책: `AppUIStrings.swift:76`.

## B. 검증 완료 — 테스트 회귀 락 (KPD, build-unverified; Dex build-gates)

| 불변 | 테스트 |
|---|---|
| 릴리즈 런타임 = paidUpfrontActive, 전 placement no-ad | `MonetizationStateTests.swift:7` (전 `MonetizationAdPlacement` 순회) |
| 세 릴리즈 플래그 모두 false | `MonetizationStateTests.swift:16–18` |
| 홈 배너 free 표시 / removeAds 숨김 | `MonetizationStateTests.swift:190` |
| App Store 메타 = 현재 릴리즈 결정 + 길이 예산 | `AppStoreProductPageCopyTests.swift:6,23` |
| Help/Privacy 카피 | `Core/Help/HelpContentTests.swift`, `Core/Privacy/PrivacyPermissionCopyTests.swift` |

> 실행은 Dex 빌드 게이트에서. 본 배치는 monetization/help/copy/doc 표면만
> 건드리므로 focused monetization/help 테스트 우선, STT/full 회귀 불필요
> (정책 doc "STT / full-test trigger checklist"에 부합).

## C. 오너 결정 대기 (KPD 진행 불가 — 확정 값 필요)

- [ ] **가격 티어 확정**: `AppStoreProductPageCopy`는 "Paid upfront"까지만 명시.
      App Store Connect의 **실제 숫자 가격 티어**는 오너가 확정. (주의:
      `RemoveAds.storekit`의 `displayPrice "2.99"`는 릴리즈에서 미노출되는
      legacy IAP 값이며 앱 본체 가격이 아님 — `MonetizationStateTests.swift:278`.)
- [ ] **공개 URL 라이브 확인**: marketing/support(`github.com/yongyeonyu/taption-support`),
      privacy policy(Notion) 페이지가 실제 게시·접근 가능한지 오너 확인.
- [ ] **App Privacy 라벨 최종 확정**: "Data Not Collected" 제출 방향 승인.

## D. Dex 실기기 검증 대기 (release-config, 터치표면 전수)

릴리즈 구성 실기기 빌드에서 아래를 **눈으로** 확인(자동테스트는 런타임 truth를
증명하지 못하는 UI 표면):

- [ ] 앱 시작 시 인터스티셜 광고 **미표시**.
- [ ] 홈/에디터에 배너 광고 **미표시**.
- [ ] 메뉴/설정/에디터 어디에도 "Remove Ads" 구매·복원 UI **없음**.
- [ ] SRT/영상 export 시 광고 게이트·리워드 시청 **없음**, 종료 시 광고 **없음**.
- [ ] ATT/광고 동의(UMP) 팝업 **미표시**.
- [ ] Help 화면 진입 → privacy/광고 페이지가 "paid upfront·무광고" 문구로 렌더.
- [ ] 불변 확인: 120Hz 유지, undo·접근성 행동 무변경.

## 상태

- **KPD 소스/카피/빌드 클린업**: ✅ 구현·검증 완료 (신규 편집 불요).
- **오너 결정(C)**: ⏳ 대기.
- **Dex 실기기(D)**: ⏳ 대기.
