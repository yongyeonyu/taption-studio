# DEX_REVIEW_READY

역할: 서린 (QA/False Confidence/Fixture Truth)
범위: [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift) Metal/Layer segment chrome overlay pruning 검토
읽은 파일:
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [SegmentTimelineChromeStyleResolver.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift)
- [TimelineLayerSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineLayerSurfaceView.swift)
- [TimelineMetalSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift)

결론:
`renderBackend`가 `.layer` 또는 `.metal`일 때 수백 개의 [SegmentTimelineChromeOverlayView](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift#L109) 마운트를 전면 생략(Pruning)하는 패치는 SwiftUI 오버레이 노드 수(`swiftui_node_count_estimate`)를 수백 개 수준으로 대폭 격감시켜 뷰 무효화 redraw 성능 향상에 **엄청난 실익을 가져다줍니다.**
그러나 **Metal 백엔드([TimelineMetalSurfaceView](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift))에서는 점선 테두리(`usesDashedStroke`) 드로잉 분기가 원천적으로 누락**되어 있어, Pruning 적용 시 자막 경계선 드래그 미리보기 및 머지 후보 지시선 등의 점선 스타일이 전부 강제 실선(solid stroke)으로 표시되는 **심각한 시각적 회귀(Visual Parity Loss)**가 발생합니다.

---

## Findings (분석 결과)

### 1. SwiftUI 노드 감축의 타당성 및 Parity 분석
- [SegmentTimelineChromeOverlayView](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift#L109)는 내부적으로 터치 이벤트를 완전히 차단(`.allowsHitTesting(false)`)하며 접근성 계층에서도 숨겨져 있는(`.accessibilityHidden(true)`) **순수 비주얼 데코레이션(테두리 선) 전용 뷰**입니다.
- 따라서 렌더러단에서 stroke/fill 그릴 책임을 100% 진다면, SwiftUI 계층에서 이를 마운트 해제하는 것은 기능 파괴(인터랙션 유실) 없이 **순수 렌더 노드 감축 성과만 취하는 안전한 최적화**가 맞습니다.

### 2. 치명적인 렌더링 누락 포인트 (Dashed Stroke Seam Gap)
- **CALayer 백엔드 (합격)**: [TimelineLayerSurfaceView.swift:L61-65](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineLayerSurfaceView.swift#L61-L65)는 `usesDashedStroke` 분기에 따라 `CAShapeLayer.lineDashPattern = [4, 3]`을 대입하므로, Pruning 이후에도 점선 테두리가 정상 렌더링됩니다.
- **Metal 백엔드 (실패)**: [TimelineMetalSurfaceView.swift:L319-326](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift#L319-L326)의 vertex processing 루프에서는 `usesDashedStroke` 속성을 무시하고, 모든 stroke를 `appendStrokeVertices`를 통한 4방향의 단순 solid rect vertex로 조립하여 밀어 넣습니다.
- **영향**: Pruning 적용 즉시, 자막 boundary 드래그 중인 경계선(`.isBoundaryDragAdjusted`) 및 머지 예정선(`.isMergePreviewCandidate`)이 점선 피드백을 잃고 일반 실선으로 밋밋하게 그려져 조작 가이드 시인성이 크게 저하됩니다.

---

## Defer (보류 및 향후 과제)
- **Metal 2D Dashed Stroke Vertex Builder 구현**: Metal 백엔드단에서 점선을 구현하기 위해, stroke line 길이를 4px 실선 + 3px 공백 세그먼트로 균등 분할해 다수의 소형 Rect vertices를 append하는 CPU-side vertex subdivision helper(`appendDashedStrokeVertices`) 설계 보완.

---

## 덱스 확인 포인트 (DEX_REVIEW_POINT)
1. **과도기적 Pruning 격리 분기 채택**: Metal 백엔드에서 점선 드로잉 빌더가 구현 완료될 때까지, Pruning 마운트 해제 분기를 `.layer` 백엔드 활성화 시에만 선제 켜고 `.metal`에서는 임시 끄는 하이브리드 Pruning 조건 도입 여부.
   ```swift
   // 예시: layer 백엔드만 1차 pruning 진행
   let shouldPruneChrome = renderBackend == .layer // (or .metal if dashed stroke path is ready)
   ```
2. **Overlap/Restored 컬러 갱신성**: `renderedOverlapSegmentIDs` 등 뷰모델의 state 갱신 시, `TimelineRenderPacket`의 Equatable 시그니처 변화로 `updateUIView`가 호출되어 Metal Vertex Buffer가 dynamic state color(red/purple)로 올바르게 교체되는지 유닛 테스트 감사 필수.
