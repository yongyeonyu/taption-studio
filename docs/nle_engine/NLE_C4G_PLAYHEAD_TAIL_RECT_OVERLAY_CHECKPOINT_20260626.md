# NLE C4g Playhead Tail Rect Overlay Checkpoint

- date: `2026-06-26`
- branch: `main`
- lane: `C4. Render Surface / Static-Dynamic Split`
- goal: remove playhead tail blur/trailing risk from asynchronous Canvas drawing.

## Change

- `SubtitleTrackPlayheadTailOverlay` no longer uses
  `Canvas(rendersAsynchronously: true)`.
- The tail uses existing `SubtitleTrackPlayheadTailOverlayPolicy.pixelAlignedRect`
  output and renders each primitive as a SwiftUI `Rectangle`.
- Tail color, opacity, visual state, white-mode behavior, hit testing, and
  accessibility behavior remain unchanged.

## Why

The subtitle-track playhead tail is a thin dynamic primitive. Drawing it through
an async Canvas can leave visible trailing or blur when the timeline is moving.
The NLE direction is to keep dynamic primitives explicit and pixel-aligned; a
rect overlay is the smallest behavior-preserving step toward that owner split.

## Validation

- `git diff --check` passed.
- focused playhead/static surface tests passed:
  `ios/Reports/Logs/nle-c4g-playhead-tail-rect-overlay-tests.log`
- generic iOS build passed:
  `ios/Reports/Logs/nle-c4g-generic-ios-build.log`

