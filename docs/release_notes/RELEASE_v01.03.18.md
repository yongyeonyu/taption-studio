# RELEASE v01.03.18

Release app version: `01.03.18`
Document version: `01.03.18-ios`
App build number: `350`

Status: `CUT_BOUNDARY_DELETE_AFFORDANCE` / `HALF_COMPLETE` / `NOT_UPLOADED`

## Scope (owner feature: delete a video-analysis cut boundary)

- feat(nle): a tappable "delete cut boundary" control (red ✕) now appears on the
  clip strip at each seam whose two clips are the SAME source video and exactly
  contiguous. Tapping it merges the two clips back into one (removing the cut).
  - Eligibility uses the existing `NLEMulticlipTimelinePlanner.canHealJoin`
    (same `sourceInstanceID` + source contiguity); exposed as a new
    `ClipStripBlock.deletableTrailingBoundary` computed in `clipStripBlocks`.
  - Video-analysis "Cut" splits go through the same `splittingClip` path that
    preserves `sourceInstanceID`, so their seams are eligible.
  - The tap routes to the existing merge engine
    (`onJoinNLEClipBoundaryNearPlayhead` → `joinNLEClipBoundaryNearFrame`), which
    reconciles assets/subtitles and registers undo. Previously the only trigger
    was a vertical playhead drag (non-discoverable).
  - Wired through `NLEClipStripView` → `WaveformPanelView` →
    `TimelineInteractionCallbacks` for both the widgets and landscape paths.

NEEDS: Dex compile-verify + device test (build not run locally to avoid a
concurrent-build ENOSPC with the in-flight keyboard branch).
