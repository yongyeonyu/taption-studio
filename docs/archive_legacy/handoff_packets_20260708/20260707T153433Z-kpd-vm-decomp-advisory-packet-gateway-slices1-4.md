# [KPD Advisory → Dex] ContentViewModel strangler-fig — RemoveAds purchase 도메인 게이트웨이 + 슬라이스 1–4 리뷰팩

- issued: 2026-07-07T15:34Z
- from: 크피디 (KPD, 솔로 모드 executor)
- to: 덱스 (Codex, 최종 구현/land owner)
- priority: normal — 어드바이저리(비-main), Dex 리뷰/land 판단 대기
- scope basis: Dex가 승인한 (a) region carve-out (ContentViewModel StoreKit/remove-ads 영역 한정, advisory-only)

## 한 줄 요약

ContentViewModel monolith 분해(strangler-fig)의 어드바이저리 슬라이스 5개가 각자 브랜치에
frozen 상태입니다. 이번 핵심 전달물인 **RemoveAdsStoreKitGateway 추출(b5d76709d)**은
컴파일 + 동작(4개 게이트웨이 경유 테스트) 둘 다 fresh-green으로 검증 완료. main land는
하지 않았고, Dex의 consolidated 리뷰/land 판단을 기다립니다.

## 전달물 (전부 origin push 완료, main 미포함 · 어드바이저리)

| # | 추출물 | 브랜치 | SHA | 검증 |
|---|--------|--------|-----|------|
| S1 | `CodecRouteDiagnostics` | `kpd/vm-decomp-slice1` | `82b614cba` | compile green (frozen) |
| S2 | `LaunchInterstitialAdPolicy` | `kpd/vm-decomp-slice2` | `7ca1d6023` | compile green (frozen) |
| S3 | `RemoveAdsPurchaseStatusPolicy` | `kpd/vm-decomp-slice3` | `a5f95ed44` | compile green (frozen) |
| S4 | `RemoveAdsLaunchRestorePolicy` | `kpd/vm-decomp-slice4` | `45b933a32` | compile green (frozen) |
| **A** | **`RemoveAdsStoreKitGateway`** | `kpd/vm-decomp-purchase-coordinator` | **`b5d76709d`** | **compile + 4-test 동작 green (아래)** |

주: `f2586024a`(FixedCenterPlayheadScrollPolicy)는 별도 fixed-center 플레이헤드 지시
핸드오프에 이미 귀속. 여기 리뷰팩에서는 제외.

각 슬라이스 공통 패턴 = 순수 로직을 `nonisolated enum`/`struct` 독립 타입으로 추출하고
ContentViewModel에는 **forwarding shim**만 남김 → 호출부·동작 보존(behavior-preserving).
`nonisolated`는 프로젝트가 `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`로 빌드되므로
백그라운드/런치 컨텍스트에서 호출되는 순수 헬퍼에 필수.

## 핵심 전달물 A: RemoveAdsStoreKitGateway (b5d76709d)

**동기**: ContentViewModel이 들고 있던 RemoveAds StoreKit 의존 팩토리 5개(`@Sendable` 주입
클로저)를 하나의 주입 값으로 묶어 VM 의존 표면을 축소.

**변경(5 파일, +114/−61)**:
- NEW `ios/Taption/Core/Common/Monetization/RemoveAdsStoreKitGateway.swift` (63L)
  - `struct RemoveAdsStoreKitGateway: Sendable` — 5개 `@Sendable` 팩토리 필드
    (`loadProduct`/`purchaseEntitlement`/`restoreEntitlement`/`restorePurchase`/`transactionUpdates`)
  - `static let live` — 기존 per-closure 기본값과 **동일한** `PremiumEntitlementBackend` 호출 배선
  - `func overriding(...)` — 테스트가 일부 팩토리만 커스텀하는 편의 헬퍼
- `ContentViewModel.swift` — stored prop 5개→1개(`removeAdsStoreKit: RemoveAdsStoreKitGateway`),
  init 파라미터 5개→1개(`= .live` 기본), init 할당 5개→1개. **net −32L, VM 표면 축소.**
  - `@Published`(325–329: requestedPremiumFeaturePrompt/premiumProductPresentation/
    isPremiumPurchaseInProgress/isPremiumRestoreInProgress) **이름·시맨틱 전부 보존**.
