# [KPD → Dex] #6 레버 A — transform-decoupled static surface, 순수 geometry/decision 코어 (device-free)

- 기준: origin/main = `cea735a` / 01.00.70 (127). 브랜치: `claude/editor-bugs-timeline-perf-ifkqbf` (PR #2).
- 합의 순서 B→D→**A**→C/E 중 A (최고 ceiling, 구조적). B 랜딩 완료, D는 PR #2에.
- KPD는 Linux → 순수 코어+테스트. **raster 캡처 + layer transform 배선 + device proof = Dex 레인.**

## 핵심 통찰 (정확 아핀)

static block rect는 content 좌표에서 `x = contentWidth * frame / totalFrames`, `width =
contentWidth * span / totalFrames` — **contentWidth에 순수 선형**. 따라서 base 배율(baseContentWidth)에서
한 번 raster한 표면을 임의 zoom(currentContentWidth)로 옮기는 변환은 **content 원점(x=0) 기준 scale
k = current/base** 단 하나이며 **per-block drift 0**(정확). 세로(y·height)는 zoom 불변. 팬은 기존
viewport contentOffset가 처리하므로 표면 자체 transform엔 **translateX=0**.

→ static text/chrome를 stable 로컬 배율에서 1회 raster하고, zoom/pan은 layer transform으로 재배치.
re-raster는 **구조 변경(structural)** 또는 **scale drift가 커져 흐려질 때(crispness LOD)**만.

## 구현 (순수 코어, 배선 0)

파일: `ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift`
- `SegmentTimelineStaticSurfaceTransformPolicy` 추가:
  - `ViewportTransform { scaleX, translateX }` (+ `.identity`), `Projection { reuse(ViewportTransform), reraster }`.
  - `viewportTransform(baseContentWidth:currentContentWidth:)` → `scaleX = current/base`, `translateX = 0`.
    비유한/비양수 입력은 identity fallback.
  - `projection(geometryChangeClass:baseContentWidth:currentContentWidth:maxScaleDriftForCrispReuse:)`
    → `.structural`이면 reraster / degenerate width면 reraster / `drift = max(scale, 1/scale)`가 bound
    초과면 reraster / 그 외 `.reuse(transform)`.
  - `geometryChangeClass`는 #6-D의 `SegmentTimelineStaticRenderCoalescingPolicy.GeometryChangeClass`를
    재사용하되 **base 서명(마지막 raster 시점) 대비**로 측정 → 오래된 base가 여러 transform-only 스텝을
    가로질러 재사용됨.

테스트: `TimelineRenderSurfaceStaticCacheTests` +3 (scale 선형성/identity fallback, bound 내 reuse,
structural·drift 초과·degenerate reraster).

## Dex 배선 (device-gated)

1. **base raster 캡처**: static 표면을 raster할 때 baseContentWidth + base 서명(block identity/frame-span)
   저장. `projection`에 현재 contentWidth·geometryChangeClass(base 대비) 전달.
2. **reuse 경로**: `.reuse(transform)`이면 retained 표면 layer에 `scaleX`(원점 anchor) 적용 + 팬은
   기존 contentOffset. `.reraster`이면 새 base로 재-raster.
3. **crispness LOD**: `maxScaleDriftForCrispReuse`를 device로 튜닝(예: 0.5×~2× 재사용, 초과 re-raster).
   upscale 흐림 허용선 = 실기기 시각 확인.
4. **#6-D와 합성**: D(이동 중 coalescing)의 retain 결정에 A의 transform을 실제로 입혀 정확 재배치.
   정적 상태(이동 아님)에서도 zoom 단계마다 reuse+transform로 raster 회피 가능(bound 내).
5. **proof**: `reason=geometry` 실 raster 감소 flag-off/on + 저줌 zoom/pan frame-time + 시각 parity
   (settle/재사용 표면 선명, drift 없음) connected-iPad.

## 인계
- 리뷰 → 배선(D+A 합성) → device proof → land = Dex.
- 다음: C/E(LOD 폴리시)는 A/D device 결과 후 필요 시.
