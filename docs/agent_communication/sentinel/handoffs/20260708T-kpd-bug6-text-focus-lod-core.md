# [KPD → Dex] #6 텍스트 focus-LOD 순수 코어 (device-free)

- 기준: origin/main = `9cfafb2e` / 01.00.70 (127). 브랜치: `claude/editor-bugs-timeline-perf-ifkqbf` (PR #3).
- Canvas fill draw-plan(별건)이 fill 레이어를 1패스로 붕괴시키면, 텍스트는 이 focus-LOD가 **현재 프레임
  주변 + 선택/활성만** 그리게 함. 오너의 "현재 프레임 자막만" 아이디어를 오버뷰용으로 정식화.
- KPD는 Linux → 순수 코어+테스트. 렌더 배선·window/threshold device 튜닝 = Dex 레인.

## 구현 (순수 코어, 배선 0)

파일: `ios/Taption/UI/Release/SegmentTimelineTextFocusLODPolicy.swift`
- `isActive(visibleBlockCount:activationBlockCount:)`: 밀도 임계 미만이면 focus-LOD 비활성(=기존처럼 legible 전부 텍스트).
- `isWithinFocusWindow(lowerFrame:upperFrame:currentFrame:halfSpanFrames:)`: 블록 `[lower,upper)` ∩
  focus 창 `[current-half, current+half]` (half-open 경계 정확).
- `rendersText(isFocusLODActive:blockWidth:minTextWidth:isFocused:withinFocusWindow:)`:
  (1) `width < minTextWidth`면 텍스트 없음(판독 불가), (2) 비활성이면 legible 전부 텍스트,
  (3) 활성이면 **focused(선택/활성/편집) 또는 창 내부**만 텍스트.
- `textRenderingIDs(blocks:currentFrame:focusHalfSpanFrames:minTextWidth:focusedIDs:activationBlockCount:) -> Set<UUID>`:
  위를 합쳐 텍스트 그릴 id 집합 반환. 나머지 = fill-only.

테스트: `ios/TaptionTests/UX/SegmentTimelineTextFocusLODPolicyTests.swift` +5 (밀도 게이트, 창 교차 half-open
경계, legibility→focus 게이팅, dense/sparse 합성).

## Dex 배선 (device-gated)

1. `Block` 빌드: 가시 블록의 frame range + 렌더 width. `focusedIDs` = {selectedSubtitleID, activeSubtitleID,
   editingSubtitleID}. `currentFrame` = 재생/스크럽 프레임.
2. `textRenderingIDs` 결과에 속한 블록만 텍스트 레이어(SwiftUI/CTLine) 렌더, 나머지는 Canvas fill draw-plan의
   fill만. 활성/선택 하이라이트 오버레이는 그대로.
3. 튜닝: `activationBlockCount`(밀도 발동), `focusHalfSpanFrames`(창 크기), `minTextWidth`(판독 하한) —
   저줌 iPad에서 텍스트 누락 체감 없이 뷰/레이아웃 비용 감소하는 값. flag-off/on 측정.

## 인계
- Canvas fill 코어(별 handoff)와 **상보**: fill=1패스, 텍스트=focus만. 둘 합치면 저줌 오버뷰가
  "fill 소수 + 텍스트 소수 + 뷰 노드 최소".
- 리뷰 → 배선 → iPad 측정/튜닝 → 채택 = Dex.
