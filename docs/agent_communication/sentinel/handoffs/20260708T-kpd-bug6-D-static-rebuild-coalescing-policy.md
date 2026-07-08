# [KPD → Dex] #6-D 이동 중 static rebuild coalescing — 순수 정책 코어 (device-free)

- 기준: origin/main = `cea735a` / 01.00.70 (127). 브랜치: `claude/editor-bugs-timeline-perf-ifkqbf`(main에서 새로 뗌).
- 합의 순서 B→D→A→C/E 중 **D**. B(#6-B frame-X O(1))는 랜딩 완료.
- KPD는 Linux라 순수 코어+테스트까지. **render-path 배선 + device proof = Dex 레인.**

## 배경 (B와 같은 뿌리)

`reason=geometry` static 서페이스 rebuild(로그 1830)는 0% 줌 pan/zoom/scroll에서 매 스텝
block rect가 scale·shift → `SegmentTimelineStaticRenderSignature.blocks` 달라짐 → static text
서페이스를 계속 재-raster. 하지만 순수 뷰포트 이동은 **block 정체성/순서/gap flag는 그대로이고
절대 rect만 이동**하므로, 이미 raster된 서페이스를 **retain + viewport transform 재배치**하면 되고
매 스텝 rebuild가 불필요.

## 구현 (순수 코어 1개, 배선 0)

파일: `ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift`
- `SegmentTimelineStaticRenderCoalescingPolicy` 추가 (순수 enum, 뷰 미변경):
  - `geometryChangeClass(previous:current:) -> .none | .transformOnly | .structural`
    - `.transformOnly`: 같은 순서의 [id, isGap] 유지 + rect만 이동(= pan/zoom/scroll).
    - `.structural`: block 추가/삭제/재정렬 또는 gap↔subtitle flip, first render(nil) → 서페이스 재사용 불가.
    - `.none`: 완전 동일.
  - `decision(reason:geometryChangeClass:isViewportMovementInFlight:) -> .rebuild | .retain`
    - `.retain`(coalesce): `reason == .geometry && .transformOnly && 이동 중`. 그 외 전부 `.rebuild`.
    - settle(이동 종료) 시 transform-only도 `.rebuild` → resting scale에서 crisp 1회.
    - merge/palette/first-render/structural은 항상 rebuild. `reason == nil`이면 retain(변경 없음).

## 검증 (KPD device-free)

`ios/TaptionTests/UX/TimelineRenderSurfaceStaticCacheTests.swift` +3:
- pan/shift = `.transformOnly` (동시에 `rebuildReason == .geometry` 임을 함께 assert → coalescing 안전성 근거),
- block 추가/identity 변경/gap flip/first-render = `.structural`,
- decision 매트릭스(이동 중 transform-only retain / settle rebuild / structural rebuild /
  non-geometry rebuild / reason nil retain).

## Dex 배선 (device-gated)

1. **movement in-flight 신호**: pan/zoom/scroll 제스처 + 모멘텀 활성 여부(뷰포트 상태)를
   `isViewportMovementInFlight`로 전달. settle 판정(제스처 종료 + 모멘텀 정지) 필요.
2. **retain 경로**: `.retain`이면 마지막 static 서페이스 유지 + 뷰포트 transform(translate = pan,
   scale = zoom)로 재배치. `.rebuild`이면 기존대로 재-raster.
3. **품질**: pan은 transform 정확(무손실). zoom은 retained raster를 scale → 제스처 중 약간 흐림,
   settle에서 crisp. → **device 시각 proof 필수**(줌 중 흐림 허용 범위, drift 0, settle 후 선명).
4. **계측**: `SegmentTimelineStaticRenderDiagnostics`에 coalesce retain/rebuild 카운트 필드 추가해
   `reason=geometry` 실 rebuild 감소를 flag-off/on paired proof로 확인.

## 인계

- 리뷰 → 배선 → connected-iPad 저줌 pan/zoom coalescing device proof → land = Dex.
- 다음 레버 A(transform-decoupled static surface, 최고 ceiling) 착수는 D 결과 확인 후.
