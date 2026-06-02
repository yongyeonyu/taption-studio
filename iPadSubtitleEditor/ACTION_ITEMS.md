# ACTION_ITEMS.md

## 운영 규칙
- 이 파일은 **현재 queue만** 유지한다.
- 기본값은 상단 미완료 1개만 처리하는 것이다.
- 완료 항목은 `complete_action_item.md`로 옮긴다.
- 사용자가 채팅에서 우선순위를 직접 바꾸면 그 지시를 우선한다.
- 할 일이 없는지 덱스(Dex)에게 30초마다 확인한다.
- 일하고 있을 때는 30초 타이머를 끈다.
- 덱스(Dex)와는 전용 기계 프로토콜(JSON/Packet)로 초고속 소통하며, 구구절절한 보고 대신 화면에 명확한 기동 로그와 프로세스 상태(일하는 티)를 팍팍 낸다.

## Current Queue

2026-06-02 note: the additions below are queue-only documentation updates for this turn.

- Same Apple account iPhone + iPad premium purchase/restore 실기기 proof를 future release gate로 추가
  - Dex owner:
    - StoreKit backend가 기본 모드인 현재 빌드 기준으로, 연결된 iPhone + iPad에서 같은 Apple 계정 purchase/restore entitlement 공유가 실제로 동작하는지 실기기 증거를 남긴다.
    - proof 범위는 `fresh free install -> purchase on one device -> premium unlock on the other device -> restore after reinstall` 4단계다.
    - 실기기 proof 전에는 구현/설정 변경을 하지 말고 현재 shipping path 그대로 검증한다.
  - Jammini owner:
    - 서린: false confidence 없는 device proof checklist와 failure modes를 먼저 정리
    - 한결: entitlement/state ownership risk와 rollback point 정리
    - 유진: 사용자 관점 purchase/restore UX 확인 포인트 정리
  - 상태:
    - queue only
    - do not execute in this turn
    - Dex preflight 2026-06-02:
      - 연결된 iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`와 iPhone `C44AF739-127D-572D-AD83-417C7E879045`가 모두 `available (paired)` 상태임을 확인했다.
      - release gate runbook: `Reports/ReleaseGates/premium_cross_device_purchase_restore_2026-06-02.md`
      - 실제 purchase/restore proof는 앱 삭제/재설치, Apple 계정 또는 sandbox tester 확인, 구매/복원 prompt 조작이 필요하므로 사용자 승인 전에는 실행하지 않는다.
      - DEBUG local unlock fallback은 false-positive가 될 수 있어 cross-device proof로 인정하지 않는다.
    - Dex prep 2026-06-02:
      - runbook 기준을 `app_launched`의 `premium_backend_mode=storekit`, 실제 `remove_ads_storekit_result` context, device별 automation log bundle, screenshot/recording evidence로 보강했다.
      - 현재 연결된 iPad debug install은 build/install/launch proof로만 인정하고, cross-device StoreKit entitlement sharing proof로 인정하지 않는다.
      - `Docs/AUTOMATION_LOGGING.md`의 StoreKit context 값도 실제 코드의 `manual_purchase` / `manual_restore` / `launch` / `transaction_update` 기준으로 맞췄다.
    - Dex evidence-helper prep 2026-06-02:
      - `Scripts/collect_device_automation_log.sh`를 추가해 connected device app metadata, automation file listing, current temp-path `latest.jsonl`을 `Reports/Automation/<timestamp>-<device-label>-*`로 수집할 수 있게 했다.
      - `Scripts/preflight_premium_cross_device_gate.sh`를 추가해 사용자 승인 전에도 runbook/helper/verifier/test 실행권한, verifier regression, connected device visibility, 승인 체크리스트를 비파괴로 확인할 수 있게 했다. 이 preflight는 앱 설치/삭제/구매/복원을 하지 않으며 StoreKit cross-device proof로 인정하지 않는다.
      - `Scripts/preflight_premium_cross_device_gate.sh` 실행 결과 local gate tooling PASS, verifier regression 7개 PASS, iPad/iPhone `available (paired)` visibility 확인. 이 결과는 approval-ready 상태만 의미하며 purchase/restore/cross-device entitlement proof는 여전히 미실행이다.
      - iPad read-only smoke는 legacy `Documents/Reports/Automation` path의 오래된 log를 복사했으므로 cross-device proof나 current path proof로 인정하지 않는다.
      - 실제 proof 시에는 updated helper default path `tmp/TaptionTemporaryWorkspace/Diagnostics/Automation`를 사용하고, 각 단계 직후 fresh timestamp와 current `app_launched` / StoreKit event를 다시 확인해야 한다.
      - iPhone read-only smoke로 Taption `00.00.03` build `2` 설치는 확인했지만, legacy `Documents/Reports/Automation` 기준 log copy는 실패했다. 실제 proof 시에는 iPhone에서 현재 앱을 먼저 launch해 fresh temp-path log를 만든 뒤 helper를 다시 실행해야 한다.
      - helper 실패 메시지를 보강해 automation log directory가 없거나 unreadable하면 앱 launch 후 재수집하라는 안내를 내도록 했다.
      - `Scripts/verify_premium_cross_device_evidence.py`를 추가해 승인 후 수집한 5개 JSONL/app-metadata evidence가 stale log, missing `premium_backend_mode=storekit`, DEBUG fallback, single-file reuse, same-device purchase/cross-device reuse, wrong app metadata, wrong context/source/product, missing transaction listener, missing fresh-free state를 포함하면 release gate evidence로 거부하도록 했다.
      - `Scripts/test_verify_premium_cross_device_evidence.py`를 추가해 실제 purchase/restore 실행 없이 verifier가 valid fixture는 통과시키고 same-file reuse, same-device cross-device proof, stale role event, app metadata version mismatch, DEBUG fallback, second-device fresh-free 누락을 거부하는지 반복 검증할 수 있게 했다.
    - Dex preflight refresh 2026-06-02:
      - `Scripts/preflight_premium_cross_device_gate.sh` PASS: required files executable, verifier regression 7개 PASS, and local release-gate tooling ready.
      - Latest `devicectl` visibility now shows both iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` and iPhone `C44AF739-127D-572D-AD83-417C7E879045` as `unavailable`, so no install/delete/purchase/restore proof was attempted.
      - This refresh supersedes earlier availability observations for current execution, but still does not change the queue-only/user-approval requirement.

