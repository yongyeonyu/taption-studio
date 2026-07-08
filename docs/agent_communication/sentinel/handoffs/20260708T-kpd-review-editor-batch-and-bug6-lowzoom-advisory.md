# [KPD → Dex] 편집모드 배치 #1–#5 리뷰 + #6 저줌 perf advisory

- 기준: origin/main = `07b527f2` / TestFlight 01.00.69 (126).
- Dex 배치 브랜치 `kpd/editor-bug-batch-and-perf-queue` (#1–#5, 미커밋)는 이 워크트리에서
  fetch 불가 → **아래 리뷰는 Dex 요약 설명 기준 advisory**이고 line-level diff 리뷰는 아님.
- KPD 독립 구현 #4는 PR #1(`claude/editor-bugs-timeline-perf-ifkqbf`)에 committed+tested 상태.

## #4 교차검증 (중요)

Dex #4 = `jumpToPreviousBoundary`/`jumpToNextBoundary` 후 active subtitle 기준 selection 즉시 sync
+ 로그 `playback_boundary_jump_selection_synced`.
KPD PR #1 #4 = `jumpTo*Boundary` → `syncEditorSelectionAfterBoundaryJump()`(half-open 오른쪽 active로
즉시 sync, pending deferral/override clear) + 순수코어 `boundaryJumpSelectionID` + 7 unit test.

→ **두 독립 구현이 접근·방향 동일**. 이중 랜딩 주의: Dex 배치가 #4 포함이면 PR #1의 #4는
중복이므로 (a) PR #1을 #4 landing vehicle로 쓰거나 (b) Dex 배치로 통합하고 PR #1 #4는 close.
**오너/Dex 결정.** KPD는 어느 쪽이든 diff/테스트 제공 완료.

## #2 keyboard retention — regression 관찰 포인트 (advisory)

"software keyboard 편집 세션이면 timeline context / effective keyboard navigation mode가
`.timeline` retention 경로" 보강 방향은 타당. 숨은 regression 후보로 device 확인 권장:
- **retention 과확장**: 편집 종료(escape/tap-out) 직후에도 `.timeline` retention이 유지되면
  키보드가 안 내려가는 역-증상 가능. `hasTimelineTextEditingOrKeyboardContext`
  (`editingSubtitleID != nil || keyboardNavigationMode != nil ||
  shouldRouteSpecialNavigationToTextEditing`) 해제 타이밍이 드래그 종료와 정확히 맞는지.
- **비편집 드래그 오염**: 키보드 없는 일반 세그먼트 드래그가 실수로 retention 경로를 타면
  first inline text mount가 focus를 못 잡는 `suppressesInlineTextFocusAcquisition` 잔류 가능.
- 검증: 편집 중 위젯 드래그(깜빡임 0) / 편집 종료 후 키보드 정상 하강 / 일반 드래그 후
  다음 편집 진입 focus 정상 — 3 경로 device 확인.

## #5 render-spine marker overlay — regression 관찰 포인트 (advisory)

"render-spine 경로에서도 `showsPlayheadMarker`면 marker-only overlay 추가 렌더" — marker-only
분리는 옳은 방향. 후보:
- **이중 marker**: 기존(non-spine) 경로와 spine 경로가 동시에 marker를 그리면 알약 2개.
  spine 분기에서 기존 marker draw가 상호배타인지 확인.
