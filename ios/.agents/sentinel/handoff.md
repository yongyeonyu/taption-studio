# Handoff Report — 2026-06-13T04:17:00Z

## Observation
We reviewed the regressions after Dex commit `97a5b012` related to:
1. Subtitle segment move-mode gating rules when attached to other subtitle segments vs. silence/gap.
2. AV1 video preview showing a 'Q' (question mark) placeholder in `SystemVideoPlayerView`.

We identified key risks and formulated hypotheses for each.

## Logic Chain & Key Findings

### 1. Subtitle Attached Segment Move-Mode Gating
- **Observation & Mechanism**: Commit `97a5b012` introduced `SubtitleBoundaryAdjustment.canEnterWholeSegmentMove` to restrict entry to move-mode. The logic blocked entry when a segment was attached on both sides, but allowed entry when surrounded by silence/gaps on both sides. This is the opposite of the desired behavior: attached segments should enter move-mode, while segments surrounded by gaps on both sides should be rejected.
- **Owner Files**:
  - `Taption/UX/Release/SubtitleBoundaryDragging.swift`
  - `Taption/UI/Release/SubtitleFrameTrackView.swift`
- **Safe Patch Point**:
  - Simplify the check in `canEnterWholeSegmentMove` inside `SubtitleBoundaryDragging.swift` to return `startAttached || endAttached`. This correctly rejects entry when surrounded by gaps (since both sides evaluate to false) and allows entry when attached on one or both sides to actual subtitle segments.
  - Update/replace the unit test `wholeSegmentMoveEntryAllowsOneAttachedSideButRejectsBothAttachedSides()` in `SubtitleTimelineRowsTests.swift` to assert that one-attached and both-attached enter move-mode, while neither-attached (gaps on both sides) is rejected.

### 2. AV1 Video Preview Showing 'Q' Placeholder
- **Observation & Mechanism**: Commit `97a5b012` changed the player view in `VideoPlayerPanelView.swift` to `SystemVideoPlayerView` (wrapping `AVPlayerViewController`). When AV1 video decode is not available through that surface, `AVPlayerViewController` can display a question mark/Q placeholder while audio continues. The final product target is direct original-asset AV1 playback through Taption's lightweight `AVPlayerLayer` surface plus VideoToolbox supplemental AV1 decoder registration when iPadOS exposes a software/supplemental decoder.
- **Owner Files**:
  - `Taption/UI/Release/VideoPlayerPanelView.swift`
  - `Taption/UI/Release/LightweightVideoPlayerView.swift`
- **Safe Patch Point**:
  - Revert the player instantiation in `VideoPlayerPanelView.swift` to use `LightweightVideoPlayerView(player: player)` instead of `SystemVideoPlayerView(player: player)`. Register `VTRegisterSupplementalVideoDecoderIfAvailable(kCMVideoCodecType_AV1)` before playback asset/player-layer setup so non-hardware AV1 devices can use the platform supplemental/software decoder path when available. Export remains HEVC/H.265 only.

## Caveats
- Direct AV1 playback still depends on the decoders exposed by the running iPadOS/device. The fallback is platform supplemental/software decoder opt-in, not a generated HEVC preview proxy.

## Conclusion
Revising the gating condition to `startAttached || endAttached`, restoring `LightweightVideoPlayerView`, and registering the supplemental AV1 decoder path resolves the move-mode regression, removes the AVKit Q placeholder path, and preserves direct AV1 preview plus HEVC export.

## Dex Resolution
- Adopted: `canEnterWholeSegmentMove` now requires at least one real attached subtitle neighbor, so both-attached subtitle segments can enter move-mode and both-sides-silence cases cannot.
- Adopted with override: `SystemVideoPlayerView` is removed, `LightweightVideoPlayerView` is restored, and VideoToolbox supplemental AV1 decoder registration is added for software/supplemental decode on devices without AV1 hardware support.

## Verification Method
1. Run Xcode unit tests:
   ```bash
   xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
   ```
2. Verify AV1 preview playback on target hardware: video renders when the hardware or supplemental decoder is available, and the AVKit question mark/Q placeholder overlay is not used.
