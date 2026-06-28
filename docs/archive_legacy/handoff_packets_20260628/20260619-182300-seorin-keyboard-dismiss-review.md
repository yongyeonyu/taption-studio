# DEX_REVIEW_READY

## 1. 최신 iPad 키보드 숨김 로그 경로 및 시간대
- **경로**: `ios/Reports/Automation/20260618-081653-ipad-keyboard-hide-latest-latest.jsonl`
- **시간대**: `2026-06-17T23:08:40.052Z` (Local: `2026-06-18T08:08:40+09:00`)

## 2. False-Confidence Risk
- **R1 (Asymmetric Focus State Race)**: 키보드 닫힘 시(`keyboardHeight <= 80`) UITextView blur Notification이 비동기적으로 지연되어 처리될 때, `currentKeyboardFocusContext`가 여전히 `.subtitleEditor`/`.timeline`을 반환하여 `shouldUseLandscapeNormalAfterKeyboardDismissal`이 `false`가 됩니다. 이로 인해 키보드가 완전히 사라졌음에도 레이아웃 모드가 `.landscapeEditing`으로 유지되어 글리치가 발생합니다.
- **R2 (Hardware Keyboard Blur Interception)**: 하드웨어 키보드 사용 시(`keyboardHeight == 0`), `shouldPreserveTimelineBlurForSameSegmentRefocus` 함수가 `isEditingTimelineSegment`(`true`)를 반환해버려, 외부 영역 터치로 인한 blur 이벤트를 포커스 유실 복구 동작으로 차단하고 강제 재포커싱하여 편집모드 탈출이 불가해집니다.

## 3. Cheapest Proof
```swift
// 1. 하드웨어 키보드(높이 0)에서 단순 blur 시 포커스 복구를 시도하지 않고 exit하도록 차단 검증
#expect(!KeyboardNavigationOverlayPolicy.shouldPreserveTimelineBlurForSameSegmentRefocus(selectedSubtitleID: id, blurredSegmentID: id, keyboardHeight: 0, keyboardHideBeganWithActiveTextInput: false, hadRecentTargetKeyboardPreservingTouch: false, hadAnyRecentKeyboardPreservingTouch: false, isEditingTimelineSegment: true))
// 2. 키보드가 없거나 해제되었을 때 UI 모드가 landscapeNormal로 복구되는지 검증
#expect(EditorUIMode.resolve(baseMode: .padLandscape, isEditingOrRetaining: false) == .landscapeNormal)
```
