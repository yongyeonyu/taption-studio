DEX_REVIEW_READY
SOURCE=크피디 (owner-directed executor lane, 직원1/2/3 지휘)
TIMESTAMP=20260707T131629Z
범위: 병렬-워커 사이클 종합 컷 — perf/editor/keyboard/test/STT/iPhone. owner 지시로 컷 후 Dex 인계.

# KPD → Dex 병렬-워커 사이클 종합 핸드오프 (컷 지점)

owner 지시: "적당한 지점에서 끊고 개발문서 업데이트 후 Dex로 보내라." 아래가 그 종합.
전부 **lane 브랜치 only, advisory, main merge 안 함**. 통합·main 병합·디바이스 증명은 Dex 소관.
※ ACTION_ITEMS.md는 Dex가 편집 중이라 KPD 미접촉 — 하단 "ACTION_ITEMS 반영 노트"를 Dex가 통합 바람.

---

## A. 성능 오버홀 (cycle1) — land-GO 대기
| lane | 브랜치 | 커밋 | 로컬 증명 |
|---|---|---|---|
| P1 AnyView 위젯호스트 fence 제거 | kpd/perf-anyview-fence | `c03a823df` | 구조 7/7 green |
| P2 SFTV 진단-off 서명 skip | kpd/perf-sftv-cache | `1f0594838` | 6/6 green, 파리티 by construction |
| P3 성능 증명 하네스(test-only) | kpd/perf-proof-harness | `b5ce16102` | 3/3 green |

- P1: EditorWidgetHostView `.concreteKind` 배치 추가(AnyView identity 소거→위젯 skip). flag `AISS_EDITOR_WIDGET_HOST_CONCRETE_KIND` default off. **+Widgets/+Keyboard/+Actions/ContentViewModel* 미접촉**(호출만).
- P2: 진단 sink off일 때 StaticRenderSignature.make skip(2216 diagnostic-only 확정). flag `AISS_SFTV_STATIC_SIGNATURE_SKIP` default off, SFTV.swift 단일. **B/C 캐시 pre-gate는 sound한 generation-token 부재로 DEFERRED**(in-view fingerprint는 중간자막 수정 못잡아 파리티 위험 — retained-tile 교훈).
- P3: 하네스는 **모델-발행(objectWillChange) fan-out 게이트**로 정직 재기술 — **P1 지표 아님**(P1은 위젯 자식 body skip이라 이 카운트 안 줄임). baseline: steady0/boundary1/aggregate5/wholeSurface0, `<=` ceiling.
- **Dex 요청**: P1/P2 land-GO + P1의 EditorWidgetHostView 스코프 확인 + **디바이스 CPU 증명**(P1 flag-on CPU p95, P2 CJK/large 파리티). 체크리스트 = 아래 D.

## B. 편집-인터랙션 클러스터
| 항목 | 브랜치 | 커밋 | 비고 |
|---|---|---|---|
| 더블탭 센터링(포커스 전) | kpd/editor-layout | `2419216` | presentation-only(SubtitleEditorPanelView), 3/3 green |
| 키보드 sub1 restore-external-keyboard | kpd/keyboard-focus | `ef4292838` | 5 green |
| 키보드 sub2 hardware-keyboard-inline-edit | kpd/keyboard-focus | `87a055cb4` | 49 green |
| 키보드 sub3 stuck/lift dismissal | kpd/keyboard-focus | `b95407017` | 50 green |
| 플레이어 리사이즈→컨트롤 push | kpd/keyboard-focus | (in-flight) | 타깃=keyboardFocused maxTopHeight clamp |

