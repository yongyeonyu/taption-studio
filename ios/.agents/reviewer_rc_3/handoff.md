# Handoff Report: Subtitle Segment Move-Mode and AV1 Preview Review

This handoff report reviews the regressions after Dex commit `97a5b012` related to:
1. Subtitle segment move-mode gating rules when attached to other subtitle segments vs. silence/gap.
2. AV1 video preview showing a 'Q' (question mark) placeholder in `SystemVideoPlayerView`.

---

## 1. Subtitle attached segment move-mode gating

### Observation
In commit `97a5b012`, the function `SubtitleBoundaryAdjustment.canEnterWholeSegmentMove` was introduced to restrict which segments can enter whole-segment move-mode (e.g., long-pressing subtitle body or arrow handles). 
The gating condition is currently:
```swift
let startAttached = isBoundaryAttached(rows: rows, ranges: ranges, index: index, edge: .start)
let endAttached = isBoundaryAttached(rows: rows, ranges: ranges, index: index, edge: .end)
return !(startAttached && endAttached)
```
This logic:
1. **Blocks** entry when a segment is attached on **both sides** (both `startAttached` and `endAttached` are true).
2. **Allows** entry when a segment is surrounded by **silence/gaps on both sides** (both `startAttached` and `endAttached` are false, since `isBoundaryAttached` returns false for gap neighbors).

The desired user experience is:
1. Subtitle segments that are attached to other subtitle segments (either on one side or on both sides) **should** enter whole-segment move-mode.
2. Subtitle segments surrounded by silence/gaps on both sides (neither side attached to other subtitle segments) **should not** enter whole-segment move-mode.

### Logic Chain
- A segment is attached to another subtitle segment on its start edge if `startAttached` is true.
- A segment is attached to another subtitle segment on its end edge if `endAttached` is true.
- If we want to allow move-mode for segments attached to other subtitles on one or both sides, we require at least one attached side to be true: `startAttached || endAttached`.
- If both adjacent sides are silence/gaps, both `startAttached` and `endAttached` evaluate to false (since they are gaps), so `startAttached || endAttached` evaluates to false. This correctly prevents entering move-mode when surrounded by silence/gaps.
- Therefore, the gating rule must be simplified to:
  ```swift
  return startAttached || endAttached
  ```

### Owner Files
- `Taption/UX/Release/SubtitleBoundaryDragging.swift` (contains the gating logic in `SubtitleBoundaryAdjustment.canEnterWholeSegmentMove`)
- `Taption/UI/Release/SubtitleFrameTrackView.swift` (uses the result of this check to determine `allowsWholeSegmentMove`)

### Safe Patch Points
In `Taption/UX/Release/SubtitleBoundaryDragging.swift` (lines 146-148):
```swift
// Target content:
let startAttached = isBoundaryAttached(rows: rows, ranges: ranges, index: index, edge: .start)
let endAttached = isBoundaryAttached(rows: rows, ranges: ranges, index: index, edge: .end)
return !(startAttached && endAttached)

// Replacement content:
let startAttached = isBoundaryAttached(rows: rows, ranges: ranges, index: index, edge: .start)
let endAttached = isBoundaryAttached(rows: rows, ranges: ranges, index: index, edge: .end)
return startAttached || endAttached
```

### Focused Tests
In `TaptionTests/UX/SubtitleTimelineRowsTests.swift`, update/replace:
- `wholeSegmentMoveEntryAllowsOneAttachedSideButRejectsBothAttachedSides()`
With a test confirming that one-attached and both-attached enter move-mode, while neither-attached (gaps on both sides) is rejected:
```swift
@Test func wholeSegmentMoveEntryAllowsOneOrBothAttachedSidesAndRejectsNeitherAttached() {
    let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
    let current = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Current")
    let detachedNext = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Next")
    let attachedNext = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Next")
    let gapPrev = SubtitleTimelineRows.silenceSegment(startFrame: 0, endFrame: 30, fps: 30, index: 1)
    let gapNext = SubtitleTimelineRows.silenceSegment(startFrame: 60, endFrame: 90, fps: 30, index: 3)
    let currentBetweenGaps = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Current")

    // Case 1: One side attached, other side detached (Allowed)
    #expect(
        SubtitleBoundaryAdjustment.canEnterWholeSegmentMove(
            from: [previous, current, detachedNext],
            segmentID: current.id,
            fps: 30
        )
    )
    // Case 2: Both sides attached (Allowed under new contract)
    #expect(
        SubtitleBoundaryAdjustment.canEnterWholeSegmentMove(
            from: [previous, current, attachedNext],
            segmentID: current.id,
            fps: 30
        )
    )
    // Case 3: Neither side attached (surrounded by gaps) (Rejected)
    #expect(
        !SubtitleBoundaryAdjustment.canEnterWholeSegmentMove(
            from: [gapPrev, currentBetweenGaps, gapNext],
            segmentID: currentBetweenGaps.id,
            fps: 30
        )
    )
}
```

