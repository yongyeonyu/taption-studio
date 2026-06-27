DEX_REVIEW_READY
역할: 한결 (Architecture & State Owner)
범위: Build 73 blur VAD snap aggressive performance
읽은 파일:
- [SubtitleBoundarySnapFeedback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleBoundarySnapFeedback.swift)
- [SubtitleBoundarySnapping.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleBoundarySnapping.swift)
- [design_yellow_circled_timeline_chrome_blur_regression_20260625.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/design_yellow_circled_timeline_chrome_blur_regression_20260625.md)

결론:
Build 73 선명도 개선, VAD 스냅 차단 및 공격적 성능 향상을 위한 진단 결과와 저위험/고위험 개선안 및 검증 포인트를 제시합니다.

findings:
1. **자막 세그먼트 흐림 현상 (MTKView layer.contentsScale)**
   * **오너 경로**: [TimelineMetalSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift)
   * **원인**: `autoResizeDrawable = false` 상태에서 drawableSize만 계산하고, MTKView의 `contentScaleFactor` 또는 CAMetalLayer의 `contentsScale` 동기화가 누락되어 OS Compositor에 의해 이중 스케일링(Retina 화면 축소 후 다시 업스케일)이 발생하면서 텍스트 및 테두리 선이 번짐.
   * **조치/위험**: `makeUIView`/`updateUIView` 시 `view.contentScaleFactor = scale` 강제 지정 (위험도: 극소).
   * **검토/레슨**: 1.5pt 이하의 얇은 선 그리기 시 `pixelAlignedRect`를 오프셋 헬퍼로 분리하여 스크롤 틱에 따른 물리 픽셀 흔들림 방지.

2. **singleEdgeMove 이동 중 VAD/speech range snap 차단**
   * **오너 경로**: [SubtitleBoundarySnapFeedback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleBoundarySnapFeedback.swift)
   * **원인/해결**: `resolve` 메서드 내부의 `candidates` 생성 시, `behavior == .singleEdgeMove` 일 때 `speechRanges` 매개변수에 빈 배열 `[]`을 조건부로 넘겨 VAD 스냅 후보지 생성을 원천 배제.
   * **위험도**: 극소. 단독 드래그 이동과 자막 범위 paired 드래그의 분기가 완벽히 격리되어 회귀 리스크 없음.

3. **1시간 내 적용 가능한 공격적 성능 개선 후보**
   * **후보 A: SwiftUI 세그먼트 블록 ID 스위칭 제거**
     - *오너*: [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
     - *내용*: `.id("\(segmentID)-body-\(preservesKeyboardOnTouch ? "editing" : "normal")")` 구조를 고정 ID로 단순화하여 모드 변경 시 세그먼트 뷰 전체가 파괴/재생성되는 렌더링 스태프를 방지.
     - *위험/검증*: 중. 포커스 상태 전파 및 키보드 dismiss 정책 오동작 위험. 에디터 텍스트 포커스 유지 검증 필수.
   * **후보 B: Static Vertex Append Buffer pointer 최적화 (withUnsafeMutableBufferPointer)**
     - *오너*: [TimelineRenderPacket.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineRenderPacket.swift)
     - *내용*: Swift Array `append` 시의 bounds checking과 메모리 재할당 오버헤드를 C-style raw pointer offset 쓰기로 우회.
     - *위험/검증*: 중-고. bounds 초과 시 앱 크래시 유발. primitive cache 갯수와 고정 버퍼 크기 일치성 단일 검사 필수.

defer: none

덱스 확인 포인트:
- MTKView `contentScaleFactor` 할당 시 Window 연결 예외 처리 (`UIScreen.main.scale` fallback).
- singleEdgeMove 스냅 차단을 위한 `behavior == .singleEdgeMove ? [] : speechRanges` 코드 삽입 지점 검증.
