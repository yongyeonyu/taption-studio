# Support Review Handoff: AV1 Playback and Subtitle Segment Move-Mode

This document details the architectural review of the two release-critical risks in Taption's AV1 direct playback and subtitle segment long-press move mode.

---

## 1. Risk 1: AV1 Direct Playback and HEVC/H.265 Export

### 1.1 Affected Owner Files
* `Taption/Core/Release/Media/VideoCompatibilityPlaybackPipeline.swift`
* `Taption/UI/Release/LightweightVideoPlayerView.swift`
* `Taption/UX/Release/VideoPlaybackUXController.swift`
* `Taption/UI/Release/ContentViewModel+MediaOpen.swift`
* `Taption/Core/Beta/Export/BurnedSubtitleVideoEncodingPolicy.swift`

### 1.2 Root Cause Hypothesis
1. **Decoder Hardware Dependencies**:
   iOS 17+ supports hardware AV1 decoding only on devices equipped with appropriate Apple Silicon hardware decoders (such as the M3/M4 iPads and A17 Pro/A18 chips).
2. **Missing Playback Compatibility Proxy**:
   Because `BurnedSubtitleVideoSourceProfile.requiresCompatibilityProxy` is hardcoded to return `false` for AV1 files, the pipeline skips generating an HEVC proxy file.
3. **Silently Failing Video Render**:
   When playing an AV1 file on a device without hardware AV1 decoding (e.g., M1/M2 iPads, older iPhones, or simulator environments lacking decoder support), `AVPlayer` successfully initializes the audio track but silently fails to decode/render the video track. This causes the audio to play normally while `AVPlayerLayer` in `LightweightVideoPlayerView` remains black (audio-only playback).
4. **Export Separation**:
   In `BurnedSubtitleVideoEncodingPolicy.swift`, `prefersHEVCPipeline` returns `true` if `isAV1` is true. Thus, the export pipeline correctly chooses HEVC preset candidates, creating H.265 output files which work perfectly, but playback remains broken on unsupported devices.

### 1.3 Safe Patch Points
* **Option A: Conditional Compatibility Proxy (Recommended)**
  Modify `requiresCompatibilityProxy` in `BurnedSubtitleVideoSourceProfile` (or inside `VideoCompatibilityPlaybackPipeline`) to check whether the current hardware profile supports hardware AV1 decoding. If it does not, return `true` to fallback to an HEVC compatibility proxy.
* **Option B: Device Resource Manager Check**
  Query `DeviceResourceManager.currentProfile()` to disable direct AV1 playback on non-high-tier devices or older processors, forcing compatibility proxies on M1/M2 or older.

---

## 2. Risk 2: Subtitle Segment Long-Press Move Mode Contract

### 2.1 Affected Owner Files
* `Taption/UI/Release/TimelineDiamondHandleView.swift` (contains `SubtitleBoundaryArrowHandleView` and `DiamondHandleView`)
* `Taption/UI/Release/SegmentTimelineBlockView+Gestures.swift` (contains body long press/drag gestures)
* `Taption/UI/Release/SubtitleFrameTrackView.swift` (manages gesture callbacks and coordinates state)
* `Taption/UX/Release/SubtitleBoundaryAdjustment+Paired.swift` (handles `resolvedFrameMove` and boundary adjustments)

### 2.2 Root Cause Hypotheses for Gaps

#### Gap A: Entry Trigger and Block on Double Attached Sides
* **Hypothesis**: `allowsLongPressMove` in `SubtitleFrameTrackView.swift` only checks `!block.segment.isGap` and `subtitleSelectionMoveState == nil`. It does not verify if both edges are attached to adjacent segments.
* **Safe Patch Point**:
  In `SubtitleFrameTrackView.swift`, compute `allowsLongPressMove` by checking if the segment is attached on both sides.
  ```swift
  let isStartAttached = SubtitleBoundaryAdjustment.isAttachedBoundary(from: context.subtitles, segmentID: segmentID, edge: .start, fps: fps)
  let isEndAttached = SubtitleBoundaryAdjustment.isAttachedBoundary(from: context.subtitles, segmentID: segmentID, edge: .end, fps: fps)
  let bothSidesAttached = isStartAttached && isEndAttached
  let allowsLongPressMove = SubtitleSegmentLongPressMergeGesturePolicy.isEnabled &&
      context.subtitleSelectionMoveState == nil &&
      !block.segment.isGap &&
      !bothSidesAttached
  ```

#### Gap B: Diamond Handles Lack Long Press
* **Hypothesis**: Long press on `SubtitleBoundaryArrowHandleView` triggers `.singleEdgeMove`. However, `DiamondHandleView` does not have a long press gesture configured or mapped to trigger segment movement.
* **Safe Patch Point**:
  Add a long-press sequence or DispatchWorkItem to `DiamondHandleView`'s gesture handler similar to `SubtitleBoundaryArrowHandleView` to trigger `onBeginDrag` with a move behavior.

#### Gap C: Red Dotted Preview Resizing Instead of Translating
* **Hypothesis**: In `SubtitleBoundaryAdjustment+Paired.swift`'s `resolvedFrameAdjustment`, when `behavior` is `.singleEdgeMove`, it checks:
  ```swift
  let hasOppositeAttachedBoundary = isBoundaryAttached(..., edge: oppositeEdge)
  if !hasOppositeAttachedBoundary {
      // Shifting/translation logic
  }
  ```
  If the opposite side is attached, `hasOppositeAttachedBoundary` is true, so it bypasses the shift/translation logic and falls back to `resolvedSingleEdgeOverwriteAdjustment`, which resizes the segment instead of translating it.
* **Safe Patch Point**:
  Modify the `singleEdgeMove` block in `resolvedFrameAdjustment` to allow translation even if the opposite boundary is attached (detaching the opposite boundary on move), keeping duration fixed.

#### Gap D: Preview Border Style (`isBoundaryDragAdjustedSegment`) Missing During Segment Move
* **Hypothesis**: In `SubtitleFrameTrackView.swift`, `renderedBoundaryDragAdjustedSegmentIDsForDisplay` is set to empty when `gestureManager.boundaryDragPreviewFrameRanges` is nil. During whole-segment move, only `segmentMovePreviewFrameRanges` is populated, so no red dashed preview border is displayed for the moving segment.
* **Safe Patch Point**:
  Extend `renderedBoundaryDragAdjustedSegmentIDsForDisplay` to also check `gestureManager.segmentMovePreviewFrameRanges` and include the moving segment ID to render the red dashed preview.

---

## 3. Verification & Must-Run Focused Tests

### 3.1 Focused Test Targets
To verify boundary adjustments and segment movement, run:
* `SubtitleTimelineRowsTests`
* `SubtitleBoundarySnappingTests`
* `SubtitleSegmentLongPressMergeGesturePolicyTests`

### 3.2 Key Verification Command
```bash
xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing TaptionTests/SubtitleTimelineRowsTests -only-testing TaptionTests/SubtitleSegmentLongPressMergeGesturePolicyTests -quiet
```

---

## 4. Dex Resolution
* **Adopted with edits: AV1 direct playback keeps the original asset path.** The proxy recommendation is not adopted because the owner request is direct AV1 playback; the patch moves preview rendering to the AVKit system video surface while export remains HEVC/H.265.
* **Adopted: whole-segment move entry is enabled for subtitle body and arrow long-press.** Gaps are rejected, both-attached subtitles are blocked, and one-attached subtitles can detach into fixed-duration movement.
* **Adopted: red dashed move preview uses the moved fixed-duration frame range.** The preview must translate instead of resize during move mode.
