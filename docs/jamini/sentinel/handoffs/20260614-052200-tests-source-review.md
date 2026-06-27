# DEX_REVIEW_READY — 20260614-052200-tests-source-review.md

## Role & Scope
- **Role**: 서린 (QA Specialist - All Tests Source Review)
- **Scope**: `ios/TaptionTests` (including Core, UX, UI subdirectories entirely)
- **Objective**: Conduct static analysis and code review of all test source files to identify critical regression coverage gaps, false confidence, missing owner-path tests, brittle tests, and monetization/ad contracts.

---

## 1. Summary of Findings
While the test suite contains extensive coverage for timeline state machines and paired imports, we identified several high-risk areas with **zero** or **extremely thin** coverage. These gaps create false confidence in the correctness of recent editor interactions, AV1 video handling, keyboard navigation, and ad integrations.

---

## 2. P0/P1 Actionable Findings

### Finding 1: Parameter-Ignoring Hardcoded Values in `TimelineTrackpadGesturePolicy`
- **File & Line**: `ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift` lines 111-113 & line 113.
- **Related Test File**: `ios/TaptionTests/UX/TimelineTrackpadGesturePolicyTests.swift` (Suite starts at line 5).
- **Issue (Brittle Design & False Confidence)**:
  The function `twoFingerDecision` has parameters `sliceVerticalDominanceRatio` (default `1.1`) and `sliceMaximumScaleDelta` (default `0.12`). However, the implementation ignores these parameters completely and uses hardcoded values `1.8` and `0.06` respectively. The test suite verifies gesture cases using the default method calls, which hides this discrepancy. If anyone attempts to customize these gesture parameters, the tests will continue to pass but the runtime behavior will ignore the inputs, creating a false confidence loop.
- **Actionable Remediation**: Update unit tests to explicitly verify customization of `twoFingerDecision` using custom parameters (e.g. `sliceVerticalDominanceRatio: 2.0`, `sliceMaximumScaleDelta: 0.15`) and assert that they are respected, which will force updating the implementation to remove the hardcoded literals.

### Finding 2: Missing Coverage for `SubtitleMultilineUITextView` Keypress Dismissal and Navigation Events
- **File & Line**: `ios/Taption/UI/Release/SubtitleMultilineUITextView.swift` line 132 (`pressesBegan(_:with:)`).
- **Related Test File**: `ios/TaptionTests/UI/SubtitleMultilineTextInputViewTests.swift` (Suite starts at line 6).
- **Issue (Critical Regression Risk)**:
  There are zero unit or integration tests verifying keyboard navigation/dismissal key presses intercepted by `pressesBegan` (e.g., `.keyboardReturnOrEnter` calling `onReturnWithoutShift`, `.keyboardEscape` calling `onEscape`, or up/down arrow keys triggering `onMoveUp` / `onMoveDown`). This behavior is critical for physical/external keyboard exit/navigation policies on iPad, making it highly susceptible to silent regressions.
- **Actionable Remediation**: Add mock-based unit tests to `SubtitleMultilineTextInputViewTests` simulating UIPress inputs for Tab, Return, Escape, and Arrow keys, ensuring the correct closure handlers are invoked.

### Finding 3: Missing Verification of AV1 Software Preview Thumbnail Generation and Warm-up
- **File & Line**: `ios/Taption/UI/Release/ContentViewModel+AV1SoftwarePlayback.swift` line 90 (`requestAV1SoftwarePreviewThumbnail`) & line 189 (`makeAV1SoftwarePreviewThumbnail`).
- **Related Test File**: `ios/TaptionTests/UI/ContentViewModelTests+Edit.swift` (around line 1635).
- **Issue (Missing Integration Coverage)**:
  The unit tests only cover the helper `av1SoftwarePreviewThumbnailCandidateMilliseconds` candidate calculation. There are no tests verifying that `requestAV1SoftwarePreviewThumbnail` is correctly triggered upon video load (`media_open`) or that the async thumbnail loading task handles concurrent player warm-up. This leaves the first-load thumbnail blank screen bug entirely untested.
- **Actionable Remediation**: Add integration tests with mock media properties verifying that `ContentViewModel` triggers the thumbnail loading pipeline upon configuring AV1 software playback and handles failures/cancellations correctly.

### Finding 4: Missing Coverage of Chevron/Floating Segment Navigation and Canvas Recenter
- **File & Line**: `ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift` line 303 (`moveToPreviousSegment()`) & line 343 (`moveToNextSegment()`).
- **Related Test File**: `ios/TaptionTests/UI/ContentViewModelTests.swift` (or UI tests).
- **Issue (Missing Feature Coverage)**:
  The floating buttons (`<<` and `>>`) are responsible for moving the playhead to adjacent segments and recentering the global canvas. There is no test verification that:
  - Moving to previous/next segment via these functions updates `videoState.currentFrame` and `videoState.currentTime` to the segment's start boundary.
  - The canvas selection focus token (`timelineSelectionFocusToken`) is regenerated, and `timelineNavigationFocusFrame` is correctly calculated.
- **Actionable Remediation**: Add unit tests in `ContentViewModelTests+Edit` verifying that triggering `moveToPreviousSegment` and `moveToNextSegment` updates the timeline bounds and triggers canvas synchronization.

### Finding 5: Missing Text Slice Popup Split Verification
- **File & Line**: `ios/Taption/UI/Release/TouchWidgetPopupViews.swift` line 153 (`splitSubtitleConfirmButton` disable check).
- **Related Test File**: `ios/TaptionTests/UX/TouchWidgetPopupRoutingTests.swift` (Suite starts at line 5).
- **Issue (False Confidence)**:
  The text splitting dialog confirmation button is disabled if and only if both left and right texts are empty (`currentParts.left.isEmpty && currentParts.right.isEmpty`). This allows leading splits (where left is empty, representing a silence gap, and right has the text). There are no test suites verifying that the split dialog UI bindings properly enable/disable based on cursor position, leaving potential layout edge cases untested.
- **Actionable Remediation**: Add component-level tests or VM-level tests for `SubtitleSplitDraftState` to assert that the validation bounds correctly approve leading split and reject all-empty splits.

### Finding 6: Thin Test Coverage for `SubtitleEditHistoryFocusResolver`
- **File & Line**: `ios/Taption/UX/Release/SubtitleEditHistoryFocusResolver.swift` line 11 (`resolve`).
- **Related Test File**: `ios/TaptionTests/UX/SubtitleEditHistoryFocusResolverTests.swift` (Suite starts at line 5).
- **Issue (Brittle Tests)**:
  The focus resolver has only 2 test cases in the entire file. It does not verify multi-segment modifications, deletions of adjacent segments, or history-restore focus selection. Since this resolver handles the crucial editor undo/redo focus shifts, this lack of coverage is a major risk.
- **Actionable Remediation**: Expand `SubtitleEditHistoryFocusResolverTests` with additional edge cases (e.g. empty history stack, no-op edits, multi-line segments).

---

## 3. Impact & Risk Analysis
- **External Keyboard Exit/Navigation Bugs**: The lack of tests for `pressesBegan` means that iPad users using Magic Keyboards or bluetooth keyboard accessories might experience layout or focus trapping without the test suite catching it.
- **AV1 Warmup & Playback Failures**: Without integration testing on VLC's asynchronous stream opening state transitions, race conditions leading to initial black screen/no-thumbnail issues are highly likely to reoccur in future updates.
