DEX_REVIEW_READY
역할: 유진
범위: move-mode red guide vs actual commit + double-tap edit freeze + AV1 edit-mode freeze + normal-video keyboard hide cancel
읽은 파일:
- [SubtitleBoundaryAdjustment+Paired.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleBoundaryAdjustment+Paired.swift)
- [SubtitleSegmentDragPreviewPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleSegmentDragPreviewPolicy.swift)
- [VideoPlayerPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoPlayerPanelView.swift)
- [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
- [SubtitleEditorRowComponents.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleEditorRowComponents.swift)
- [KeyboardNavigationOverlayPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift)
- [EditorTextInputNavigationController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift)

결론:
1. **자막 이동 모드 가이드 및 커밋 불일치**: Gap(무음 구간)이 포함된 원본 rows 인덱스와 Gap이 필터링된 `otherRealRows` 기준의 insertion index를 구분하지 않고 insert를 수행하여 발생한 인덱스 왜곡이 근본 원인입니다.
2. **AV1 더블탭 진입 프리즈**: 더블탭으로 편집 모드 진입 시 `preload` 텍스트 뷰의 unregister/becomeFirstResponder 획득 시점과, layout frame 변경으로 인한 `AV1VideoSurfaceResetToken` id 갱신에 의한 AV1 소프트웨어 플레이어 렌더러 레이어의 재생성이 main thread에서 격돌하여 deadlock이 발생합니다.
3. **일반 비디오 키보드 즉시 해제**: 더블탭 진입 시 기존 `preload`용 1x1 텍스트 뷰가 계층구조에서 제거(dismantle)되면서 비동기 unregister가 발생하고, 이로 인해 focus state가 오염되어 `shouldDismissEditingOnSoftwareKeyboardHide`가 true를 충족해 `.normal` 모드로 캔슬 처리됩니다.

findings:
### 1. 자막 이동 모드 가이드 및 커밋 불일치 원인 체인
* **버그 발생 흐름**:
  - `wholeSegmentMoveInsertionIndex` (혹은 `finishedWholeSegmentMoveInsertionIndex`)는 `otherRealRows` (Gap이 필터링되어 제외된 리스트)를 순회하며 `isAheadOfCursor`가 true인 자막들의 개수(`k`개)를 세어 `insertionIndex`를 계산합니다.
  - 하지만 `resolvedWholeSegmentReorder`에서 이 `insertionIndex`를 그대로 **Gap이 포함된 원본 `reorderedRows`** 상의 인덱스로 오인하여 직접 insert 합니다:
    ```swift
    let movingSegment = reorderedRows.remove(at: movingIndex)
    let insertionIndex = min(max(destinationIndex, 0), reorderedRows.count) // destinationIndex는 Gap 제외 인덱스
    reorderedRows.insert(movingSegment, at: insertionIndex)
    ```
  - **오작동 예시**:
    - [Gap1, Gap2, Sub1, Sub2] 구조에서 Sub0를 Sub1 뒤로 보내려고 할 때, `destinationIndex`는 `1` (Sub1 뒤)이 되지만, Gap 포함 list의 index 1에 insert 함에 따라 [Gap1, Sub0, Gap2, Sub1, Sub2] 가 되어 실제 기대 위치(Sub1 뒤)보다 한참 덜 가거나 어긋납니다.
    - 왼쪽 이동의 경우도 동일하게 가이드 라인이 가리키는 actual preview(mtime 기준 Gap 포함 index)와 reorder logic의 index mapping 충돌로 인해 가이드가 1칸 더 왼쪽으로 치우치거나 왜곡되어 렌더링됩니다.
* **해결 방향**:
  - `resolvedWholeSegmentReorder` 에서 `destinationIndex` (Gap 제외 기준 k)를 전달받은 후, `movingSegment`를 제거한 `reorderedRows` 상에서 `otherRealRowsAfterRemoval` (Gap 제외 리스트)의 `k-1`번째 실제 자막의 원본 offset을 찾고, 그 offset `+ 1`을 실제 insertion index로 매핑하여 사용해야 합니다.

### 2. AV1 더블탭 프리즈 및 일반 비디오 키보드 캔슬 원인 체인
* **더블탭 진입 프리즈**:
  - `VideoPlayerPanelView.swift`는 `AV1VideoSurfaceResetToken`을 id로 사용하여, 키보드 유무 및 에디터 진입에 따라 `AV1SoftwareVideoPlayerView` 전체를 재생성(reset)합니다.
  - 더블탭으로 에디터 진입 시, `SubtitleEditorRowComponents.swift`에서 `isSelected` 일 때 preloading 하던 1x1 텍스트 뷰가 제거되고 진짜 텍스트 뷰가 렌더링되면서 frame 레이아웃이 변하고, `reset token`에 의해 VLC surface drawable 갱신 스레드가 main thread를 blocking 합니다.
  - 동시에 텍스트 뷰의 `becomeFirstResponder` 비동기 획득이 맞물리며 UIKit layout loop와 VLC 디코더가 lock에 빠져 전체 UI가 프리즈됩니다.
* **일반 비디오 키보드 즉시 해제**:
  - `isSelected` 일 때 백그라운드에 떠 있던 1x1 `preload` 텍스트 뷰가 dismantled 되며 `unregister`가 비동기 호출됩니다.
  - 이 unregister가 active text view를 nil로 만들면서 `isSubtitleEditorTextFocused`가 찰나의 순간 `false`로 변합니다.
  - 이 시점에 `keyboardWillHideNotification`이 들어와 `shouldDismissEditingOnSoftwareKeyboardHide` 조건문을 통과시킵니다.
  - focus transfer ID 쉴드도 이미 unregister 과정에서 소거되거나 누락되었으므로, 조건문이 `true`를 반환해 편집 모드가 즉시 `.normal`로 강제 해제(cancel)되고 키보드가 내려갑니다.
* **해결 방향**:
  - `preload` 텍스트 뷰 unregister 시에, 만약 dismantle로 인한 제거인 경우 activeTextView unregister를 수행하되, `pendingSubtitleEditorTransferTargetID` 및 focus shield 상태를 보존할 수 있도록 unregister logic을 `unregisterDismantledTextView` 처럼 보다 방어적으로 제한해야 합니다.
  - `AV1VideoSurfaceResetToken`에 대해서는 layout 갱신 시마다 VLC 뷰 전체를 파괴하는 대신, bounds layout change만 safe하게 observer로 갱신하거나 reset token의 갱신 기준을 완화하여 surface reconstruction의 횟수를 최소화해야 합니다.

덱스 확인 포인트:
- `resolvedWholeSegmentReorder`에서 Gap 유무에 따른 actual index mapping 보정 패치가 시급히 고려되어야 합니다.
- `SubtitleEditorRowView`의 `preload` 텍스트 뷰 소거로 인한 focus lost 레이스 상태는 unregister lifecycle과 `EditorTextInputNavigationController` 간의 lock duration(예: 180ms 쉴드)을 더 안전하게 우회하도록 패치해야 합니다.
