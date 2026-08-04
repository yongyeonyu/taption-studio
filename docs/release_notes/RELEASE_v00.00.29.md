# Taption 00.00.29 (30)

- Release app version: `00.00.29`
- Document version: `00.00.29-ios`
- App build number: `30`

This candidate removes the whole-move blue outline afterimage by ending the
SwiftUI/vector double-ownership of the segment outline, carries the static
raster across mode-transition host swaps, and stops video-surface drags from
scrolling the subtitle editor. Source FPS, frame boundaries, subtitle
timing, project data and export output remain unchanged.

## Fixed

- Under retained vector ownership the SwiftUI lane body never re-evaluates
  during a live whole-segment move, so its pre-move chrome pass froze the
  selected segment's blue outline at the original range — every hidden-set
  gate was structurally unreachable. The SwiftUI page no longer strokes the
  outline the vector node already owns (and drops synchronously on the
  first move packet); overlap, boundary-drag, merge-preview and silence
  strokes keep their SwiftUI ownership, and the A/B-off fallback lane keeps
  drawing everything.
- Drags beginning on the video player no longer scroll the subtitle editor:
  pointer/trackpad pans now participate in stage-drag ownership, and every
  scroll view — including ones created after install — waits for the stage
  pan through a live gesture-pair rule instead of an install-time snapshot.

## Changed

- Static raster tiles, composited pages and fill surfaces carry over across
  mode-transition host swaps when their cache keys match, adopted only on a
  fresh cache's first resolve pass and capped at half the owning cache's
  inactive byte allowance, cutting the first_render raster burst that made
  transitions miss the perceived budget.
- Nine stale source-scan tests re-pinned to the current contracts (chrome
  route, typography metric, editor-row gates, clip stroke tokens, clock
  dedupe, diamond/arrow independence, raster base ownership) with equal or
  stronger assertions; the playhead-knob preview adopts the sanctioned
  compact-preview metric.

## Evidence status

- Static version, diff and Swift parse validation: required for this
  candidate.
- Combined focused battery with a fresh xcresult: required for this
  candidate (510 tests; the single perf flake re-verified green in
  isolation).
- Serialized signed archive and TestFlight upload with delivery state:
  required for this candidate.
- Physical observation on the owner's iPad remains unproved: whole-move
  blue outline gone on first input and restored on cancel/release; smooth
  normal/edit transitions; video-surface finger and trackpad drags never
  scrolling the editor while volume slider, canvas adjust, corner handle,
  double tap and playback taps still work.
