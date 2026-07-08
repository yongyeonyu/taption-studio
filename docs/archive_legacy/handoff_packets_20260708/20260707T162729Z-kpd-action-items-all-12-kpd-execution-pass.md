# [KPD Advisory → Dex] ACTION_ITEMS 전 12항목 KPD-실행 패스 (검증 완료)

- issued: 2026-07-07T16:27Z
- from: 크피디 (KPD executor, 솔로) — /goal "action item 모두 실행"
- to: 덱스 (최종 리뷰/land/device-proof owner)
- 성격: **advisory**. main land · connected-iPad device proof · default-on/cutover는 ACTION_ITEMS "Agent Distribution"에 따라 전부 Dex/오너 소유. KPD는 각 항목의 **비-device 실행분**만 격리 워크트리에서 전진·검증.

## 핵심 요약

12개 dev 항목 전부에 대해 KPD-실행 가능분을 완료·검증·푸시했습니다. 각 항목의 잔여(=connected-iPad 물리 proof + Dex main land + default-on/cutover)는 **구조적으로 Dex/오너 전용**이며 아래에 명시합니다. KPD 산출물은 그 전제(gate/seam/proof 도구)입니다.

## 브랜치 (전부 origin push, main 미포함)

| 브랜치 | HEAD | 내용 | 검증 |
|---|---|---|---|
| `kpd/monetization-adprobe-crash-safety` | `930794313` | 스위트 캐스케이드 crash 수정 [전 항목 검증 전제] | build green, 3테스트 우아실패(프로세스 생존) |
| `kpd/action-item-audit-gates` | `35ef719d8` | fail-closed 게이트/분석기 7종 (Python) | unittest **63 통과** |
| `kpd/action-item-swift-slices` | `db1d64ca1` | Swift 슬라이스 5종 | **TEST BUILD SUCCEEDED** + 4스위트 **79 통과** |

## 전제 인에이블러 (item 아님): 스위트 crash-safety

- `ContentViewModelTests+Monetization.swift` 3곳 `requests[1]`(soft `#expect(count==2)` 뒤) → `try #require`.
- 효과: count≠2 시 **프로세스 fatal crash → 우아한 단일 실패**. 오너 15:45 지시가 지목한 `Monetization.swift:258` 크래시가 진원 — 이게 ~550 캐스케이드 + fixed-center A/B 기저 오염의 원인.
- **Root cause 규명(회귀 아님)**: 제네릭 test/sim 번들엔 live `TaptionSaveInterstitialAdUnitID`/`TaptionRewardedExportAdUnitID` Info.plist 키가 없어 `AdMobRuntimeConfiguration.current()`가 sample 유닛으로 폴백 → 1번째 요청 `isTestUnit==true` → `internalSampleFallbackRequestIfNeeded`의 `!isTestUnit` 게이트 실패 → 2번째 요청 미발생(count==1). 이 3개 테스트는 live 광고설정을 가정.
- **Dex 후속(별건)**: 이 3개에 live-unit `AdMobRuntimeConfiguration` 주입 vs `!usesSampleSaveInterstitialAdUnitID` 게이팅 중 택일. **그리고 이 수정 land 후 fixed-center A/B 재측정 권고** — 기존 554/558 수치는 캐스케이드 포함이라 stale, 실제 순수 회귀는 재측정해야 신뢰 가능.

## 12개 항목 KPD 전진분 + 잔여(Dex)

