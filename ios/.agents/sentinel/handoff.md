# Handoff Report — 2026-06-13T03:54:00Z

## Observation
We reviewed the AV1 playback mechanisms and subtitle segment move-mode design/implementation contracts to identify potential risks and gaps.

The review focused on:
1. AV1 direct playback (audio-only, black screen issues) vs HEVC/H.265 export separation.
2. Subtitle segment long-press move mode contract (arrows, bodies, attached sides, preview translation).

We identified key risks and formulated hypotheses for each.

## Logic Chain & Key Findings

### 1. AV1 Direct Playback and HEVC/H.265 Export
- **Mechanism & Root Cause**: AV1 hardware decoding on iOS 17+ requires Apple Silicon hardware decoders (M3/M4 or A17 Pro+). On older devices (M1/M2 or older iPads), direct playback of AV1 files inside `LightweightVideoPlayerView` using `AVPlayer` will silently fail to render the video track, playing only audio (black screen). Meanwhile, the export pipeline correctly chooses HEVC preset candidates because `prefersHEVCPipeline` returns `true` for AV1 files.
- **Owner Files**:
  - `Taption/Core/Release/Media/VideoCompatibilityPlaybackPipeline.swift`
  - `Taption/UI/Release/LightweightVideoPlayerView.swift`
  - `Taption/UX/Release/VideoPlaybackUXController.swift`
  - `Taption/UI/Release/ContentViewModel+MediaOpen.swift`
  - `Taption/Core/Beta/Export/BurnedSubtitleVideoEncodingPolicy.swift`
- **Safe Patch Points**:
  - Modify `requiresCompatibilityProxy` in `BurnedSubtitleVideoSourceProfile` or `VideoCompatibilityPlaybackPipeline` to check if the current hardware profile supports AV1 hardware decoding. Fallback to an HEVC compatibility proxy if it is unsupported.

### 2. Subtitle Segment Long-Press Move Mode Contract
- **Gaps & Hypotheses**:
  1. **Entry Trigger Block**: Double attached sides block entry. `allowsLongPressMove` in `SubtitleFrameTrackView.swift` should check if the segment is attached on both boundaries. If so, entry should be blocked.
  2. **Diamond Handles Gesture Mapping**: The diamond handles (`DiamondHandleView` inside `TimelineDiamondHandleView.swift`) do not have long press gesture recognizers configured to trigger segment movement like `SubtitleBoundaryArrowHandleView`.
  3. **Whole Segment Move (Translation vs Resizing)**: During `singleEdgeMove`, if the opposite edge is attached, the code currently falls back to `resolvedSingleEdgeOverwriteAdjustment` which resizes the segment. It should translate the segment (fixed duration) and detach the opposite side instead.
  4. **Preview Dotted Border**: During segment move, only `segmentMovePreviewFrameRanges` is populated, not `boundaryDragPreviewFrameRanges`. The UI should include the moving segment ID in the red dashed preview.
- **Owner Files**:
  - `Taption/UI/Release/TimelineDiamondHandleView.swift`
  - `Taption/UI/Release/SegmentTimelineBlockView+Gestures.swift`
  - `Taption/UI/Release/SubtitleFrameTrackView.swift`
  - `Taption/UX/Release/SubtitleBoundaryAdjustment+Paired.swift`

## Caveats
- Direct AV1 playback without compatibility proxy means older device models will experience a black screen during preview. The solution is conditional compatibility proxy generation.

## Conclusion
The architectural review points to concrete gaps in the implementation of the long-press move mode and device capability checks for AV1 playback. These findings should be used by the implementation team to apply targeted patches.

## Dex Resolution
- Adopted: long-press body/arrow move entry now shares a `canEnterWholeSegmentMove` rule, blocks both-attached segments, and includes segment-move ranges in the red dashed preview.
- Adopted: opposite-attached `singleEdgeMove` now routes through fixed-duration whole-segment movement instead of resize fallback.
- Adopted with edits: AV1 playback keeps the original asset and swaps the preview renderer to an AVKit system surface. Conditional HEVC playback proxy was not adopted because the owner explicitly requested direct AV1 playback; HEVC remains export-only.

## Verification Method
Execute the focused tests for subtitle boundaries and gestures:
```bash
xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing TaptionTests/SubtitleTimelineRowsTests -only-testing TaptionTests/SubtitleSegmentLongPressMergeGesturePolicyTests -quiet
```
