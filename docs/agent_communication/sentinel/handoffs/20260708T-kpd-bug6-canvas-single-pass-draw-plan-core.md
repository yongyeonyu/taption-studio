# [KPD → Dex] #6 GPU 렌더 — Canvas 단일패스 draw-plan 순수 코어 (device-free)

- 기준: origin/main = `9cfafb2e` / 01.00.70 (127). 브랜치: `claude/editor-bugs-timeline-perf-ifkqbf` (PR #3).
- 오너 지시: "2D인데 왜 무겁나, GPU로 가볍게 그려라" → 단일 GPU 패스 draw-plan 착수.
- KPD는 Linux(컴파일러·profiler 없음) → 순수 코어+테스트. **Canvas/Metal 뷰 배선·프로파일·land = Dex device 레인.**

## 근거 (왜 이 코어인가)

병목은 GPU가 아니라 **N천 개 per-segment SwiftUI/UIKit 뷰 노드의 CPU 합성**. 해법 = 뷰 노드 0으로
**한 번의 즉시모드 패스**(SwiftUI `Canvas`/Metal)로 fill을 그림. OpenGL은 iOS deprecated → 채택 금지.
과거 retained-tile CALayer는 device 회귀(폐기) → **dark-flag + iPad 측정으로만**.

## 구현 (순수 코어, 배선 0)

파일: `ios/Taption/UI/Release/SegmentTimelineCanvasDrawPlan.swift`
- `SegmentTimelineCanvasDrawPlan.fillCommands(blocks:visibleMinX:visibleMaxX:coalesceBelowWidth:)`
  - 입력 `FillBlock { id, rect, isGap, fillColorSignature }` — 스타일은 caller가 signature로 해석(코어는
    UIColor/SwiftUI 비의존, pure).
  - 출력 `FillCommand { rect, isGap, fillColorSignature, sourceIDs:[UUID] }` — 단일 패스 draw 순서 리스트.
  - 동작: (1) 가시 윈도우 `[visibleMinX, visibleMaxX)` 밖 컬링(degenerate 윈도우면 컬링 비활성=아무것도 숨기지 않음),
    (2) 인접 **같은 kind + 같은 color** sub-threshold(`< coalesceBelowWidth`) run을 **true-union rect** 1개로 병합
    (Dex의 9cfafb2 union 하드닝과 동일 규칙: minY/maxY까지 union). threshold 이상·kind/color 경계는 분리, 순서 보존.
- 효과: 0% 줌에서 수천 sub-pixel bar → aggregate fill 소수 + 뷰 노드 0. 가시 윈도우 컬링으로 고줌도 O(visible).

테스트: `ios/TaptionTests/UX/SegmentTimelineCanvasDrawPlanTests.swift` +5 (컬링/degenerate·empty,
same-kind·color 병합, true-union 세로 span, threshold-off passthrough).

## Dex 배선 (device-gated)

1. **입력 빌드**: 렌더 블록 → `FillBlock`(기존 chrome style resolve로 fillColorSignature 산출, isGap).
   가시 윈도우 minX/maxX = viewport content offset/width. coalesceBelowWidth = 저줌 임계(device 튜닝).
2. **Canvas 뷰**(권장 1순위): `Canvas { ctx, size in for cmd in commands { ctx.fill(Path(cmd.rect), with: .color(...)) } }`
   — 뷰 노드 0, 1 패스. 기존 SwiftUI per-segment 트랙과 **dark-flag 교체**.
3. **텍스트/오버레이**: 본 코어는 fill 레이어 한정. 텍스트는 focus-LOD(현재 프레임/선택 주변만)로 별도 —
   저줌에선 판독 불가라 fill만으로 충분. 활성/선택 하이라이트는 기존 dynamic overlay 유지(정적 서명 제외).
4. **측정**: flag-off/on `analyze_reactive_body_reeval_cost.py` + 저줌 zoom/pan frame-time + `reason=geometry`
   실 raster/뷰 리빌드 감소 + 시각 parity(색·형상 동일) connected-iPad. Metal은 Canvas 상한 부족 시 승급(C6/C7).

## 인계
- 리뷰 → dark-flag Canvas 뷰 배선 → iPad 측정(vs 기존 SwiftUI 트랙) → 채택 시 default-on = Dex.
- 이 코어는 A/D "1장 표면"과 상보: A/D는 정적 표면 retain+transform, 본 코어는 그 표면을 **뷰 노드 없이 1패스로 생성**.
