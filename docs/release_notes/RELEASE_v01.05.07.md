# Taption 01.05.07 (539)

- Release app version: `01.05.07`
- Document version: `01.05.07-ios`
- App build number: `539`

## Transport: pencil moved, eraser added

- The pencil sits to the right of the play button in both the normal and
  edit-mode transports. A new eraser menu to the right of the scissors
  deletes the clip segment or the subtitle segment under the playhead,
  reusing the existing deletion commands; availability follows the new
  pure erase-action policy.

## Album open no longer stalls

- Opening a 28-minute video from Photos stalled 11.6 seconds before the
  timeline appeared: the whole metadata sweep ran serially on the main
  actor, including a synchronous timecode-track scan. The load is now
  staged — duration/fps/resolution apply immediately and show the
  timeline, the display-only remainder patches in afterwards off the
  main actor. Every frame-identity input stays bit-identical, and new
  `media_metadata_load_stage` events time each stage on device.

## Speaker recognition

- All-S1 collapse fixed: windows that never overlap a subtitle (music
  beds, interludes) no longer vote in clustering; a lab fixture that
  reproduced the collapse now resolves two speakers with perfect
  alternation. The 179→174 count change was gap-placeholder
  normalization, not data loss — logs now report real and gap rows
  separately.
- Recognition results and learned voice profiles persist inside the
  project bundle (fail-closed, manifest-last) and restore on reopen
  without re-running; manual assignments always win.
- Tapping a row's S1 badge opens a speaker picker popover; assignment
  changes timing, text and row count in no way, and records undo.

## Clip trim

- Trim drags magnet-snap to the playhead and to subtitle/cut boundaries
  with a zoom-invariant 10pt radius scaled by the magnet strength
  setting; the commit lands exactly where the ghost showed. Snap lookup
  counts and latencies are now real numbers in drag summaries.
- The selection highlight no longer covers the trim arrows, filename
  rail, or the seam ✕ — boxes paint above the waveform but below the
  strip.

## Waveform

- The cold decode leaves the E-core `.utility` tier
  (`AISS_WAVEFORM_DECODE_QOS_BOOST=0` reverts); measured 23× under
  contention with the parallel time-split decode, which now carries a
  serial-vs-parallel identical-output regression test. The loading
  placeholder shows "Loading waveform… NN%" from a lightweight
  progress stream on all three load paths.

## Subtitle timeline

- Segment boundary arrows show at every zoom level and hide only when
  the left/right pair would overlap (64pt geometry threshold); the
  dragged segment keeps its handles mid-trim.
- Below triangle zoom, segments no longer paint the aggregated
  background fill.
- Fast pans can no longer outrun the materialization window: the window
  prefetches 1.5 viewports plus a velocity lead in the pan direction
  and unions with the previous window, so segments stay continuously
  visible.

## Subtitle editor

- Dismissing any popup by tapping outside wiped the visible rows until
  a drag: the scroll driver re-attached to the popup's own scroll view
  (offset 0), and settings-cancel invalidated the viewport index on
  whole-settings identity. Sticky attach plus height-input-keyed
  invalidation keep rows painted through present/dismiss with zero
  blank frames.
- The time-tag popup returned: a half-frame rounding gap between the
  triangle-preset seed and the edit-gate threshold left fresh projects
  read-only; the gate now applies a 0.5% relative tolerance.

## Docs

- Product-behavior docs consolidated and refreshed; monetization doc
  now states the paid, ad-free reality. Reference-graph checked so no
  audit script lost an input.

## Deferred

- The whisper progressive interaction-gate deferral was held back: its
  drag-finish flush overwrote owner edits (guard test caught it). The
  work is preserved as a patch for a follow-up fix.
