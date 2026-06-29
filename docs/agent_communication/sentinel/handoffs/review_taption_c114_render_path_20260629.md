DEX_REVIEW_READY
역할: 서린 (QA Skepticism)
범위: ios/Taption/UI/Release/SubtitleFrameTrackView.swift C114 Swift render path only
읽은 파일:
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [SegmentTimelineChromeStyleResolver.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift)

결론:
`SubtitleFrameTrackView.swift` 렌더 패스 상에서 조밀 자막 재생 시 발생하는 프리미티브 복제 비효율(duplication risk)을 분석하고, Canvas 납작화(Flattening) 최적화 시에도 개별 SwiftUI View 기반의 풀 크롬 테두리(Full per-block chrome)를 반드시 유지해야 하는 5대 핵심 상호작용 상태를 분류 규명하였습니다.

findings:
1. **조밀 자막 재생 시 프리미티브 복제 비효율 (Duplication Risk)**
   - 현재 `SubtitleSegmentTrackCanvasLayer` 내의 Canvas fill 드로잉 명령과 상위 ZStack 단의 개별 자막 뷰(`SegmentTimelineBlockView`), 크롬 오버레이 뷰(`SegmentTimelineChromeOverlayView`)가 각각 파편화되어 동작합니다.
   - 각 레이어마다 `SegmentTimelineChromeStyleResolver.resolve`를 중복 호출하며, 개별 자막 셀마다 테두리(stroke)와 채우기(fill)용 SwiftUI 뷰 드로잉 프리미티브가 따로 생성되어 화면 내 자막 수(visible density = 96) 대비 3배수 가량의 무거운 렌더 프리미티브(`static primitive max 288`)가 복제/누적되는 연산 부하를 겪고 있습니다.

2. **Full Chrome을 필수 보존해야 하는 5대 핵심 상호작용 상태 (Interaction-Critical States)**
   프리미티브 압축을 위해 비활성(inactive) 자막 배경을 단일 Canvas 레이어로 납작하게 병합하더라도, 사용자의 조작 피드백 및 터치 제스처 정밀도를 수호하기 위해 아래 5대 상태는 **SwiftUI View 기반의 개별 크롬 오버레이**를 필히 유지해야 합니다:
   - **`overlapping`**: 자막 겹침 발생 시 적색 경고 테두리(`Color.red`) 실시간 렌더 피드백.
   - **`boundaryDragAdjusted`**: resize 드래그 조작 중 분홍색 점선 테두리(`StrokeStyle(lineWidth: 2.3, dash: [4, 3])`) 실시간 연동.
   - **`mergePreview`**: 자막 병합 드래그 시 후보 영역 반투명 fill 및 border 피드백.
   - **`active` 및 `selected` / `editing`**: 플레이헤드 매칭 및 선택 자막에 적용되는 액센트 테두리 하이라이트.

defer: (none)
덱스 확인 포인트:
- 비활성(inactive) 상태의 정적 자막들은 개별 SwiftUI 뷰 구조를 완전히 쳐내고 `SubtitleSegmentTrackCanvasLayer` 단일 렌더 레이어로 완전히 병합(flattening) 처리하되, 상기 5대 활성/조작 상태 자막에 대해서만 Scoped SwiftUI View Chrome Overlay를 동적으로 얹는 **하이브리드 렌더 패스** 설계를 C114 최적화의 핵심 아키텍처 방향으로 제안합니다.
- **업데이트 파일**: [review_taption_c114_render_path_20260629.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_c114_render_path_20260629.md) (인덱스 반영 완료)