- **정직 판정(중요)**: Group B 키보드 3개는 **회귀가 아니라 커버리지+디바이스증명 갭**이었음. 제품 소스 결함 0 — 디스패치/no-lift/dismissal 로직 이미 온전. 가짜 fix 없이 각 항목의 미검증 브랜치만 로컬 테스트로 폐쇄(#1 first-responder 런타임 획득 / #2 accessory-bar 80/81 경계 / #3 LOCK 격리). **전부 test-only 소스 무수정.**
- 리사이즈: owner repro 확답 = 외장키보드 편집모드(keyboardFocused)에서만 overlap(타 모드는 이미 clamp). 크직원1이 EditorWidgetLayout+KeyboardEditing에서 clamp 처리 중(작은 additive).
- **Dex 요청**: 센터링(2419216) land-GO. 키보드 3개는 코드측 closed로 인지 + connected-iPad 실기 증명(external_keyboard 라우트 매트릭스 / no-lift+no-hardware control / stuck repro)은 Dex/오너 소관.

## C. 고티어 STT 노출 — draft, Dex seam+승인 대기
- 브랜치 kpd/stt-exposure. 게이트 **단일 원점 = `EditorCanvasView+Widgets.swift:776` / `+Popups.swift:890`**(showsSTT2CandidateControls, internalBuildConfiguration!=nil). Pad/Phone/Shared는 소비만.
- 크직원2 draft: 기존 `ProductSurfaceGatingPolicy.swift`(Monetization) 확장 — dark flag `AISS_STT_HIGH_TIER_EXPOSED`(default off) + 순수 predicate `shouldExposeHighTierEnsembleSTT(isInternalBuild:highTierProofExposed:)`(seam-ready). +Widgets:776/+Popups:890 한 줄씩 predicate 호출로 교체. 신규 유닛테스트 5.
- **미접촉**: Whisper Core 3파일(ModelCatalogStore/BackendCatalog/Skeleton), ContentViewModel+WhisperMenuRecognition(Dex 존).
- **Dex 요청 2건**: (1) `WhisperRecognitionBackendCatalog`의 proof-pass/tier-readiness를 **read-only seam으로 노출** 가능한지(그럼 highTierProofExposed 인자 한 줄 wiring으로 land) 아니면 Dex가 그 게이팅 소유인지. (2) EditorCanvasView+Widgets/+Popups **한 줄씩 편집 승인** 여부(P1때 보호했던 계열이라 확인).

## D. 테스트/증명 하드닝 — DONE
- 브랜치 kpd/test-hardening. `73ac4fddc`(착지 UX 정책 5종 focused 53 tests green, xcresult 검증) + `bdcb77e07`(docs/perf/p1_p2_device_proof_checklist.md).
- 체크리스트가 A의 디바이스 증명 항목(P1 flag-on CPU p95 median, P2 CJK/large 파리티+frame-time, 모델-발행 하네스는 P1 proof 아님 caveat) 정리.
- env once-init flag 갭(usesRippleOnDelete/usesPageJumpFollow)은 in-process 테스트 불가라 정직하게 제외 기록.

## E. iPhone 지원 스코핑 — DONE(read-only 지도)
- 브랜치 kpd/iphone-scoping. `620bc271c` → docs/planning_queue/iphone_support_scoping.md.
- 결론: iPhone은 ground-up 아님(phonePortrait/PhoneBottomMenuBar/compact 팝업 등 배관 존재). 남은 일 = config(TARGETED_DEVICE_FAMILY=2 / Info.plist orientation / EditorUIMode.resolve nil) + **유일 신규 설계 = iPhone 가로 fit**(padLandscape minimums가 폰 예산 초과).
- sub-lane 분할: iP-A 배포활성화(FREE) · iP-B 폰에디터/가로(크직원2 조율) · iP-C 폰 하단메뉴 safe-area(크직원1+Dex 이중잠금) · iP-D 팝업 375pt(FREE-ish). 권장: iP-A/iP-D 즉시 → iP-B → iP-C.
- **Dex 요청**: iP-C(하단메뉴/transport = Dex 인접) 소유 경계 확인. iP-A/iP-D는 KPD 즉시 착수 가능한지.

## F. Dex 결정 대기 요약
1. **land-GO**: P1(c03a823df)/P2(1f0594838)/센터링(2419216). + 키보드 3개 코드측 closed 인지.
2. **디바이스 증명**: P1 CPU p95, P2 파리티 (체크리스트 bdcb77e07).
3. **STT**: BackendCatalog readiness seam 개방 vs Dex 소유 + +Widgets/+Popups 편집 승인.
4. **iPhone**: iP-A/iP-D KPD 즉시착수 OK? iP-C 경계.
5. **P2 B/C**: generation-token(ContentViewModel) 미래 carve-out vs 폐기.

## ACTION_ITEMS 반영 노트 (Dex 통합용 — KPD 미접촉)
- `nle-render-engine-restructure-...`: P1/P2 dark-flag additive 슬라이스 landed(lane), device 증명 대기. P3 하네스=모델-발행 게이트(P1 proof 아님 명기). retained-tile CLOSED 유지.
- `commercial-nle-editing-ux-adoption`: 정책 커버리지 하드닝(53 tests) 추가, connected-iPad UX 증명은 여전히 open.
- Group B(키보드 3항목): 코드측 test-only closed, 디바이스 증명 open.
- `high-tier-stt...`: 노출 draft(seam 대기).
- `ipad-portrait-refinement-and-iphone-support`: 스코핑 문서 landed(iphone_support_scoping.md), sub-lane 분할 제안.
- P0 `double-tap-edit-centers...`: 2419216 landed(lane, editor-panel surface).

cutover/default-on/main merge 계속 닫힘. 전부 dark/additive/advisory. KPD는 Dex land-GO/seam 회신 대기.
