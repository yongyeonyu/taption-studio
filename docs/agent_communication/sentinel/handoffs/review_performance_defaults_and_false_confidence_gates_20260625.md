DEX_REVIEW_READY
역할: 서린
범위: implementation_plan.md optimize.md TimelineRenderPerformanceTuning defaults
읽은 파일:
- [TimelineRenderPerformanceTuning.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Utilities/TimelineRenderPerformanceTuning.swift)
- [implementation_plan.md](file:///Users/u_mo_c/Documents/taption/implementation_plan.md)
- [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md)

결론:
현재 실제 코드의 성능 튜닝 기본값(`TimelineRenderPerformanceTuning.swift`)과 프로젝트 설계 문서(`implementation_plan.md`, `optimize.md`)의 핵심 전제(Non-Negotiables) 사이에 **중대한 설정 괴리(Discrepancy)가 존재**함을 확인하였습니다. 또한 성능 패치 검증 과정에서 오판(False-Confidence)을 유발할 수 있는 5가지의 위험 게이트(Gate)를 도출하였습니다.

findings:
1. **코드 기본값과 설계 문서 간의 어긋남 (Discrepancies)**
   - **`AISS_TIMELINE_UIKIT_INPUT_OVERLAY` (UIKit 입력 오버레이)**:
     - **코드 기본값**: `true` (`defaultUsesUIKitTimelineInputOverlay = true`)
     - **문서 전제**: `0` (`false`)
   - **`AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME` (Metal 자막 경계 핸들 크롬)**:
     - **코드 기본값**: `true` (`defaultUsesMetalBoundaryHandleChrome = true`)
     - **문서 전제**: `0` (`false`)
   - **설명**: `optimize.md`는 iPad 실기기 로그 분석 결과를 토대로 UIKit input overlay와 Metal boundary chrome을 적용할 시 `ui_touch_cancelled` 이벤트가 빈발하여 드래그/롱프레스 동작이 끊기는 회귀가 보고됨에 따라, 해당 기능을 **비활성화(SwiftUI overlay를 활용하는 01.00.16 릴리즈 경로로 유지)**하는 것을 Non-Negotiable(타협 불가)로 규정했습니다. 그러나 코드 기본값은 두 항목 모두 여전히 `true`로 켜져 있어 런타임 동작 시 오작동 위험을 초래하고 있습니다.

2. **성능 검증 시 False-Confidence (거짓 신뢰) 유발 위험 게이트 5가지**
   - **Gate 1: 테스트 구성과 실배포 설정의 불일치 (Test Env Mismatch)**
     - *위험*: 자동화 단위 테스트가 명시적인 환경 변수로 실행되거나 코드 기본값(`true` 상태)으로 돌 때, 문서상의 전제인 `UIKIT_INPUT_OVERLAY = false` 조건에서의 테스트가 이루어지지 않아 릴리즈 버전의 오동작을 감지하지 못하고 Pass되는 위험이 있습니다.
   - **Gate 2: 시뮬레이터 마우스와 실기기 멀티터치 제스처의 차이 (Simulator vs Physical Touch)**
     - *위험*: macOS 시뮬레이터 환경의 단순 마우스 드래그 기반 UI Smoke test가 아무리 완벽히 성공하더라도, 실제 iPad 기기에서 발생하는 터치 압력 및 터치 캔슬(`ui_touch_cancelled`) 회귀는 정상 검출되지 않아 런타임 제스처 락업을 놓치게 됩니다.
   - **Gate 3: 하이브리드 ZStack 제스처 독점 힛테스트 누락 (ZStack Interception Blindspot)**
     - *위험*: UIKit 오버레이와 SwiftUI 뷰 레이어가 ZStack 상에서 겹칠 때, 정적 탭/드래그 테스트만으로 Pass 판정을 내리면 줌/팬 스크롤과 경계 드래그가 결합된 복합 스크롤 제스처 상황에서의 Responder Chain 이탈로 인한 터치 먹통 회귀를 걸러낼 수 없습니다.
   - **Gate 4: 리소스 웜업/셰이더 캐시 무효화 히치 미감지 (Shader Compiler Cold Start Hitch)**
     - *위험*: 20-repetition 반복 드래그 및 재생 테스트에서는 이미 셰이더 및 버퍼 메모리가 웜업(Warm-up)되어 프레임 드랍이 `0`으로 표시됩니다. 하지만 기기 회전, 첫 렌더링 패킷 빌드, 백그라운드에서 포그라운드 전환 시(Lifecycle transition) 발생하는 최초 1회성 UI Hitch는 반복 테스트 평균 지표에 묻혀 감지되지 않는 맹점이 있습니다.
   - **Gate 5: 데이터 일계성 및 오토세이브 타이밍 불정합 (Deferred Model Sync Desync)**
     - *위험*: `usesRenderOnlySubtitleDragPreview` 활성화 시 렌더링 부하를 낮추기 위해 드래그 중에는 메모리 그리기 패스만 돌리고 ViewModel 상태 갱신을 미룹니다. 이 도중 드래그 취소나 강제 오토세이브 발생 시, 데이터 동기화가 깨지거나 Undo 히스토리가 오염되는 런타임 오작동을 단순 FPS 성능 게이트로 검증해낼 수 없습니다.

defer: none

덱스 확인 포인트:
- `TimelineRenderPerformanceTuning.swift` 내부의 `defaultUsesUIKitTimelineInputOverlay`와 `defaultUsesMetalBoundaryHandleChrome` 값을 `optimize.md` Non-Negotiables 전제에 맞춰 `false`로 수정 반영할 것인지 덱스의 최종 판단이 필요합니다.
