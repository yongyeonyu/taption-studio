# DEX_REVIEW_READY

**Role**: 서린 (QA Specialist - Log Analyst) & 한결 (State Ownership / Architecture)
**Scope**: Edit-Mode Scrubbing and Navigation-Focus Regression Fix
**Reference Handoff**: [docs/agent_communication/sentinel/handoffs/20260620-023000-seorin-edit-mode-scrubbing-regression-review.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/20260620-023000-seorin-edit-mode-scrubbing-regression-review.md)

---

## 1. Observation & Regression Solved
- During subtitle editor navigation (e.g. `edit_next` or trackpad navigation), if the playhead was already resting precisely at the target frame boundary (e.g., frame 60), the selection override lock was immediately disarmed during the initial seek's sync update.
- Consequently, subsequent asynchronous playhead updates reporting frames outside the target segment range (such as the boundary frame 120 or a gap segment) would clear the selected subtitle ID, causing the text editor to dismantle and the keyboard to dismiss prematurely.

## 2. Implemented Fix
- Modified [ContentViewModel+SubtitleEdit.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleEdit.swift#L241) to pass `preservesSubtitleSelection: true` inside `selectSubtitleAndSyncPlayback`'s `seek` call.
- This preserves the selection override lock during the initial seek, keeping it armed to absorb transient/asynchronous time update callbacks on the boundaries and avoiding focus drops.

## 3. Verification & Proof
- **Unit Test Added**: Created `selectingSubtitleWithPlayheadSyncAtBoundaryDoesNotDisarmSelectionOverridePrematurely()` in [ContentViewModelTests+Edit.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+Edit.swift#L132) to simulate seeking precisely to the boundary frame of a segment while an asynchronous player frame update outside the segment is received. Verified that the selection remains intact and is only cleared once a subsequent update inside the range disarms the override.
- **Test Result**: Succeeded.
  ```bash
  xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests_Edit -quiet
  ```
