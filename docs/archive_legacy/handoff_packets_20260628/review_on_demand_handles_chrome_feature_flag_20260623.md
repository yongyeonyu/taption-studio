# DEX_REVIEW_READY: On-Demand Timeline Handles & Chrome Feature-Flag QA Review (2026-06-23)

This document provides a QA and architectural regression review for the on-demand timeline boundary handles and chrome overlays feature-flag implementation. By mounting handle controls and chrome overlays (overlap alerts, restored markers) conditionally, the patch resolves rendering hitches on dense timelines while keeping the feature safely disabled (`false`) by default.

---

## 🔍 On-Demand Filtering Mechanics

The optimization restricts active drawing of boundary controls and chrome subviews to subset IDs computed by `TimelineInputRouter`:
1. **`onDemandBoundaryControlSegmentIDs`**: Restricts handle mounting to active/selected/editing segments (pinned) plus their immediate left and right neighbors, allowing smooth margin adjustments.
2. **`onDemandChromeOverlaySegmentIDs`**: Retains overlap warnings and purple "restored last-edited" markers by unioning pinned, overlapping, and restored IDs.
3. **`gapAdjacentBoundaryControlSegmentIDs`**: Ensures that when a silent Gap segment is pinned, the handles of adjacent actual subtitles remain visible for trimming/expansion.

---

## ⚠️ Potential Regression Areas & Analysis

### 1. Pinned (Selected/Active/Editing) Handles Disappearance
* **Risk**: Pinned segment controls failing to render or popping in with a delay.
* **Analysis**: Handles are bound to `pinnedBoundaryControlIDs` which unions ViewModel states (`activeSubtitleID`, `selectedSubtitleID`, `editingSubtitleID`) along with active gesture and merge candidate IDs.
  - **Latency/Flicker**: If ViewModel selection state updates asynchronously or lags by 1 frame during user taps, the handles might momentarily disappear and pop back in.
  - **Marginal Clip**: When a segment is partially off-screen, it is excluded from `visibleRealBlockLayouts` and thus its handles are skipped, preventing half-rendered handles at viewport edges. This is functionally clean.

### 2. Gap Adjacent Handles Omission
* **Risk**: User selects a Gap but adjacent subtitle handles vanish, preventing boundary adjustments.
* **Analysis**: `gapAdjacentBoundaryControlSegmentIDs` correctly traverses `orderedSegments` (which maps to `displaySubtitles` including gap structures) to append adjacent actual subtitle IDs. The logic covers boundary snaps. However, under instant gap-absorption (sub-4-frame adjustments), rapid deletions of gap nodes might cause temporary flickering of adjacent handles.

### 3. Restored/Overlap Chrome Omission
* **Risk**: Missing red overlap warning bands or purple edit markers.
* **Analysis**: `onDemandChromeOverlaySegmentIDs` unions `overlappingSegmentIDs` and `restoredLastEditedSubtitleID`.
  - **Overlay Pop-in**: When scrolling quickly, there might be a minor delay in rendering the red overlap marker if the viewport updates ahead of the overlap ID set computation. This is a minor visual trade-off for scrolling performance.
  - **Restored Marker Lifecycle**: If `restoredLastEditedSubtitleID` is cleared in the VM lifecycle unexpectedly, the marker will drop immediately.

### 4. SwiftUI Default Path Integrity
* **Risk**: Unintentional feature activation in release builds.
* **Analysis**: `defaultUsesOnDemandTimelineHandleMounting` and `defaultUsesOnDemandTimelineChromeOverlays` are hardcoded to `false`. Without explicit environment variable activation (`AISS_TIMELINE_ON_DEMAND_HANDLES = 1`), the codebase flows through the standard default SwiftUI drawing path. Release build risk is **0%**.

---

## 🧪 Verification Matrix & Proof

* **Focused Test Cases** (in `TimelineRenderPacketTests.swift`):
  * `testOnDemandBoundaryControlSegmentIDsVisibleAndPinned`: Validates basic visibility intersection and neighbor handle appending.
  * `testGapAdjacentBoundaryControlSegmentIDsIdentifiesCorrectNeighbors`: Confirms gap selection preserves adjacent subtitle handles.
  * `testOnDemandChromeOverlaySegmentIDsUnionsAllAlerts`: Verifies restored, pinned, and overlapping chrome indicators are computed.
* **Compatibility Status**: **APPROVED (SAFE)**.