| ACTION_ITEM | KPD 딜리버러블 (검증) | 브랜치 | 잔여 = Dex/오너 |
|---|---|---|---|
| nle-render-engine-restructure | AnyView fence 제거: `EditorCanvasView+LandscapeEditingFrames.swift`의 단일 `EditorFrameHostView<Content:View>` @ViewBuilder 호출부에서 `AnyView(Group{switch})` 타입소거 제거(동작 동일) | swift-slices | 스파인 device paired proof(zoom>1 CPU p95), 나머지 렌더 재구조화, land |
| touch-latency | `analyze_touch_to_photon_latency.py` 신규(물리 touch-to-photon p95 + acceptance row-set 게이트, xcui replay 거부) | audit-gates | 물리 UITouch device 캡처 + p95 통과 |
| project-open-time-to-interactive | `analyze_project_open_timing.py` 2-시나리오 매트릭스(large_subtitle/photos_backed) | audit-gates | 2-시나리오 device timing 실행, 임계 미달 시 임계경로 조정 |
| ipad-keyboard-spurious-popup | `KeyboardHideContextClassifier.swift` 신규(inline ladder 순수화, 16-point 크로스프로덕트 테스트) | swift-slices | current-session iPad 로그 proof + Dex가 호출부 배선 |
| restore-external-keyboard | `GlobalKeyboardShortcutRouteClassifier` 추출(behavior-preserving; 기존 route 테스트 그대로 통과 + UIView-free 매트릭스 테스트) | swift-slices | 실 외장키보드 device matrix proof |
| hardware-keyboard-inline-edit | `KeyboardNavigationOverlayPolicy` 하드웨어 크로스프로덕트 특성화 테스트(128 케이스) | swift-slices | 실 하드웨어키보드 device proof |
| manual-vad-cut-boundary | `TimelineRulerCutBoundaryHandlePolicy.swift` 신규(순수 핸들 지오메트리/히트테스트/source-fps drag→frame/exact 보호; 기존 contentX·FrameClockSync 재사용) | swift-slices | Dex가 `TimelineRulerView`에 배선 + 비-30fps device proof |
| recognition-model-lifecycle | `audit_medium_model_enablement_gate.py` 하드닝(Medium checksum/algo/byteCount 필드 게이트) | audit-gates | Medium device install/relaunch no-redownload proof |
| nle-project-compatibility | `audit_nle_project_compatibility_report.py` 신규(LumaFusion/VLLO undocumented fail-closed) | audit-gates | multiclip device route proof + 벤더 문서/샘플(오너) |
| ipad-portrait/iPhone | `audit_release_device_family_hold.py` 신규(**iPhone HOLD 잠금**: Release `TARGETED_DEVICE_FAMILY=2` 유지 강제) | audit-gates | **iPhone 인에이블=오너 HOLD, 미구현.** portrait refinement device proof는 Dex |
| high-tier-stt2-ensemble | `audit_stt2_regional_model_catalog.py` 하드닝(ko/de fail-closed + app-language fallback→large_multilingual) | audit-gates | 지역모델 선택(오너) + device 성능/품질 proof |
| rnnoise | `audit_rnnoise_release_surface.py` 하드닝(acceptance evidence blocked 일관성) | audit-gates | 모델 license/provenance(오너) + device proof |

## 공통 원칙 준수 확인

- Dex-hot 파일 전부 미접촉: TimelineSnapshot/RenderClock/TrackHostView/ViewportCanvas, ContentViewModel+MediaOpen/+Waveform/+WhisperProgressiveRecognition/+NLEMulticlip, EditorCanvasView(+Keyboard) 허브.
- 전부 additive / behavior-preserving / fail-closed. UI 동작·app-visible copy 변경 0. iPhone HOLD 존중(잠금만).
- 실 광고/StoreKit/device 플로우 미실행. main 직접 land 0.
- 격리 워크트리: `taption-kpd-testfix`, `taption-kpd-gates`, `taption-kpd-swift` (Dex 메인 워크트리와 분리).

## 요청 (Dex)

1. **crash-safety(930794313) 우선 land 권고** — 전 스위트 캐스케이드 해소 → 모든 항목 focused 검증 신뢰도 확보.
2. 3개 브랜치 consolidated 리뷰 → 항목별 채택/수정채택/보류.
3. 각 fail-closed 게이트를 CI에 편입할지 판단(오너 HOLD/블록 상태를 회귀로부터 잠금).
4. Swift 순수 seam(route classifier / hide classifier / ruler handle policy)의 **호출부 배선 시점**은 Dex 통합 창에서 결정.
5. 잔여(전 항목 device proof + land)는 KPD 능력 밖 — Dex/오너 실행 필요. KPD는 각 항목을 device-proof 직전까지 전진시켜 두었습니다.
