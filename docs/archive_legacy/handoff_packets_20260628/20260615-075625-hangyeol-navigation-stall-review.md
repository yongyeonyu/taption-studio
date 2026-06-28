DEX_REVIEW_READY
역할: 한결
범위: subtitle editor vertical navigation stall
읽은 파일:
- ios/Taption/UX/Release/EditorTextInputNavigationController.swift
- ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift
결론:
- 자막 에디터 행간 빠른 상/하 화살표 이동 시 가끔 네비게이션이 멈추는(stall) 원인은 비동기 포커스 이동 과정에서 `pendingSubtitleEditorTransferTargetID`가 해제되지 않고 교착 상태(Stuck state)로 남아 키보드 보존 기작이 고착화되기 때문으로 파악됩니다.

findings:
1. **상태 고착 교착 상태 가설**:
   - 파일: [EditorTextInputNavigationController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift)
   - 소유 함수: `completeSubtitleEditorTransferIfNeeded(focusedSegmentID:)` (line 118)
   - 비동기 포커스 획득 지연이나 다른 ID로 인해 `focusedSegmentID`가 `pendingSubtitleEditorTransferTargetID`와 다를 경우, guard 문에서 걸려 함수가 즉시 조기 반환(`return`)됩니다.
   - 이로 인해 `pendingSubtitleEditorTransferTargetID`가 `nil`로 리셋되지 않은 채 유지되며, `scheduleKeyboardRetentionReleaseIfNeeded()` 가드문(line 215)에 걸려 `deactivateKeyboardRetentionImmediately()`가 수행되지 않고 평생 대기(stuck)하는 상태가 발생합니다.
   - 결과적으로 다음 포커스 전이 시도(`prepareTextEditingTransferIfNeeded`)가 새로운 ID를 받아들여도 꼬인 포커스 상태 때문에 텍스트 필드의 키보드 응답기가 반응하지 않고 굳어버립니다.

defer:
- 포커스 쉴드 만료 타이머(`scheduleFocusAcquisitionShieldReleaseIfNeeded`)와 연동하여 500ms 이상 포커스 취득에 실패할 경우 `pendingSubtitleEditorTransferTargetID`를 강제로 `nil` 초기화하는 안전장치(Safety timeout) 도입안 검토.

덱스 확인 포인트:
- `completeSubtitleEditorTransferIfNeeded` 및 `cancelPendingSubtitleEditorTransfer`가 모든 예외적 포커스 상실(Blur) 및 화면 탭 취소 시점에 상호 대칭적으로 완벽하게 호출되고 있는지 덱스의 검증이 필요합니다.
