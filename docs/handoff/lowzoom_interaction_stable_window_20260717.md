# 저줌 상호작용 LOD — 안정 렌더 윈도우 + 클립박스 정적 레이어 — 2026-07-17

오너 확정(2026-07-16): 저줌(0~50%)에서 자막/클립 블록은 계속 보이고
(`SegmentTimelineLowZoomBlockVisibilityPolicy.defaultIsEnabled=false` 복원),
입력 성능은 LOD로 회복한다. 실측(30분/1,000자막, zoom=50, blocks visible):
표시·재생 PASS(Tier A p95 0.02ms), 상호작용 FAIL — event→next-display-link
p95 82.56ms, frame interval p95 84.15ms, dropped 48/48.
목표: 저줌 스크럽 event→display p95 < 30ms, dropped < 10%.

## 1. 루트 원인 (repo 감사)

저줌 팬/스크럽 틱마다 렌더 윈도우가 미끄러지며 캐시 세대가 전부 무효화된다:

1. `SubtitleSegmentRenderWindow.materializationFrameRange(isMovementInFlight:
   true)`는 **visible-only 윈도우**를 반환 — 뷰포트 오프셋 틱마다
   `renderFrameRange`가 변한다. (편집 줌에서 오프스크린 edit body
   선재료화를 막기 위한 설계가, per-segment 노드가 0인 저줌에서는
   역효과.)
2. → `SubtitleFrameTrackCacheGeneration.visibleLayout`(renderFrameRange
   포함)이 틱마다 달라져 `SubtitleFrameTrackVisibleLayoutCache` 미스:
   visible 블록 재수집 + 시그니처(전 블록 `SubtitleSegment` 사본) 비교 +
   O(N) 레이아웃 재계산.
3. → payload 세대 증가로
   `SubtitleFrameTrackStaticRenderPreparationCache` 미스: LOD 양자화/병합,
   정적 시그니처, fill 프리미티브 팩토리 O(N) 재실행.
4. → `SubtitleTimelineStaticFillSurfaceCache` 세대 fast-path 탈락; fill
   프리미티브는 content 좌표라 팬 중 시그니처는 대체로 일치하지만,
   **가장자리 블록이 윈도우에 드나들 때마다 해당 페이지(물리
   12,288px 폭) 서피스 재래스터**가 발생.
5. 웨이브폼 패널의 `nleClipSegmentBoxes`는 전체 content 폭 Canvas를
   틱마다 재생성(클로저 identity 변경) → 300클립 rounded-rect 패스
   재구축+재드로우/틱.

텍스트/화살표/핸들/edit body는 저줌에서 이미 게이트되어 있음
(`materializesTextAndEditBodies=false`, c114 파티션 ([],[],0)) — 남은
비용은 위 재계산/재래스터가 지배.

## 2. 변경 (이 커밋)

### A. `SegmentTimelineLowZoomStableRenderWindowPolicy` (신규, default ON)

`SegmentTimelineChromeStyleResolver.swift`. 저줌(블록 표시 && 편집 게이트
아래 && 핀치 비활성)에서 자막 트랙 렌더 윈도우를 **전체 타임라인
(0...totalFrames)으로 고정**. 팬/스크럽 틱에 renderFrameRange가 더 이상
변하지 않아 visible layout → static preparation → fill surface 캐시
세대가 전부 안정 — 틱당 비용이 "이미 래스터된 서피스 재배치"로 축소.

- 1회성 전량(full-range) 리빌드는 유한: 0~50% 밴드는 어차피 타임라인
  대부분이 가시 범위(0%=전체, 50%≈1/8)이고, 리빌드 빈도가 틱당→줌
  변경당으로 떨어짐.
- **핀치 중에는 비활성**(visible-only 유지): 핀치는 어차피 틱마다
  contentWidth가 변해 캐시가 무효화되므로 좁은 윈도우가 유리. 핀치
  경로의 기존 레버는 `AISS_NLE_STATIC_SURFACE_TRANSFORM`(별도, default
  OFF) 그대로.
- 편집 줌(화살표 게이트 위)은 기존 materialization 윈도우 그대로 —
  오프스크린 edit body 선재료화 금지 계약 불변.
