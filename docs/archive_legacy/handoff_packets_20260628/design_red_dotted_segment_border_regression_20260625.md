DEX_REVIEW_READY
역할: 한결
범위: red dotted segment border regression; records/code search only
읽은 파일:
- [TimelineSubtitleSegmentVisuals.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineSubtitleSegmentVisuals.swift)
- [SegmentTimelineBlockView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineBlockView.swift)
- [SegmentTimelineChromeStyleResolver.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift)
- [TimelineRenderPacket.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineRenderPacket.swift)
- [SubtitleBoundarySnapFeedback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleBoundarySnapFeedback.swift)

결론:
자막 블록의 빨간 점선 테두리가 예전보다 성기고 번져 보이는 회귀의 직접적인 원인은 최근 커밋 `9d61dbbb` ("Prepare 01.00.16 Metal timeline release")에서 [TimelineSubtitleSegmentVisuals.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineSubtitleSegmentVisuals.swift)의 테두리 스트로크 스타일을 기존 `dash: [4, 3]`(사각형 대시)에서 `dash: [1, 5]` 및 `.round` 캡/조인 형태로 수정한 것에 있습니다.

findings:
1. **비주얼 왜곡의 원인 분석**
   - **성김 현상**: `dash: [1, 5]`로 변경되면서 점선 간격(Gap)이 3pt에서 5pt로 넓어지고 도트의 물리적 길이(Dash)가 4pt에서 1pt로 현저히 좁아졌습니다. 이로 인해 도트 분포 밀도가 눈에 띄게 떨어졌습니다.
   - **번짐/블러 현상**: 1pt의 매우 좁은 두께에 `lineCap: .round`와 `lineJoin: .round`가 적용되면서, 정수 픽셀 정렬(pixel-alignment)이 부재한 Retina Grid 상에서 안티앨리어싱(Anti-Aliasing) 스미어 현상이 극대화되었습니다. 이로 인해 경계선이 칼같이 떨어지지 않고 흐릿하게 보입니다.

2. **렌더러 간 일관성(Parity) 파괴 확인**
   - **SwiftUI 레거시 및 오버레이**:
     - `SegmentTimelineBlockView.swift:L399` 및 `SegmentTimelineChromeStyleResolver.swift:L140`은 여전히 `dash: [4, 3]` 스타일을 사용 중입니다.
   - **Metal 렌더러 프라이머리**:
     - `TimelineRenderPacket.swift:L342-343`의 `dashedBorderRectPrimitives` 역시 여전히 `dashLength: 4`, `gapLength: 3`을 기반으로 개별 솔리드 사각형 프리미티브를 조각내어 렌더링하고 있습니다.
   - **결과**: `TimelineSubtitleSegmentVisuals.swift`만 1pt 원형 도트(`dash: [1, 5]`)로 수정되면서 타임라인 컴포넌트 간 비주얼 정합성이 깨져 불일치가 발생하고 있습니다.

3. **의심 커밋 이력 파악**
   - 최근 커밋 `9d61dbbbb70b65755aa40b55fe4ced65bd688bc5` (2026-06-25)에서 변경이 이루어졌으며, 해당 변경을 이전의 안정적인 사각형 점선 명세로 롤백해야 합니다.

defer: none

덱스 확인 포인트:
1. `TimelineSubtitleSegmentVisuals.swift` 내의 둥근 점선 스타일(`dash: [1, 5]`, `.round`)을 `SegmentTimelineChromeStyleResolver.swift` 및 Metal의 `TimelineRenderPacket.swift` 명세와 맞추어 기존의 선명한 사각형 점선 명세(`dash: [4, 3]`, lineCap/lineJoin 명시 없음)로 롤백하거나 복원하는 조치를 권장합니다.
