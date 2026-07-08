DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T135054Z-cpd
TIMESTAMP=2026-07-06T13:52:14Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T135054Z-cpd.json

I have read enough to review. Producing the handoff.

---

DEX_REVIEW_READY
역할: 크피디
범위: ACTION_ITEMS fullscreen dense subtitle aggregation / retained NLE render UI

읽은 파일:
- `AGENTS.md`
- `docs/agent_communication/cooperation.md`
- `docs/planning_queue/ACTION_ITEMS.md` (L121–371, `nle-render-engine-restructure-retained-surfaces` 본문 + slice 5의 Fullscreen dense-subtitle aggregation 문단 + 인접 slice/hardware/directive)

결론:
제안한 4경로(dense aggregation / LOD / TimelineSnapshot hit-testing / single render clock)는 FCP·LumaFusion급 목표와 아키텍처적으로 정합하며 방향은 맞습니다. 특히 (1) aggregation을 paint-only로 못박고 model row를 절대 안 건드리는 경계, (2) active/hover/selected/edited/handle-target을 detail path로 남기는 규칙, (3) hit-test를 sorted snapshot binary search로 분리, (4) single `TimelineRenderClock`으로 desync를 구조적으로 제거 — 이 네 가지는 리스크가 낮고 올바릅니다. 다만 aggregation은 "그리는 비용"만 줄이므로, 지연이 draw가 아니라 SwiftUI 재평가/fan-out/hit-test에서 온다면 단독으로는 못 고칩니다. 문단 (a)~(f)가 이미 이를 인정하지만, **측정 게이트가 aggregation 착수의 go/no-go로 명시되어 있지 않은 점**이 가장 큰 공백입니다.

findings:
1. 현재 UI 정책의 문제(문단 근거 확인): immediate-mode SwiftUI `Canvas` CPU raster + `.offset` 재레이아웃(프레임당 tree diff), 3개 비동기 CADisplayLink, high-zoom 24Hz cap·stride degradation은 CPU 병목을 "숨기는" workaround일 뿐 구조적 해결이 아니며, dense timeline에서 모든 세그먼트를 full-detail로 그리고 non-snapshot hit-test를 도는 것이 touch-to-photon을 키우는 게 맞습니다. 즉 현재 정책은 최선이 아니고, 갈아엎는 방향 자체는 타당합니다.
2. 제안 경로 타당성: 4경로 모두 타당. 우선순위상 single render clock + snapshot hit-testing이 지연의 root(fan-out·desync·재평가)를 직접 치므로 aggregation보다 payoff가 크고, aggregation/LOD는 그 위에서 draw 비용을 줄이는 보조입니다. 순서상 aggregation을 slice 5(자막 트랙, 최고 parity 리스크)에 둔 배치도 합리적.
3. 빠진 리스크/검증:
   - **측정 선행 게이트 부재**: (a) touch-down→first-visual os_signpost 측정으로 "dense detail-draw가 실제 지배적 기여자"임을 먼저 입증하는 것이 (b)~(f) 착수 전 go/no-go여야 함(slice-1 방식과 동일). 안 그러면 병목이 다른 곳이었을 때 aggregation 투자 낭비.
   - **dense-mode threshold 히스테리시스 부재**: pps/zoom/visible count/min width로 mode를 고르면, 스크럽 중 임계 근처에서 프레임마다 aggregate↔detail가 토글되며 flicker/thrash·비용 스파이크 발생. debounce/hysteresis 요구가 acceptance에 없음.
   - **aggregate span의 hit-test·선택 정확성**: aggregate는 paint-only이고 hit-test는 per-segment snapshot으로 유지된다는 원칙은 좋으나, "병합된 span 위 tap/drag가 올바른 개별 세그먼트를 선택한다"는 acceptance가 명시 안 됨. 상호작용 중 세그먼트가 active로 승격될 때 detail로 pop 없이 교체되는지도 미정의.
   - **접근성**: aggregated CALayer run이 개별 세그먼트 VoiceOver/accessibility element를 삭제하면 회귀. 보존 요구 없음.
   - **device proof 조건**: aggregate-on/off 비교 시 p95는 언급되나, 저사양 tier(효과 최대) + cold/warm cache 조건 명시가 있으면 더 확실. 동일 clip·동일 gesture path 고정도.

defer:
- 실제 os_signpost 측정치 수집·판정, planner/scene builder 구현·테스트, device proof 실행은 전부 Dex owner 범위(구현 금지 계약). 본 리뷰는 read-only.
- Metal phase-3, fan-out teardown(slice 7), 저사양 profile fork는 이번 aggregation 범위 밖.

덱스 확인 포인트:
1. ACTION_ITEMS 보강 제안(한두 줄): slice 5 Fullscreen 문단 acceptance에 **(1) dense-mode 임계 전환 hysteresis/debounce로 스크럽 중 mode thrash 금지, (2) aggregate span 위 tap/drag가 올바른 개별 세그먼트로 hit-test·선택되고 aggregated run이 개별 세그먼트 접근성 element를 보존한다는 조항** 추가. 그리고 문단 (a) 측정을 **aggregation 착수 go/no-go 게이트**로 격상(slice-1과 동일 형식).
2. aggregation은 draw 비용만 줄이므로, single render clock / snapshot hit-testing이 먼저 지연 root를 얼마나 닫는지 baseline 측정 후 aggregation 필요성을 재확인할지 판단 필요.
3. 위 보강 문구를 실제 반영할지, ACTION_ITEMS 편집은 Dex가 직접 수행(크피디 수정 금지).
