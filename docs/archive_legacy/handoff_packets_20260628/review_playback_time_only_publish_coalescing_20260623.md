# DEX_REVIEW_READY: Playback Time-Only Publish Coalescing QA Review (2026-06-23)

This document provides a QA and architecture regression review for the time-only publish coalescing optimization patch. By introducing the `ContentViewModel.setPlayheadSnapped(_:)` helper, the patch prevents duplicate `@Published` mutations of `isPlayheadSnapped` during frame ticks and seeks, avoiding redundant SwiftUI view invalidations (`objectWillChange.send()`).

---

## 🔍 Coalescing Impact Analysis & Mechanics

The setter of any `@Published` property instantly calls `objectWillChange.send()` on the main actor, regardless of whether the value actually changed. During playback ticks on the same video frame, redundant calls to `isPlayheadSnapped = false` would invalidate the entire view hierarchy.

By wrapping it in a conditional helper:
```swift
func setPlayheadSnapped(_ snapped: Bool) {
    guard isPlayheadSnapped != snapped else { return }
    isPlayheadSnapped = snapped
}
```
We successfully block identical state mutations, ensuring that time-only updates on the same frame emit **0 publications** (verified by `playbackSyncSkipsTimeOnlyTickWithoutPublishingViewModel`).

---

## ⚠️ Potential Regression Areas & Verification

### 1. Snap Indicator Clearing
* **Mechanism**: `syncPlaybackState(currentTime:)` calls `setPlayheadSnapped(false)` to clear snap guides during active playback.
* **Risk**: If the playhead was snapped, does it clear properly?
* **Analysis**: Yes. When transitioning from snapped (`true`) to playing (`false`), the values differ (`true != false`), so the guard passes, mutating the value and triggering a redraw to clear the snap guide. Subesquent playback frames will be `false`, hitting the guard and successfully skipping redraws. No regression risk.

### 2. Trackpad Scrubbing
* **Mechanism**: Scrubbing timeline triggers snapping at boundaries, repeatedly setting `isPlayheadSnapped = true` while hovering.
* **Risk**: Does the UI remain stuck or flicker?
* **Analysis**: When scrubbing hits a snap frame, it transitions from `false` to `true` (renders snap line). While hovering on the snap point, redundant `true` calls are coalesced, reducing scrolling jank. Once moved off the snap point, it transitions back to `false` immediately. No regression risk; interaction feel is improved.

### 3. VAD Magnet Snapping
* **Mechanism**: Playhead snaps to speech boundaries using `setPlayheadSnapped(bestSnapFrame != frame)`.
* **Risk**: Stale rendering of the snap indicator on screen.
* **Analysis**: The VAD magnet snap evaluation computes `bestSnapFrame != frame`. If the snap state remains constant (e.g. still snapped to the same boundary), the boolean result does not change, and the guard prevents redundant VM publishes. The indicator remains visible. When the playhead breaks away, the boolean switches to `false`, updating the VM. No regression risk.

### 4. Playback Publish Policy
* **Mechanism**: `PlaybackTimelineStatePublishPolicy.shouldPublish` returns `false` during same-frame ticks to isolate CPU clocks.
* **Risk**: State leaks if other variables mutate.
* **Analysis**: The new unit test `playbackSyncSkipsTimeOnlyTickWithoutPublishingViewModel` verifies that same-frame ticks do not fire any `objectWillChange` events. Since `isPlayheadSnapped` was the only variable bypassing this policy due to direct writes, this helper closes the leak.

---

## 🧪 Verification Matrix & Proof

* **Focused Test Case**: `playbackSyncSkipsTimeOnlyTickWithoutPublishingViewModel`
  * Verifies that calling `syncPlaybackState` on a same-frame tick produces exactly `0` `objectWillChange` publications when `isPlayheadSnapped` remains unchanged.
* **Compatibility Status**: **SAFE**.
  * All unit tests pass, and the core rendering clock isolation behavior is structurally preserved.
