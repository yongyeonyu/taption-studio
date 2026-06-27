# DEX_REVIEW_READY

- **역할**: 서린 (QA / false confidence / fixture truth)
- **범위**: subtitle edit keyboard focus only
- **읽은 파일**:
  - [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)
  - [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
  - [KeyboardNavigationOverlayPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift)
  - [EditorTextInputNavigationController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift)

---

## 결론
소프트웨어 키보드가 숨겨졌을 때 편집모드가 종료되지 않고 유지되는(되살아나는) 정책적 조건과, 자막 셀(Row) 간의 위/아래 네비게이션 시 키보드가 내려갔다 올라오는(flickering) 세부 비동기 조건을 분석 완료했습니다. 본 검토는 support-review 전용으로 코드 수정은 전혀 포함하지 않습니다.

---

## Findings

### 1. 키보드 숨기기 후 편집모드가 유지되는(되살아나는) 조건
키보드가 숨겨졌음에도 편집 모드가 종료(`dismissActiveSubtitleEditor()`)되지 않고 유지되는 것은 `KeyboardNavigationOverlayPolicy`의 WillHide/DidHide 정책 판단 함수가 `false`를 리턴하기 때문입니다.

#### A. `shouldDismissEditingOnSoftwareKeyboardHide`가 `false`를 리턴하는 조건 (WillHide 시점)
- **텍스트 입력창이 활성화 상태인 경우**: `isSubtitleEditorTextFocused` 또는 `isTimelineSubtitleTextFocused`가 `true`
- **임시 포커스 획득 실드가 작동 중인 경우**: `hasPendingSubtitleEditorFocusAcquisition`가 `true` (즉, `focusAcquisitionShieldSegmentID != nil` 이거나 `queuedVerticalNavigationTargetID != nil`인 경우)
- **플로팅 네비게이션 조작이 현재 활성 상태인 경우**: `isFloatingNavigationInteractionActive`가 `true` (즉, `keyboardNavigationInteractionSourceID != nil`인 경우)
- **자막 에디터 간의 이동(Transfer)이 대기 중인 경우**: `hasPendingSubtitleEditorTransfer`가 `true` (즉, `pendingSubtitleEditorTransferTargetID != nil`인 경우)

#### B. `shouldFinalizeEditingOnSoftwareKeyboardDidHide`가 `false`를 리턴하는 조건 (DidHide 시점)
- **키보드 유지 락이 활성화되어 있는 경우**: `isKeyboardRetentionActive`가 `true`
- **자막 에디터 간의 이동(Transfer)이 대기 중인 경우**: `hasPendingSubtitleEditorTransfer`가 `true`
- **임시 포커스 획득 실드가 작동 중인 경우**: `hasPendingSubtitleEditorFocusAcquisition`가 `true`
- **액티브 텍스트 입력 등록(UITextView)이 유지되는 경우**: `hasActiveTextInputRegistration`가 `true` (즉, `activeMode != nil && activeSegmentID != nil && activeTextView != nil`)
- **키보드가 사라지기 시작할 때 활성화된 텍스트 입력창이 없었던 경우**: `keyboardHideBeganWithActiveTextInput`가 `false`
- **편집 세션(ID)이 이미 만료/없는 경우**: `editingSubtitleEditorID == nil && editingTimelineSubtitleID == nil`

---

### 2. 위/아래 네비게이션 중 키보드가 내려갔다 올라오는 조건
Row 간 네비게이션 시 이전 `UITextView`의 blur와 다음 `UITextView`의 focus(becomeFirstResponder) 사이의 극히 짧은 틈 동안 키보드가 리사인(resign)되었다가 다시 올라오는 동작은 아래 조건 하에서 발생합니다.

- **비동기 전이 딜레이 초과**:
  - 이전 UITextView가 포커스를 잃은 후 다음 UITextView가 포커스를 얻기까지 걸린 시간이 `keyboardRetentionReleaseDelayNanoseconds` (120ms) 또는 `focusAcquisitionShieldReleaseDelayNanoseconds` (520ms)를 초과한 경우.
  - 이 지연 시간을 초과하면 `scheduleKeyboardRetentionReleaseIfNeeded`에 의해 백그라운드 태스크가 실행되어 `deactivateKeyboardRetentionImmediately()`가 작동해 키보드를 내립니다. 이후 새 포커스를 잡으면 키보드가 다시 올라옵니다.
- **세션 미존재 하의 최초 진입**:
  - 편집 세션(`currentEditingID == nil` 등)이 전혀 없고 액티브 텍스트 등록도 없는 상태에서 최초로 편집을 시작하려 할 때, `shouldPreserveKeyboard`가 `false`로 평가되어 `prepareSubtitleEditorTransfer` 시 키보드 유지 락(`preserveKeyboard`)이 켜지지 않습니다.
- **Fast Navigation Target 불일치**:
  - `isFastNavigationFocusTarget` 조건(대기 중인 transfer/queued target이 없으면서 focus acquisition shield와 retention만 켜진 상태)이 만족되지 않아 키보드 보호가 조기 해제되는 경우.
- **Transfer 완료 직후의 짧은 갭**:
  - `completeSubtitleEditorTransferIfNeeded` 실행 시 `pendingSubtitleEditorTransferTargetID = nil`로 정리되면서 즉시 `endKeyboardNavigationInteraction()`이 호출되고 120ms 릴리즈 타이머가 돌아갑니다. 이 120ms 타이머가 만료되기 전에 새 텍스트 뷰 등록이 메인 런루프에서 완전히 반영되지 못하면 키보드가 일시적으로 내려갔다 올라오게 됩니다.

---

## Defer
- 저사양 디바이스 또는 메인 스레드 프레임 드랍 상황 하에서의 120ms 타이아웃 값 적절성 검토.
- 키보드 유지 필드(`KeyboardRetentionUITextField`)의 포커스 홀딩 동작 시 UI 트랜지션 간섭 여부.

---

## 덱스 확인 포인트
- `EditorTextInputNavigationController` 내에서 사용하는 `keyboardRetentionReleaseDelayNanoseconds` (120ms) 임계값은 비동기 뷰 렌더링/데이터 바인딩 지연이 길어질 경우 키보드가 닫혔다 열리는 깜빡임(flicker)을 유발할 수 있습니다. 렉이 동반되는 무거운 프로젝트 상황에서 이 120ms 락 임계값을 튜닝하거나, 락 상태 전이를 결합하는 구조의 안정성을 검증해야 합니다.
