DEX_REVIEW_READY
역할: 한결
범위: latest iPad anomaly plan
읽은 파일:
- [EditorCanvasView+Actions.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Actions.swift)
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
- [KeyboardNavigationOverlayPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift)
- [20260621-222808-ipad-latest-anomaly-plan-input.jsonl](file:///Users/u_mo_c/Documents/taption/ios/Reports/Automation/20260621-222808-ipad-latest-anomaly-plan-input.jsonl)
- [20260621-222808-ipad-latest-anomaly-plan-latest.jsonl](file:///Users/u_mo_c/Documents/taption/ios/Reports/Automation/20260621-222808-ipad-latest-anomaly-plan-latest.jsonl)

결론:
- 최신 iPad 실기기 자동화 로그(`20260621-222808-*`)를 정밀 분석하여 1) 에디터 텍스트 포커스 불일치(Scrub Mismatch), 2) 예기치 않은 키보드 숨김(Keyboard Hide Anomaly), 3) 팝업 레이아웃 이벤트 미발생 원인을 규명함.
- 스크러빙이 무음 구간(Gap) 위에서 멈출 때 텍스트 포커스 갱신을 건너뛰는 기존 `skipped_no_editable_target` 가드 조건이 mismatch 잔존의 핵심 원인이며, 일반 자막으로 스크럽이 끝나는 시점의 `ended mismatch`는 비동기 상태 갱신 전이의 미세한 1프레임 레이턴시임을 증명함.
- 의도치 않게 수신된 `will_hide` 신호 시점에 키보드 보존 상태가 꺼져 있어 `policy_finalize`가 동작하여 편집이 종료된 흐름을 파악하였고, 이에 대한 가드 강화 및 팝업 재검증 방안을 수립함.

findings:

### 1. 에디터 텍스트 포커스 불일치 (Scrub Mismatch)
- **현상 및 원인 분석**:
  - `action == 'timeline_scrub'` 총 591개 프레임 중 39개의 mismatch(selected ID != editing ID)가 발생했으며, 드래그 종료 시점(`ended` phase)에 3개의 mismatch가 관찰됨.
  - **무음 구간(Gap) 타겟**: 플레이헤드가 무음 구간(Gap) 위로 스크럽되어 멈출 때, `synchronizeTimelineEditingTargetAfterPlayheadScrub` 내부에서 `!targetSegment.isGap` 조건 가드에 걸려 `skipped_no_editable_target` 페이즈를 타며 리턴됨. 이로 인해 에디터의 Target ID는 갱신되지 않고 이전 자막 ID를 그대로 가리켜 mismatch 상태로 잔존하게 됨.
  - **일반 자막 타겟**: `ended` 시점에 찍히는 3개의 mismatch는 Jitter나 버그가 아님. 제스처 종료 이벤트가 먼저 기록되는 순간(`phase: ended`)과 비동기식 포커스 갱신(`applied_text_transfer` -> `focus_acquired`) 완료 시점 간의 미세한 레이턴시(비동기 큐 실행 지연) 때문에 발생한 정상적인 상태 천이 과정의 한 프레임임이 확인됨. 직후 프레임에서 ID가 정상 일치함.

### 2. 예기치 않은 키보드 숨김 (Keyboard Hide Anomaly)
- **현상 및 원인 분석**:
  - `13:26:17.583Z` 시점에 사용자가 완료를 누르거나 탭 취소를 하지 않았음에도 iOS 시스템으로부터 `keyboardWillHideNotification`(`will_hide`) 알림이 수신됨.
  - 이 시점에 `keyboard_retention_active` 및 `keyboard_has_active_registration`이 모두 `False` 상태였기 때문에, `KeyboardNavigationOverlayPolicy.shouldFinalizeEditingOnSoftwareKeyboardDidHide(...)` 정책 판단에서 `shouldFinalize`가 `True`가 되어 `did_hide_finalize_editing`을 트리거하여 편집이 강제 종료됨.
  - 이는 비디오 플레이헤드 변화나 뷰 계층 동적 리프레시 시 UIKit 포커스가 순간 상실되면서 시스템 키보드가 내려가려는 Jitter가 주요 원인임.

### 3. 팝업 레이아웃 이벤트 미발생 (Popup Layout Events 0)
- **현상 및 원인 분석**:
  - 덮어쓰기/병합 팝업을 최상위 ZStack overlay로 승격시키는 개선 패치가 적용되었으나, 최신 로그 내 팝업 렌더링 또는 외부 탭 이벤트 관련 로그가 `0`으로 기록됨.
  - 즉, 패치 이후 이 시나리오에 대한 실기기 재현 검증(reproved)이 수행되지 않은 상태임.

제안하는 최소 패치 솔기 (Proposed Patch Seams):

1. **Scrub Mismatch (Gap Target) 해결 방안**:
   - `synchronizeTimelineEditingTargetAfterPlayheadScrub` 에서 타겟 세그먼트가 Gap일 경우, 무조건 스킵하지 않고 에디터의 Target ID를 안전하게 `nil`로 갱신하여 mismatch를 해소하고, 텍스트 입력을 내리되 timeline surface 편집 모드는 유지하도록 처리.
   ```swift
   guard !targetSegment.isGap else {
       editorMode = editorMode
           .updatingSelectedSubtitleID(targetID)
           .updatingEditingTarget(nil, focusState: .none) // target ID mismatch 해소
       // ... 기존 로깅 및 resignFirstResponder
       return
   }
   ```

2. **Keyboard Hide Anomaly 해결 방안**:
   - 사용자가 명시적으로 닫지 않은 경우(`hasPendingExplicitKeyboardHide == false`)이고 활성화된 에디터 타겟이 있는 상태에서 유입된 시스템 키보드 숨김 알림은 에디터를 즉시 종료하지 않고, 포커스 복구를 위한 1.0초의 보존 유예 세션을 더 연장하도록 가드 조건 강화.

3. **Popup Layout Re-verification 방안**:
   - 자막 세그먼트를 겹치게 드래그하여 덮어쓰기/병합 제안 팝업을 띄운 뒤, 외부 영역(outside-tap)을 클릭해 취소하는 수동 시나리오를 1회 실행하여 로그 상 `phase: popups_dismissed`가 확인되도록 조치.

DEX 확인 포인트:
- 팝업 overlay 승격 후 실제 outside-tap 동작이 정상 수신되는지 수동 재확인 및 로그 생성 확인.
- 무음 구간으로 스크럽이 끝났을 때 에디터의 visual selection을 유지하면서 키보드를 resign하는 방향이 맞는지 확인.