---

## 2. AV1 video preview showing 'Q' placeholder

### Observation
Commit `97a5b012` modified `VideoPlayerPanelView.swift` to render `SystemVideoPlayerView` (which wraps Apple's system `AVPlayerViewController`) instead of the previous `LightweightVideoPlayerView` (which wraps low-level `AVPlayerLayer`).
When playing AV1 files on devices or simulator environments where AV1 decode is not available through the AVKit controller surface:
1. AVFoundation successfully decodes and plays the audio track of the AV1 file.
2. `AVPlayerViewController` can display a system placeholder (a large question mark `?` or a stylized circular symbol resembling a 'Q') on the screen.
3. The final product target is Taption's lightweight `AVPlayerLayer` preview plus explicit VideoToolbox supplemental AV1 decoder registration when iPadOS exposes a software/supplemental decoder.

The user's direct playback contract requires that AV1 playback must remain direct (no HEVC compatibility proxy generated for preview), while export must transcode to HEVC/H.265.

### Logic Chain
- Direct original AV1 playback must stay; generating an HEVC preview proxy would violate the current playback contract.
- `AVPlayerViewController` (`SystemVideoPlayerView`) is designed to display system overlays/placeholders (like `?`) when the video track cannot be rendered through that surface.
- `AVPlayerLayer` (`LightweightVideoPlayerView`) keeps Taption's direct preview surface and removes the AVKit placeholder path.
- `VTRegisterSupplementalVideoDecoderIfAvailable(kCMVideoCodecType_AV1)` must be called before playback setup so devices without AV1 hardware decode can use the platform supplemental/software decoder path when available.

### Owner Files
- `Taption/UI/Release/VideoPlayerPanelView.swift` (determines the player rendering surface)
- `Taption/UI/Release/LightweightVideoPlayerView.swift` (contains implementation of both rendering views)

### Safe Patch Points
In `Taption/UI/Release/VideoPlayerPanelView.swift` (line 59):
```swift
// Target content:
                    if let player {
                        SystemVideoPlayerView(player: player)
                            .clipped()
                    }

// Replacement content:
                    if let player {
                        LightweightVideoPlayerView(player: player)
                            .clipped()
                    }
```

### Focused Tests
Run unit tests in `LightweightVideoPlayerViewTests.swift` to verify the low-level configurations.

---

## 3. Caveats & Risks
- **Testing limitations**: AV1 video-frame proof depends on the decoder exposed by the running simulator/device OS. Focused automated tests cover decoder registration safety and renderer selection; physical hardware should verify actual AV1 frame output.
- **Export parity**: Ensure that reverting the preview rendering path does not affect `BurnedSubtitleVideoEncodingPolicy.swift` or export rendering, which must remain HEVC/H.265. Since export uses its own rendering pipeline (`BurnedSubtitleVideoExportRenderer`), this change is completely safe and isolated to the live preview UI.

---

## 4. Dex Resolution
- **Adopted**: move-mode entry now requires at least one real attached subtitle neighbor. One-attached and both-attached subtitle segments enter move-mode; gap rows and subtitle segments surrounded by silence/gap rows do not.
- **Adopted with override**: AVKit `SystemVideoPlayerView` is removed from the preview path because it can show the `Q` placeholder. Dex also adds VideoToolbox supplemental AV1 decoder registration (`VTRegisterSupplementalVideoDecoderIfAvailable`) so devices without hardware AV1 decode can use the platform software/supplemental decoder path when available. Export remains HEVC/H.265.

---

## 4. Verification Method
1. Run local unit tests:
   ```bash
   xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
   ```
2. Inspect AV1 playback on target hardware: verify that the video renders when hardware or supplemental/software decode is available, and that the AVKit question mark/Q placeholder path is gone.
