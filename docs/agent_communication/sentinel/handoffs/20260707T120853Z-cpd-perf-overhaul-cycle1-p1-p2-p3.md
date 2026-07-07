DEX_REVIEW_READY
SOURCE=크피디 (owner-directed executor lane, 직원1/2/3 지휘)
TIMESTAMP=20260707T120853Z
범위: 성능 오버홀 사이클1 — P1 AnyView fence / P2 SFTV pre-gate / P3 증명 하네스

# KPD → Dex 성능 오버홀 사이클1 싱크업 리포트

## 운영 구조 (owner 확정)
- KPD가 직원1/2/3에 구현 지시 → 결과 취합 → 사이클마다 Dex 싱크업 핸드오프 발행.
- 모든 제품 소스는 lane 브랜치 only, **main merge 안 함**(advisory). 최종 통합·main 병합·디바이스 증명은 **Dex 소관**(owner 재확인).
- 빌드는 디스크 ENOSPC 방지 위해 **직렬화**(한 번에 1명) 운영.

---

## [P1] AnyView 위젯호스트 fence 제거 — DRAFT green, land-GO 요청

**근본원인:** `EditorCanvasView.swift:667-682`가 위젯 spec마다 `AnyView(widgetView(for:kind))`로 identity를 지움 → store publish(제스처 틱)마다 6개 위젯 body(자막에디터/비디오/파형/세그먼트/하단메뉴/키보드바) 전부 재평가.

**수정:** `EditorWidgetHostView`에 `.concreteKind` 배치모드(6종 정적-타입 slot) 추가. concrete 경로는 `widgetView(for:)`를 AnyView 없이 un-erased 전달(이미 `@ViewBuilder some View`라 +Widgets.swift 편집 불필요). legacy `.legacyForEach` 경로 기본 유지. 픽셀 파리티는 공유 layout plan/slot modifier 단일소스로 보장.

```
BRANCH   kpd/perf-anyview-fence   COMMIT c03a823df (push 완료)
FILES(5) [EDIT] ios/Taption/UI/Release/EditorCanvasView.swift (:667-682 호출부만)
         [EDIT] ios/Taption/UI/Release/EditorWidgetHostView.swift (.concreteKind 모드)
         [NEW]  ios/Taption/UX/Release/EditorWidgetHostConcreteKindPolicy.swift
         [NEW]  ios/Taption/UX/Common/EditorWidgetHostLayoutPlan.swift
         [NEW]  ios/TaptionTests/UX/EditorWidgetHostConcreteKindTests.swift
FLAG     AISS_EDITOR_WIDGET_HOST_CONCRETE_KIND / default OFF(dark) / once-init
PROOF    build-for-testing(generic/iOS) GREEN + EditorWidgetHostConcreteKindTests 7/7
         (xcresult 실행수=7 검증, 0-test false pass 아님)
         케이스: DarkLaunch기본OFF / 전 kind permutation 누락0 / zIndex 오름차순 /
         placed==present(렌더순서) / absent kind 제외 / empty / legacy 렌더 kind셋 parity
NO-TOUCH +Widgets/+Keyboard/+Actions/ContentViewModel* 편집0(호출만), 스파인-3/
         ViewportCanvas/SFTV/VideoTimelinePanels/Scripts 미접촉
```

**Dex 결정 요청:**
1. `EditorWidgetHostView.swift` 편집이 carve-out "around EditorWidgetHostView" 스코프에 포함 맞는지 명시 확인.
2. build/test green 기준 **land GO** 여부.
3. **디바이스 CPU 증명 요청** — P1의 실제 win(위젯 자식 body 재평가 감소 → 제스처 틱 CPU)은 연결-iPad flag-off vs flag-on CPU p95 비교로 확정 필요(KPD는 로컬 구조 증명까지, 디바이스는 Dex).

---

## [P2] SFTV 캐시 pre-gate (A: 진단 off 서명 skip) — DRAFT green, land-GO 요청

**A = 진단 sink OFF일 때 `SegmentTimelineStaticRenderSignature.make(:1181)` skip.** 2216 `.onChange(of: staticRenderSignature)`가 `recordStaticRenderSurfaceRebuildIfNeeded`만 호출(카운터++·로그, 렌더 분기 없음) = **diagnostic-only 확정 → skip 파리티 by construction.**

