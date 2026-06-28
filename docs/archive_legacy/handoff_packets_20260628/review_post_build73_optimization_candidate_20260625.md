DEX_REVIEW_READY
역할: 한결 (Architecture & State Owner)
범위: post-build73 next optimization candidate review
읽은 파일:
- [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md)
- [TimelineMetalSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift)

결론:
CADisplayLink 동기화 튜닝 및 scheduleDraw 관련 변경은 성능 퇴행이 입증되었거나 UI/UX 오작동 리스크가 크므로 **구현 금지**로 분류하고, 안전하게 메모리 할당 및 렌더 버퍼 크기만 줄이는 저위험 최적화 경로를 제안합니다.

findings:
1. **이번 배치 구현 금지 후보 (High Risk / Proven Regressions)**:
   * **CADisplayLink coalescing & scheduleDraw 변경**: 과거 generation-token 기반 동기식 즉시 draw 시도 시 CPU p95가 58.7 -> 62.0으로 되려 퇴행(regression)하여 기각됨. displayLink tick 직접 그리기 또한 playhead와 scroll-follow 간 프레임 동기화 불일치(지터) 및 UI/UX 동작 변경 리스크가 극도로 높아 구현 금지.
   * **Metal dynamic playhead vertex ring buffer**: 플레이헤드는 vertex 갯수가 극소수여서 memcpy 비용 자체가 미미함. Shader 내부의 픽셀 그리드 정렬 연산 복잡도와 SwiftUI tail overlay 소유권 스위칭 문제를 고려할 때 배보다 배꼽이 더 크므로 보류.

2. **구현 가능 저위험 성능 개선 후보 (Low Risk)**:
   * **1순위: TimelineRenderPacket vertex array `reserveCapacity` 명시 (P4)**:
     - *오너*: [TimelineRenderPacket.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineRenderPacket.swift)
     - *내용*: raw pointer 쓰기 우회 적용 전에, vertex 배열 append 시 발생하는 bounds checking 및 동적 메모리 재할당 churn을 막기 위해 visibleBlockCount 기반으로 필요한 버퍼 용량을 미리 pre-allocate. C-style pointer의 크래시 위험이 전혀 없어 안전함.
   * **2순위: Viewport-Independent Background Grid / VAD floor 버퍼 분리 (P2/P4)**:
     - *오너*: [TimelineMetalSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift)
     - *내용*: 스크롤 틱마다 무효화되는 static geometry rebuild 범위에서, 뷰포트 스크롤과 무관한 격자선(grid lines) 및 VAD floor 레이어를 별도의 static vertex buffer로 분리하여 렌더 패스에서 개별 바인딩 처리. 갱신되는 렌더 패킷 버퍼 크기 자체를 절감.
   * **3순위: InteractionDiagnosticsLogger 비동기 직렬화**:
     - *오너*: [InteractionDiagnosticsLogger.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Diagnostics/InteractionDiagnosticsLogger.swift)
     - *내용*: high-frequency UI/layout 이벤트의 main thread JSON 직렬화 연산을 background queue로 이격하여 steady-state CPU 오버헤드 감소.

defer: none

덱스 확인 포인트:
- Array pre-allocation (`reserveCapacity`) 도입을 통한 안전한 메모리 churn 차단 먼저 진행 검토.