- escape hatch: `AISS_NLE_LOW_ZOOM_STABLE_WINDOW=0` (launch-frozen).
- 잔여 per-crossing 리빌드: 스크럽 중 activeSubtitleID가 자막 경계를
  넘을 때 pinned/critical ID 변화로 O(N) 준비 리빌드 1회 발생(틱당
  아님, fill 서피스 재래스터 없음) — 편집 줌과 동일한 기존 동작.

### B. `NLEClipSegmentBoxesLayer` (WaveformPanelView.swift)

클립 박스 Canvas를 Equatable 뷰로 추출. geometry가 content 좌표(블록
집합·contentWidth·viewportWidth·widgetHeight에만 의존, 스크롤 오프셋
무관)이므로 팬/스크럽 틱의 뷰포트 클로저 재평가에서 `==` 통과 → 전체
content 폭 Canvas 재드로우 스킵. 시각 결과·좌표 계산은 기존과 동일.

### C. 계측/하네스

- `run_beta_device_test.sh` NLE LOD tri-state 플래그 목록에
  `AISS_NLE_LOW_ZOOM_STABLE_WINDOW` 추가 (DEX-105 tri-state 계약 유지).
- `test_run_beta_device_test_nle_flags.py`에 tri-state 케이스 추가.

### D. 테스트

`TimelineRenderSurfaceStaticCacheTests`:
- `lowZoomStableRenderWindowDefaultsToEnabled`
- `lowZoomStableRenderWindowActivatesOnlyBelowEditingGateOutsidePinch`
  (편집 줌/핀치/블록 숨김/escape hatch에서 비활성).

## 3. 로컬 검증 (2026-07-17, 이 워크트리)

- `python3 ios/Scripts/test_run_beta_device_test_nle_flags.py`: 14/14 PASS
  (신규 tri-state 케이스 포함).
- generic iOS `Taption Tests` build-for-testing: PASS (exit 0, error 0건).
- iPad Pro 11-inch (M5) 시뮬레이터,
  `-only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests`:
  Swift Testing **52 tests / 1 suite PASS** — 신규
  `lowZoomStableRenderWindowDefaultsToEnabled`,
  `lowZoomStableRenderWindowActivatesOnlyBelowEditingGateOutsidePinch`
  실행 로그로 확인. xcresult: `/tmp/lowzoom_stable_window_tests.xcresult`
  (로컬 임시).
- 기기(실측 p95/dropped) 검증은 §4 Dex 레인으로 이월.

## 4. Dex 기기 검증 요청

1. **A/B (LZ1 lane)**: 동일 30분/1,000자막/300클립 fixture, zoom=50,
   flag-unset(default ON) vs `AISS_NLE_LOW_ZOOM_STABLE_WINDOW=0`.
   판정: event→next-display-link p95 < 30ms, dropped < 10%(기존 48/48).
   보조 신호: `static_rebuild_count`/`cache` 로그에서 blockCollection·
   visibleLayout·staticRenderSignature·staticFillSurface 히트율이 팬 중
   ~100%로 상승하는지.
2. **0% (fit) / ~25% 줌** 팬/스크럽 재확인 — 세 표면(자막 트랙·웨이브폼·
   클립 스트립) 동시.
3. **경계 전환 정합**: 핀치로 50%↔편집 임계 통과 시 윈도우 모드 전환에
   시각 결함(블록 사라짐/지연 재료화) 없는지, 화살표·편집 활성 타이밍
   기존과 동일한지.
4. **회귀**: 재생 중 저줌 팬(기존 retained playback window와 상호작용),
   클립 박스 시각 동일성(선택/트림 고스트 포함), 편집 줌 스크럽 성능
   불변, 메모리(전량 visible layout 상주분 — ~2,000블록 사본 2세트).
5. 미달 시 다음 레버(연구 문서 §4): B1 per-tick Task 홉 제거,
   `AISS_NLE_WIDGET_HOST_FENCE` A/B, draw-plan 컬링 배선.

관련: `docs/handoff/lowzoom_jank_research_and_fence_20260716.md`,
`docs/validation_evidence/low_zoom_block_suppression_20260716.md`.
