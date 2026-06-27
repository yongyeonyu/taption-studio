# Handoff Report: Playback Stutter Review
**Role**: 서린 (QA Specialist - Playback Stutter Review)
**Scope**: `ContentViewModel+Playback` edit-mode subtitle-boundary playback stutter
**Date**: 2026-06-19T15:41:15Z

---

## 1. Observation
- During video playback in text-editing mode, crossing subtitle boundaries triggers a continuous loop of text blurring, text-commit operations, and aborted focus transitions.
- The `selectedSubtitleID` property is mutated inside `syncPlaybackActiveSubtitleIfNeeded(currentFrame:)` on boundary crossings.
- This mutation calls the `.onChange(of: selectedSubtitleID)` block in `EditorCanvasView`, which initiates a focus transfer via `prepareTextEditingTransferIfNeeded(to:)`.
- The focus shift triggers a text commit which updates the `@Published var subtitles` array, leading to a cascade of cache invalidations and full view hierarchy layout passes.
- Focus is shifted to a hidden keyboard retention text field, but never successfully acquired by the target text view because `subtitleEditTextFocusTargetID` is not updated during this playback-driven selection shift.
- Overlapping scroll animations are also triggered, adding rendering pressure to the main thread.

---

## 2. Logic Chain
- Active playback is a read-only visual/audio flow; there is no intent from the user to jump focus or commit text at boundary crossings unless explicitly requested.
- Preserving the `selectedSubtitleID` on the row currently being edited during playback avoids text commit overhead, blurs, text-field replacements, and layout churn.
- Isolating playhead tracking entirely to the computed `activeSubtitleID` allows the UI to highlight the active subtitle overlay without interfering with the active text editing context.

---

## 3. Caveats
- Bypassing `selectedSubtitleID` update during playback means that if the user pauses the video, the selection highlight will still point to the segment where editing started, rather than the segment where playback was paused.
- If the desired behavior is to update the selection upon pausing, this update should be deferred to the pause trigger (`setPlaybackActive(false)`), rather than evaluated continuously during playback.

---

## 4. Conclusion
- **Root Cause**: Playback-driven updates to `selectedSubtitleID` during editing mode trigger focus transfers, text commits, and view layout passes.
- **Recommended Action**: Modify `syncPlaybackActiveSubtitleIfNeeded` to guard selection updates when `isPlaying` is true and editing is active, and update only `activeSubtitleID`.

---

## 5. Verification Method
- **Unit Testing**: Add `playbackActiveSubtitleSyncBypassesSelectionUpdateWhenEditing` to `ContentViewModelTests+Edit.swift` to assert that `selectedSubtitleID` remains unchanged while `activeSubtitleID` updates during playback.
- **Manual Verification**: Run simulator or device build, enter text-editing mode on a segment, play the video, and verify that the keyboard remains active, focus does not shift, and no frame stutter occurs when crossing boundaries.

DEX_REVIEW_READY
