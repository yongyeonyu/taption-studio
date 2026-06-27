DEX_REVIEW_READY
역할: 한결
범위: edit-mode boundary drag keyboard churn plan
읽은 파일:
- ios/Taption/UX/Release/EditorTextInputNavigationController.swift
결론:
- 맞닿아 있는 자막 경계를 드래그하여 분리할 때 데이터 소스 자막 목록이 실시간으로 갱신되면서, selectedSubtitleID의 일시적 이탈로 인해 text view unregister가 발생하고 keyboard retention이 무너져 키보드가 닫혔다 열렸다 깜빡이며 인터랙션이 극도로 느려지는 현상의 **근본 원인(likely root cause)**을 분석함.
- 이를 예방하고 normal mode와 동등성을 달성하기 위한 구체적인 **로깅 증거(log evidence)**, **최소 패치 지점(smallest patch seam)** 및 **집중 검증 방안(checks)**을 포함하는 concise plan을 수립함.
findings:
1. **근본 원인 (Likely Root Cause)**:
   - 인접 자막 분리 시 자막 배열 데이터가 갱신되고, 두 자막 사이에 gap segment가 새로 삽입되거나 segment frame 구조가 재정렬됨.
   - 이로 인해 드래그 중인 active segment의 ID와 SwiftUI 데이터 바인딩 상의 포커스 ID 간에 일시적인 불일치가 발생하고, `EditorTextInputNavigationController`의 `unregister` 함수가 호출됨.
   - unregister 호출 시 `isBoundaryDragActive` 상태임에도 불구하고 `shouldPreserveKeyboard` 가드가 충족되지 않아 `text_view_unregistered_cleared` 분기를 타고 키보드가 강제 릴리즈(dismiss)됨.
   - 드래그 드라이버가 곧바로 UI 포커스를 복원하면서 다시 becomeFirstResponder를 요청하여 키보드가 팝업됨으로써 가상 키보드 징검다리 Churn이 발생하고, UIKit 레이아웃 비용 때문에 인터랙션이 매우 둔화됨.
2. **로깅 증거 (Log Evidence to Look For)**:
   - `input_text_navigation_lifecycle` 이벤트: `phase = text_view_unregistered_cleared` 로그의 다량 검출.
   - `input_editor_trace` 이벤트: `action = keyboard_hide` 에서 `keyboard_height = 0` 으로 일시 낙하 후 즉시 복구되는 V자형 키보드 높이 추적.
   - `action = text_focus` 이벤트: `phase = same_segment_guard_failed` 또는 `blur_dropped_to_normal` 검출.
3. **최소 패치 지점 (Smallest Patch Seam)**:
   - **EditorTextInputNavigationController.swift** (`unregister` 및 `unregisterDismantledTextView`):
     - `isBoundaryDragActive` 가 `true` 인 경우, 전달받은 `segmentID`가 무엇이든 unregister 시에 text active registration을 날리지 않고 무조건 `activateKeyboardRetention()`을 수행하여 키보드 활성 포커스를 lock하도록 안전 분기 추가.
   - **SubtitleFrameTrackGestureManager.swift**:
     - 드래그 동작 중에 gap segment가 생성되거나 데이터가 재배치되더라도, 제스처가 최종 종료(onEnded)되기 전까지는 `selectedSubtitleID` 및 focus token을 드래그 개시 시점의 ID로 단단히 묶어두는 selection lock 처리.
4. **집중 검증 방안 (Checks)**:
   - *Simulator*: 두 자막 경계를 떼어내 gap을 생성하는 드래그 제스처 시뮬레이션 중 `isKeyboardRetentionActive` 및 `keyboard_height`가 절대 변경되지 않고 유지되는지 확인하는 단위 테스트.
   - *Device*: iPad landscape 환경에서 인접 자막 드래그 분리 시 하단 가상 키보드 프레임의 떨림이나 깜빡임이 없고, 드래그 프레임 렌더링이 부드러운지(60 FPS) 수동 검증.
defer:
- review-only QA 규칙에 따라 코드 수정 변경은 생략하고 계획 문서만 handoff로 전달함.
덱스 확인 포인트:
- unregister 시점에서 `isBoundaryDragActive` 가드로 키보드를 강제 보존할 때, 드래그가 정상 종료된 뒤 최종 explicit hide 시점에 retention이 안전하게 클리어되는지 덱스에서 메모리 릭 및 타임아웃 2차 검토 필요.