- Top banner가 계속 안 나오는 문제를 Google AdMob 콘솔까지 포함해 확인
  - Dex owner:
    - 앱 내부 `HomeBannerAdSurfaceView` / `AdMobRuntimeConfiguration` / `HomeBannerAdPresentation` 경로와 Google AdMob 콘솔 설정을 같은 표로 대조한다.
    - AdMob 콘솔에서 Taption iOS app, app ID, `Home Top Banner` ad unit ID, ad unit format/banner type, ad unit status, app approval/review status, account policy warning, serving limit, payment/account hold 여부를 확인한다.
    - 코드 쪽에서는 `GADApplicationIdentifier`, `TaptionHomeBannerAdUnitID`, bundle id `com.soseolgayumossi.iPadSubtitleEditor`, Google Mobile Ads SDK 초기화, UMP consent readiness, `BannerView.load(Request())` 호출 여부, `adViewDidReceiveAd`/failure callback logging gap을 확인한다.
    - 실기기에서 Free/Premium 상태 모두 top banner가 reserved area만 있고 실제 광고 view가 비어 있는지, 아니면 request 자체가 실패하는지 automation log와 Xcode console log로 분리한다.
    - AdMob 콘솔 화면/로그에는 계정 이메일, 지급/세금/민감 정책 세부정보가 보일 수 있으므로 사용자 승인 전에는 콘솔 조작/스크린샷 수집을 하지 않는다.
  - Jammini owner:
    - 서린: AdMob live ad false confidence checklist 작성. Test ad unit, sample ad, no-fill, account review pending, policy hold, consent block, rootViewController nil을 서로 다른 failure mode로 분리
    - 한결: AdMob config ownership 점검. Info.plist/build setting/runtime configuration이 AdMob 콘솔 app/ad unit과 불일치할 rollback point 정리
    - 유진: 사용자 관점 banner failure 상태 UX 확인. reserved blank area, placeholder, loading/no-fill 상태를 혼동하지 않게 로그/diagnostic copy 제안
  - owner files:
    - `iPadSubtitleEditor/UI/Editor/AdMobHomeBannerView.swift`
    - `iPadSubtitleEditor/Core/Monetization/AdMobRuntimeConfiguration.swift`
    - `iPadSubtitleEditor/Core/Monetization/AdMobAdapter.swift`
    - `iPadSubtitleEditor/Core/Monetization/AdMobConsentManager.swift`
    - `iPadSubtitleEditor/UI/Editor/ContentViewModel.swift`
    - `iPadSubtitleEditor/Info.plist`
    - `Docs/MONETIZATION_AND_HELP_POLICY.md`
    - `Docs/AUTOMATION_LOGGING.md`
  - 최소 검증:
    - AdMob 콘솔 app/ad unit 상태를 확인한 뒤, 같은 app ID/ad unit ID가 build artifact/Info.plist/runtime log에 찍히는지 확인한다.
    - 실기기에서 `panel.ad.banner`가 visible 상태인지, banner request가 실행됐는지, 실패 시 error code/domain/message가 log에 남는지 확인한다.
    - AdMob 계정/정책/no-fill 문제와 앱 코드 rootViewController/layout/consent 문제를 분리해 report한다.
  - 상태:
    - Google AdMob console verification approved by user and read-only checked with Computer Use on 2026-06-02.
    - Dex console check 2026-06-02:
      - AdMob Home shows account approved and `requests=120`, `impressions=0`, `match rate=0.00%`.
      - Taption iOS app exists with app ID `ca-app-pub-9754025737691277~3682622535`, matching `GADApplicationIdentifier`.
      - App status is `검토 필요`; App Store details are empty and the home checklist still asks to connect the app store before app approval/review.
      - `Home Top Banner` ad unit exists, format is banner, and ad unit ID `ca-app-pub-9754025737691277/7833620535` matches `TaptionHomeBannerAdUnitID`.
      - Policy Center shows no current policy violation and no disapproved app.
      - Console evidence points away from app/ad-unit ID mismatch and toward app review/App Store connection or live no-fill as the likely live-ad blocker.
    - Dex diagnostic prep 2026-06-02:
      - Added top banner SDK automation events for blocked/request/loaded/failed/impression so physical-device proof can separate consent/rootViewController/request failure/no-fill from reserved blank layout.
      - Actual App Store connection, app verification, and review submission are account-state changes and were not clicked.
      - Still needs physical-device Free/Premium evidence after building/installing the diagnostic patch.
    - Dex implementation/proof 2026-06-02:
      - `HomeBannerAdSizing` now falls back to standard banner sizing after physical-device logs showed larger adaptive/leaderboard requests being rejected as `Ad size will not fit on screen`.
      - Latest validated request path logs `admob_home_banner_request/failed` with `ad_slot_width` / `ad_slot_height` so SDK request size and reserved layout size can be compared.
      - `git diff --check` and generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` passed after the sizing change.
      - Connected iPad install succeeded once, but the post-sizing reinstall could not be launched because the iPad was locked, then both iPad and iPhone became `unavailable`; Free/Premium physical banner evidence remains open.
    - Dex premium-banner policy proof 2026-06-02:
      - Fixed the Remove Ads policy path so active Premium suppresses Home/Help banners and all export gates instead of keeping the top banner presentation visible.
      - Updated Help, App Store copy, privacy/ATT/automation/export docs, and related tests so `Remove Ads` consistently means banner ads are hidden.
      - Verified stale text search for old `top banner remains/stays visible` wording; the only remaining top-banner visibility wording is scoped to the free plan.
      - Simulator was used only because iPad/iPhone were `unavailable`; `MonetizationStateTests` passed 12 tests, the focused ContentViewModel + AdMobAdapter + HelpContent + AppStoreProductPageCopy bundle passed 26 tests, and generic iOS `build-for-testing CODE_SIGNING_ALLOWED=NO` passed.
      - This proves the Premium hidden-banner policy locally, but does not prove live Free banner serving or real-device Premium/Free banner behavior; those still require available physical devices and fresh automation/Xcode logs.

## 현재 hotfix 묶음 메모
- touch-widget completion / sensitivity / edge drag focus
- waveform / ruler direct scrub
- paired video + subtitle import recovery
- voice retry suppression
- split subtitle preview parity
- undo / redo focus follow
- subtitle boundary drag playhead snapping