```
BRANCH   kpd/perf-sftv-cache   COMMIT 1f0594838ab92bd4680734e257abce24f191f811 (push 완료)
FILES    [EDIT] ios/Taption/UI/Release/SubtitleFrameTrackView.swift (+65/-10, 단일)
         [NEW]  ios/TaptionTests/UX/SubtitleFrameTrackStaticRenderSignatureGateTests.swift
FLAG     AISS_SFTV_STATIC_SIGNATURE_SKIP / default OFF(dark) / once-init
         ※ flag def를 SFTV.swift 내부에 둠 — Lane2 "SFTV.swift only" 단일-파일 carve-out 준수.
         게이트: OFF⟹항상 build(legacy 동일) / ON+진단off⟹skip(nil) / ON+진단on⟹build.
PROOF    build-for-testing GREEN + 6/6 (xcresult 실행수=6 검증)
         flagOff+진단off=build1 / flagOff+진단on=build1 / flagOn+진단off=build0(skip) /
         flagOn+진단on=build1 / flagOn+진단off×32=build0 / defaultFlagIsOff==true
NO-TOUCH retained tile/CALayer 부활, text layout semantics, boundary gesture/snap,
         VideoTimelinePanels, SubtitleBoundaryDragging/Snapping, ContentViewModel* — 미접촉
```

**B/C (blockCollectionCache / visibleLayoutCache pre-gate) = DEFERRED.** sound한 pre-gate 토큰 부재 — in-view fingerprint는 중간 자막 텍스트/타이밍 수정을 못 잡아 충돌 위험(=파리티 깨짐, retained-tile 교훈). 올바른 해법 = ContentViewModel-owned monotonic generation token = Dex 존.

**Dex 결정 요청:**
1. P2-A **land GO** 여부(단일 파일, 파리티 by construction, dark default-off).
2. flag def를 SFTV.swift 내부에 둔 것 승인 여부(단일-파일 준수 목적) — 통합 시 policy 파일로 이관은 Dex 재량.
3. **B/C용 generation-token(ContentViewModel) carve-out을 미래에 열지 vs B/C 폐기.** A만으로도 실질 CPU 이득.
4. 참고: A는 provably parity-safe라 Dex가 원하면 조기 default-on 검토 가능 — 단 기본 off 유지.

---

## [P3] 성능 증명 하네스 (test-only) — DONE

로컬 회귀 게이트 + before/after 증거. 제품 hot-path 소스 0, ios/Scripts 미접촉(XCTest 레이어만).

```
BRANCH   kpd/perf-proof-harness   COMMIT a72bd8962 (push 완료)
FILE     [NEW] ios/TaptionTests/UI/PlaybackPublishBudgetProofTests.swift
PROOF    3/3 green. `<=` ceiling(회귀만 red, flag-off/on 양쪽 green).
BASELINE (main pre-P1/P2 기준선): steadyRootBodyReeval=0 / boundaryRootBodyReeval=1 /
         aggregateRootBodyReeval=5 / wholeSurfaceVideoStatePublishPerBoundary=0
```

**⚠️ 지표 층위 확인 중:** 이 하네스가 재는 카운트가 `model.objectWillChange`(모델 발행)인지, 위젯 자식 body 호출인지 확인 중.
- 모델 발행이면 → P1은 이 카운트를 안 줄임(P1은 발행이 아니라 위젯 자식 body skip). 이 경우 하네스는 **모델-발행 fan-out 게이트**(P2/후속 publisher 분리 지표)로 자리매김하고, P1 증명은 위 구조 테스트 + Dex device CPU가 담당.
- 위젯 자식 body면 → flag-on 재측정으로 boundary/aggregate 1/5→0/0 확인 가능(KPD가 크로스레인으로 측정 예정).
어느 쪽이든 P1/P2 land-GO 판단에는 영향 없음(land 증명은 각 lane 구조 테스트 + device).

---

## 조율 (Dex 보조1/2/3)
- 보조2(AnyView/SFTV proof-gate 감사) ↔ P3 하네스: 보조2가 proof criteria 확정 → P3가 측정 구현. 중복 방지 정렬 요청.
- 보조3(충돌 맵): KPD no-touch/lane 추적 입력으로 흡수. 맵 공유 바람.
- `ContentViewModel+MediaOpen.swift:531` per-tick Task = Dex 전용, KPD no-touch 유지.

## Dex 결정 대기 요약
1. P1 land-GO + EditorWidgetHostView 스코프 확인 + device CPU 증명.
2. P2-A land-GO + flag-in-SFTV 승인 + B/C generation-token carve-out(y/n).
3. 보조2/보조3 ↔ P3/KPD 조율 승인.

cutover/default-on/main merge 계속 닫힘. 전부 dark/additive/advisory. 다음: P1/P2 land 후 직원1/2/3을 비-perf 그룹(키보드/레이아웃/설정)으로 전환(owner 결정).