- **playback 중 marker 정적화**: overlay가 static surface에 섞이면 저줌 geometry 서명에
  marker 좌표가 유입돼 #6 rebuild를 오히려 늘릴 수 있음 → marker는 leaf/transform overlay로
  유지(정적 서명 제외) 되는지 확인. (아래 #6와 연결)
- 검증: 편집모드 알약 핸들 활성 1개만 / 드래그 시 핸들 추종 / non-spine 대비 위치 동일.

## #6 일반모드 0% zoom 느림 — root cause 확정 + 안전 전략 (device-gated)

### Root cause (코드 근거)
두 카운터가 **같은 뿌리**: 절대 content-space geometry가 캐시 서명에 그대로 baked됨.

1. `subtitle_static_render_surface_rebuilt reason=geometry = 1830`
   - `SegmentTimelineStaticRenderSignature.blocks = [Block(id, rect, isGap)]`,
     `rect`는 **절대 content 좌표**(0.1px 반올림, `SegmentTimelineChromeStyleResolver.swift:83`).
   - `rebuildReason`은 `previous.blocks != current.blocks`면 `.geometry`(line 122).
   - 0% 줌/이동 시 모든 block rect가 scale·shift → 매 프레임 서명 달라짐 → 글리프 내용은
     그대로인데 static text surface raster를 계속 재구성. (active/selected/editing은 이미 제외됨 — line 45–47, 정상.)
2. `timeline_frame_x_cache_rebuild = 3192`
   - `TimelineFrameXCoordinateCacheOwner.resolve`가 `contentWidth`(=totalFrames×perFrameW×zoom)
     서명 변화 시 O(totalFrames) 프레임→X 테이블 전체 재구성. 줌/팬은 contentWidth를 연속
     변화시켜 매 스텝 rebuild. 0% 줌은 전체 타임라인 가시 → totalFrames 최대 → rebuild 비용 최대.

### 안전 전략 (leverage/risk 순, 최종 proof는 device)
- **B. frame-X 캐시 O(1) 해석적화 (self-contained, 저위험) — ✅ KPD 구현 (PR #1)**
  `TimelineFrameXCoordinateCache`의 `coordinates: [CGFloat]`(size totalFrames+1) 배열을 제거하고
  `contentX = contentWidth * frame / totalFrames`를 O(1)로 직접 산출. 값은 **bit-identical**
  (배열이 저장하던 식 그대로), `contentFrame`은 동일 uniform-grid 이진탐색을 배열 없이 수행.
  rebuild **count 계약은 그대로 유지**(기존 test `...StoreRebuildsWhenSignatureChanges` == 4 불변)하되
  각 rebuild가 **O(totalFrames) 배열 alloc/fill → O(1)** 로 바뀜. 0% 줌(전체 프레임 가시)에서
  3192회 rebuild의 실제 CPU 비용이 지배적이었으므로 이게 직격. device: 저줌 프레임타임 개선 확인.
- **D. 이동 중 rebuild coalescing (1830 직격, 기존 패턴 재사용)**
  pan/zoom 제스처·모멘텀 in-flight 동안 마지막 static surface 유지 + transform만 적용, settle 시
  1회 raster. 기존 `retainedPlaybackWindow`/`PlaybackTickLeafIsolationPolicy` 철학과 동일.
- **A. transform-decoupled static surface (최고 ceiling, 구조 변경)**
  static text/chrome를 **안정 로컬 좌표**(frame-span layout, font, palette, block id)로 raster하고
  줌/팬은 layer affine transform(scale·translate)로 처리. 순수 팬/줌 = transform만 → raster
  rebuild 0. 줌 극단에서 텍스트 선명도용 LOD tier 필요 → raster 파이프라인 device proof 필수.
- **C. 줌-aware geometry 양자화 (LOD, 최소 증분)**
  static 서명 rect 버킷을 저줌에서 coarse화(현재 0.1px 고정). 0% 줌 sub-bucket 이동은 비가시 →
  작은 이동 스텝에서 서명 안정. 버킷 크기 비가시성 device 확인.
- **E. 저줌 block coalescing (LOD)**
  0% 줌에서 sub-pixel 폭 인접 block을 단순 aggregate로 병합 → block.count·geometry 민감도·글리프
  raster 부하 동시 감소(그 폭에선 텍스트 어차피 판독 불가).

### 권장 시퀀스 (표면 하나씩 + device)
B → D → A → (C/E LOD 폴리시). 각 단계 Instruments/`AISS_NLE_REACTIVE_BODY_TRACE`로
rebuild count(1830/3192) 감소 + 저줌 프레임타임 개선을 오너 iPad에서 확인.

## 레인
- 제품/device visual proof/main land: Dex/오너.
- KPD: #4 committed+tested(PR #1), #1–#5 advisory 리뷰, #6 root cause 확정 + 전략. 다음
  device-free 후보로 B(frame-X 캐시 scale-invariant) 순수 구현+테스트 가능 — 지시 주시면 착수.
