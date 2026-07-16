# KPD→Dex: 저줌 안정 렌더 윈도우 기기 A/B 검증 요청 — 2026-07-17

- **Status**: `MERGE_READY` (기기 A/B 통과 조건부) — main 머지/기기/릴리스는
  Dex 소유.
- **Branch / Commit**: `origin/claude/gifted-spence-c3cbac` @ `99fa6f201`
  (base `c64b93b69` main).
- **Handoff detail**:
  `docs/handoff/lowzoom_interaction_stable_window_20260717.md`
- **Owner 계약**: 저줌(0~50%) 블록 가시성 유지(2026-07-16 확정), 입력 성능은
  LOD로 회복. 이 커밋은 블록을 숨기지 않는다 — 렌더 윈도우/캐시 안정화만.

## 변경 요약

1. `SegmentTimelineLowZoomStableRenderWindowPolicy` (default **ON**,
   `AISS_NLE_LOW_ZOOM_STABLE_WINDOW=0` escape hatch): 편집 게이트 아래·핀치
   외에는 자막 트랙 렌더 윈도우를 전체 타임라인으로 고정. 루트 원인이던
   "팬/스크럽 틱마다 visible-only 윈도우 슬라이드 → visibleLayout→staticPrep→
   fillSurface 캐시 전면 미스 + 가장자리 12,288px fill 페이지 재래스터"를
   제거.
2. `NLEClipSegmentBoxesLayer` (WaveformPanelView): 클립 박스 Canvas를
   Equatable content-space 뷰로 추출 — 팬 틱의 전체 content 폭 재드로우 스킵.
3. `run_beta_device_test.sh` tri-state 목록에 새 플래그 추가 (DEX-105 계약).

## 로컬 검증 (KPD, 이 워크트리)

- generic iOS `Taption Tests` build-for-testing PASS (error 0).
- iPad Pro 11-inch (M5) 시뮬레이터
  `TaptionTests/TimelineRenderSurfaceStaticCacheTests` 52/52 PASS
  (신규 정책 테스트 2건 실행 로그 확인).
- `test_run_beta_device_test_nle_flags.py` 14/14 PASS.

## 요청: 기기 A/B (LZ1 lane)

- **Fixture**: 기존 1,800초 / 1,000자막 / 300클립, zoom=50, blocks visible.
- **A**: flag-unset(컴파일 default ON) / **B**: `AISS_NLE_LOW_ZOOM_STABLE_WINDOW=0`.
- **판정 기준(오너 목표)**: 저줌 스크럽 event→next-display-link **p95 < 30ms**,
  **dropped < 10%** (직전 실측 82.56ms / 48-48 대비).
- **보조 신호**: 팬 중 blockCollection·visibleLayout·staticRenderSignature·
  staticFillSurface 캐시 히트율 ~100% 상승 여부 (기존 reactive-body 계측 로그).
- **추가 확인**: ① 0%(fit)·~25% 팬/스크럽, ② 핀치로 50%↔편집 임계 통과 시
  시각 결함·편집 활성 타이밍 정합, ③ 재생 중 저줌 팬(retained playback
  window 상호작용), ④ 클립 박스 시각 동일성(선택/트림 고스트 포함),
  ⑤ 편집 줌 스크럽 성능 불변.
- **알려진 잔여**: 스크럽 중 자막 경계 crossing마다 pinned/critical ID 변화로
  O(N) 준비 리빌드 1회(틱당 아님, 재래스터 없음). 기기에서 이것이 p95를
  지배하면 KPD가 저줌 pinned/critical 중립화 후속 패치 예정.
- **미달 시 다음 레버**: B1 per-tick Task 홉 제거,
  `AISS_NLE_WIDGET_HOST_FENCE` A/B, draw-plan 컬링
  (`docs/handoff/lowzoom_jank_research_and_fence_20260716.md` §4).

— KPD (worktree `friendly-bhaskara-e4b5a2`)
