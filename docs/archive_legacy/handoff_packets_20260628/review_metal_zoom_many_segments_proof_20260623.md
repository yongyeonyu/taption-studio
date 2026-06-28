DEX_REVIEW_READY
역할: 서린
범위: Metal zoom in/out many-segments simulator proof
읽은 파일: [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md), [test_result.md](file:///Users/u_mo_c/Documents/taption/docs/quality_validation/test_result.md)
결론: ADOPT (채택 권고)

findings:
- **zoom in/out과타 제스처 반복 proof와의 구분점**:
  1. **자막 노드 마운트 Churn (Content Visibility Transition)**: 줌 배율(`contentWidth`)에 따라 자막의 가로폭(`blockDisplayWidth`)이 실시간 변동하면서, 내부 텍스트 표시 여부(`shouldRenderTimelineText`)가 매 프레임 재평가됩니다. 이로 인해 SwiftUI 레이아웃 노드의 동적 Mount/Unmount와 무효화(Layout Churn)가 집중적으로 발생합니다.
  2. **비선형 버텍스 재배치 연산**: 모든 자막의 가로 축 시점/종점 버텍스 좌표가 매 프레임 줌 배율에 맞춰 재계산되어 업로드되므로, 단순 스크롤보다 GPU 버퍼 갱신 오버헤드가 기하급수적으로 증가합니다.
- **너무 강하거나 약한 Assertion의 위험 분석**:
  * **너무 강한 Assertion (Over-assertion)**:
    - 특정 줌 상태에서의 자막 너비 값(CGFloat)을 정확히 상수값으로 지정해 Assert하면 기기 크기별 뷰포트 비율 오차에 의해 Flaky Test가 유발됩니다.
    - 줌 초기 렌더링 웜업 시 발생하는 미세한 1프레임 드롭조차 전면 차단하도록 설정하면 컴파일 지연 등으로 빌드가 빈번히 무너집니다.
  * **너무 약한 Assertion (Under-assertion)**:
    - 단순 "줌 제스처 후 크래시 없음"만 검증하면, 줌인되어 자막이 충분히 넓어졌음에도 텍스트 레이아웃이 갱신되지 않고 축소 모드(simplified/blank)로 굳어 있는 동기화 정지 오류(Freeze Viewport)를 탐지할 수 없습니다.
    - 줌아웃되어 극소화된 수많은 자막 블록들이 화면에 노출될 때, 불필요한 접근성 노드가 정리되지 않아 보조 기술(VoiceOver) 메모리 적체를 유발하는 버그를 놓칩니다.
- **시뮬레이터 검증의 False-Confidence (거짓 확신) 및 실기기 대체 불가 기준**:
  - 가상의 핀치 줌 API는 완벽한 등속 대칭 궤적을 그리므로, 실제 실기기에서 양 손가락 터치 압력 편차 및 비대칭 스케일링 하에 발생하는 고주파 120Hz 디스플레이 프레임 드롭(hitch)을 가려버립니다. 따라서 `docs/quality_validation/test_result.md`에 `[Simulator Zoom Many-Segments: PASS]`가 있더라도, `[Real iPad 120Hz Pinch Zoom Hitch/Visual Parity Proof]` 항목은 수동 독립 게이트로 격리 유지되어야 합니다.

defer:
- **Assertion 설계 및 확인 포인트 제안**:
  1. **Content Render Visibility Bounds Assert**: 줌 배율 최대화/최소화 상태에서 `TimelineSubtitleSegmentTextContentView`의 실제 마운트 개수 변화량이 임계 범위 내에(예: 최소 줌 시 마운트 수 < 5, 최대 줌 시 마운트 수 > 20) 들어왔는지 비율로 검증합니다.
  2. **Scalability Factor Bounds Assert**: 줌 변경에 따른 `renderPacket.viewportWidth` 와 `contentWidth` 간의 스케일 팩터가 비정상적인 범위(음수 혹은 비정상적 비대칭 값)로 튀지 않았는지 수학적 Bounds로 가드를 칩니다.
  3. **Instruments allocations (Zero Leak) UUID 기재**: 실기기 20회 연속 핀치 줌 완료 후 GPU 버텍스 메모리 Leaks가 없음을 확인하는 검증 필드를 필수 유지할 것을 제안합니다.

덱스 확인 포인트:
- 줌인/줌아웃 시 `usesAggressivePhoneSegmentSimplification` 정책 분기가 13인치 태블릿 뷰포트 환경에서 불필요하게 가동되어 렌더 리소스를 낭비하지 않는지 watchdog snapshot으로 대조해야 합니다.
