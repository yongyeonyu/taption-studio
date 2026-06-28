DEX_REVIEW_READY
역할: 서린
범위: implementation_plan.md 및 optimize.md 내 trace/log 기획 (event 이름/owner/검증 게이트 누락 위험)
읽은 파일: [implementation_plan.md](file:///Users/u_mo_c/Documents/taption/implementation_plan.md), [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md)
결론: ADOPT

findings:
- **1. Metal 최적화 trace/log 계획**:
  - **이벤트 이름**:
    - `timeline_metal_drawable_skip` (Owner: `TimelineMetalSurfaceView.Coordinator`) - 불필요한 draw 호출 시 drawable 획득을 스킵한 프레임 횟수 추적.
    - `timeline_metal_pipeline_rebuilt` (Owner: `TimelineMetalSurfaceView.Coordinator`) - Vertex buffer의 capacity 초과 혹은 static geometry signature 불일치로 인한 pipeline state 재구축 횟수 추적.
  - **검증 게이트 누락 위험**:
    - background/foreground 전환 및 unmount 시점에 command buffer commit 중 락이 걸리거나, main thread block으로 120Hz 디스플레이의 프레임 드랍을 초래할 수 있는데, queue flush 검증이 누락되면 실기기 재생 시 미세한 틱 지터(micro-hitch)를 인지하지 못하고 배포될 위험이 있음.

- **2. UI tracking trace/log 계획**:
  - **이벤트 이름**:
    - `input_trackpad_control_layout` (Owner: `TimelineTrackpadView` / `SubtitleFrameTrackView`) - 뷰포트 종횡비, control column의 width/height/inset 레이아웃 변동 추적.
    - `input_subtitle_boundary_handle` (Owner: `SubtitleFrameTrackGestureManager`) - 드래그 시작(`begin`), 업데이트(`update`), 종료(`release`), 취소(`reset`) 단계의 edge offset 및 magnetic snapping 적용 여부 추적.
  - **검증 게이트 누락 위험**:
    - 줌 비율이 급격하게 바뀌거나 다중 터치 제스처 시 스크롤 인터랙션 락(Interaction Locking)이 비동기적으로 해제되지 않아, input overlay와 timeline canvas 간의 event routing이 끊기는 현상을 검증하지 못하고 pass할 위험이 큼.

- **3. keyboard hide root-cause trace/log 계획**:
  - **이벤트 이름**:
    - `input_text_navigation_lifecycle` (Owner: `EditorTextInputNavigationController`) - Text input registration, focus reacquisition timer 시작/만료/취소 여부, explicit hide request 생명주기 추적.
    - `input_editor_trace` (Owner: `EditorCanvasView` / `KeyboardNavigationOverlayPolicy`) - `finalizeKeyboardDismissIfNeeded` 진입 원인, decision reason (`policy_preserve` vs `policy_dismiss` 등) 및 `keyboard_height` 변화 추적.
  - **검증 게이트 누락 위험**:
    - 키보드가 사라지는 도중에 UI 갱신이 겹쳐서 `willHide` -> `didHide` 흐름에 timer가 re-register되는 race condition을 trace log 없이 추적하려면 재현 불가능한 간헐적 키보드 락 결함을 놓칠 위험이 큼.

- **4. 앱 동작 계획 & 동시 적용 가능 항목 표시 (Concurrent Action Matrix)**:
  - `timeline_metal_drawable_skip` 로깅과 `input_subtitle_boundary_handle` 제스처 트랙은 런타임 MainActor 및 background queue 영역에서 비간섭적으로 동작하므로 **동시 적용 가능**함.
  - 반면, `input_text_navigation_lifecycle`와 `input_editor_trace`는 키보드 focus transition 및 SwiftUI view state 리빌드 주기에 강한 락을 공유하므로, 제스처 스레드 튜닝과 병렬로 섞지 말고 순차적(Serial) 검증 게이트를 타야 함.

defer:
- 없음 (계획 및 설계 기획 분석 테스크이므로 구현 지연이나 연기 불필요)

덱스 확인 포인트:
- 위 제안한 6가지 핵심 이벤트 이름과 소유자(Owner) 매핑, 그리고 동시 적용 매트릭스를 `implementation_plan.md` 및 `optimize.md` 내에 기입하여 다음 성능 최적화 구현 시 로깅 정합성의 기준으로 삼을 것을 권장합니다.