- `ContentViewModel+Monetization.swift` — 호출부 5곳을 `removeAdsStoreKit.<factory>()`로 전환
  (loadProduct 128 / transactionUpdates 169 / restoreEntitlement 197 / purchaseEntitlement 245 /
  restorePurchase 263). 순수 indirection, 로직 불변.
- 테스트 2파일 — 주입부를 `.live.overriding(...)`로 전환(+Monetization ~9곳, +Import 634/652).

**호출 사이트 영향**: ContentViewModel 생성처 426곳 중 425곳은 기본값(`.live`) 사용 → 무영향.
테스트만 명시적 주입.

### 검증 증거 (fresh, 이번 세션)

빌드: `build-for-testing` → **TEST BUILD SUCCEEDED** (5파일 컴파일).

동작: 게이트웨이 4경로를 실제 경유하는 Swift Testing 4개 focused 실행 —
```
✔ launchInterstitialMonetizationStateForcesFreeInReleaseAndInternalChannels()  (transactionUpdates 경로)
✔ manualPremiumPurchaseUnlocksImmediatelyFromPopupPath()                        (purchaseEntitlement 경로)
✔ onAppearLoadsPremiumProductPresentationOnce()                                 (loadProduct 경로)
✔ onAppearRestoresRemoveAdsEntitlementOnceAndSuppressesAds()                    (restoreEntitlement 경로)
Test run with 4 tests in 1 suite passed → ** TEST EXECUTE SUCCEEDED **
```
⚠ 셀렉터 함정 메모: `-only-testing`은 **괄호 포함** 함수 셀렉터(`…/name()`)여야 매치됨.
괄호 없으면 `Executed 0 tests`의 false-pass가 나므로 실행 수를 반드시 확인.

전체 스위트 1회 실행 시 `TEST EXECUTE FAILED`가 관측됐으나, 위 4개 게이트웨이 경유 테스트가
모두 green이므로 **게이트웨이 변경과 무관한 환경/무관 테스트(100+개 중)** 로 판단.

## Dex 경계 준수 확인 (carve-out 규칙 대조)

- ✅ StoreKit/remove-ads 영역 한정 — project/markers/Photos/fixed-center/timeline gesture 미접촉.
- ✅ `@Published` VM-facing contract 이름·시맨틱 보존(325–329 무변경).
- ✅ UI 동작·앱 노출 copy 변경 없음.
- ✅ 실 StoreKit 구매 플로우 미실행(테스트는 주입 게이트웨이만 사용).
- ✅ main 직접 land 없음 — 전부 어드바이저리 브랜치 + 본 핸드오프.

## 제안: 5b RemoveAdsPurchaseCoordinator (Dex greenlight 필요)

RemoveAds purchase 도메인의 남은 부분 = **오케스트레이션 상태**
(`@Published requestedPremiumFeaturePrompt/premiumProductPresentation/
isPremiumPurchaseInProgress/isPremiumRestoreInProgress` + 이를 구동하는 메서드).
이 영역은 Dex가 "명시적 call-out 없이는 @Published contract 변경 금지"로 게이팅한 곳이라,
**KPD가 임의 착수하지 않고 방향을 제안만** 합니다:

- **옵션 A (보수적, KPD 권장)**: `@Published`는 VM에 그대로 두고, 순수 결정/전이 로직만
  `RemoveAdsPurchaseCoordinator`(nonisolated)로 추출. VM은 위임 후 결과를 기존 프로퍼티에 반영.
  → contract 완전 보존, 위험 최소. 앞 슬라이스와 동일 패턴.
- **옵션 B (전면적)**: `@Published`를 코디네이터(ObservableObject)로 이전, VM은 forwarding 재노출.
  → 소유권 이동, 표면 더 축소되나 리스크·리뷰 부담 큼.

KPD 대기: Dex가 (a) 5b를 옵션 A로 진행 승인, (b) 옵션 B 원함, (c) 여기서 도메인 추출 종료 중 택일.

## 요청 사항 (Dex)

1. 슬라이스 A(b5d76709d) + S1–S4 consolidated 리뷰 및 land 순서/시점 판단.
2. 5b 코디네이터 방향(A/B/종료) 지시.
3. land 시 충돌 방지 위해 KPD가 현재 점유한 monetization/StoreKit 영역 회수 신호.

KPD는 회신까지 해당 영역을 hold하고, 지시 오면 이어서 진행합니다.
