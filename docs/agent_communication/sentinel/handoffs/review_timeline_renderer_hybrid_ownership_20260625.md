DEX_REVIEW_READY
역할: 한결
범위: subtitle timeline renderer ownership
읽은 파일: [TimelineRenderSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineRenderSurfaceView.swift), [TimelineLayerSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineLayerSurfaceView.swift)

결론:
Metal 백엔드를 고비용 연산(Waveform/Ruler/Minimap)에 한정하고, 자막 블록(Segment Fill/Border/Playhead/Guide) 영역을 2D CoreGraphics/CAShapeLayer 또는 SwiftUI Canvas로 분리하는 하이브리드 아키텍처는 렌더링 홉의 이중화를 초래합니다. 두 렌더 엔진 간의 **(1) 그리기 프레임 비동기화로 인한 플레이헤드-파형 번짐(Desync)**, **(2) 좌표계 부동소수점 오차로 인한 서브픽셀 에지 어긋남(Drift)**, **(3) 제스처 레이어 오버랩 히트 테스팅 분기 복잡화** 등 매우 높은 구조적 리스크가 잠재되어 있으므로, 렌더 틱의 완전 동기화 설계가 전제되어야만 안정적인 적용이 가능합니다.

findings:
1. **제안된 하이브리드 설계의 타당성**:
   - 자막 세그먼트나 스냅 가이드라인 등은 동적 변경이 잦지만 단순 기하구조(정적 사각형, 선)이므로, Metal의 파이프라인 컴파일 및 버퍼 리얼록 오버헤드 대신 CAShapeLayer/Canvas를 활용하는 것이 UI 픽셀 정렬(Retina Alignment)에 이점이 있습니다.
2. **구조 리스크 (Structural Risks)**:
   - **이종 렌더러 프레임 비동기화 (Desync)**: Metal(MTKView/CAMetalLayer)과 UIKit/SwiftUI Canvas는 런루프 상의 렌더링 완료 및 화면 표시(Presentation) 프레임 위상차가 발생합니다. 타임라인 고속 재생 또는 제스처 스크롤 시, 배경의 파형(Metal)과 전경의 플레이헤드 바/자막 블록(Canvas)이 1~2프레임 어긋나 플레이헤드가 제자리에서 떨리는 visual stutter 현상이 유발될 수 있습니다.
   - **좌표계 스케일 정밀도 불일치 (Coordinate Drift)**: Metal의 NDC 좌표 변환 구조와 CoreGraphics/SwiftUI Canvas의 포인트 기반 연산에서 Retina Scale 배율(2.0x, 3.0x) 클램핑 소수점 처리가 미세하게 다를 경우, 특정 줌 레벨에서 자막 세그먼트 경계가 룰러 눈금선과 1px 가량 어긋나는 visual drift가 발생할 수 있습니다.
   - **제스처 오버레이 충돌 (Hit Testing Contention)**: 터치 입력을 처리하는 Overlay View가 Metal 레이어와 SwiftUI Canvas 사이에 위치할 때, 터치 제스처의 타겟 좌표 감지 및 터치 양보(Passthrough) 파이프라인의 복잡도가 극도로 증가합니다.

defer:
- **구조적 보강안**: 하이브리드 소유권을 도입하더라도, 두 레이어는 동일한 `CADisplayLink` 프레임 틱 또는 트랜잭션(`CATransaction.begin() / commit()`) 범위 내에 묶여 동기 업데이트되도록 `RenderClock`을 단일화해야만 동기화 리스크를 방지할 수 있습니다.

덱스 확인 포인트 (Must-run/QA 검증 누락 4개):
1. **Dynamic Scroll Playhead-Waveform Parity Test**: 고속 재생/스크롤 시 플레이헤드 라인(2D Canvas)과 파형 눈금(Metal) 간의 수평 오차가 1pt 이상 벌어져 지터가 생기지 않는지 비디오 프레임 갭 분석.
2. **Sub-pixel Edge Stitching Precision Test**: 최대 줌인/줌아웃 극단 상황에서 2D 자막 블록의 좌우 에지가 Metal 룰러의 정확한 눈금 픽셀 경계선 위에 빈틈없이 정렬되는지 서브픽셀 정밀도 체크.
3. **Double-layer Touch Event Routing Test**: 중첩된 하이브리드 영역에서 자막 경계 드래그 제스처와 타임라인 스크롤 스와이프 제스처 간 Passthrough 및 Cancel 라우팅 정상 동작 확인.
4. **State Rollback Out-of-Sync Test**: 에디터 Undo/Redo 실행 시 2D Canvas 영역(자막 블록)의 상태 변화 타이밍과 Metal 영역(배경 리사이즈 등)의 프레임 업데이트 타이밍 불일치로 인한 순간 렌더링 불일치 유무 검증.
