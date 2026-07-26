# Taption 01.05.29 (561)

- Release app version: `01.05.29`
- Document version: `01.05.29-ios`
- App build number: `561`

## Timeline surface navigation and subtitle movement

- One-finger pan and two-finger zoom now share the canonical fixed-center
  timeline projection when the gesture begins on the ruler, clip/waveform
  lane, subtitle lane or empty global canvas.
- A short drag on a subtitle body navigates the timeline. Holding the body for
  0.4 seconds before dragging moves the whole subtitle segment, with the
  existing preview-only update path and one undo/save commit on release.
- UIKit gesture arbitration makes the moving-finger pan wait for the held-body
  recognizer to fail, so navigation and subtitle movement cannot commit in the
  same touch sequence.
- The ruler once again receives the current cut-boundary model and editing
  state in both render paths. A real simulator drag moved exactly one saved
  boundary, and a long press on empty ruler space added a new boundary.
- Focused simulator evidence passed all ruler, clip, subtitle and global-canvas
  pan/pinch surfaces, 48 subtitle move/arbitration tests, and the live
  cut-boundary drag/add scenario. Connected-iPad touch proof remains a
  separate release gate.

## Cold Recent-project Photos request coalescing

- A cold Recent-project open could start the same Photos AVAsset preparation
  from the direct player, clip runtime and composition runtime before the
  short-lived memory cache was populated. Device logs showed two concurrent
  PhotoKit producers taking 182 ms and 88 ms for one source.
- Simultaneous loads for one canonical Photos identifier now share one
  in-flight producer. A failed producer is removed so the next owner request
  can retry normally; authorization and current Photos-asset existence remain
  checked by every caller.
- `photo_library_playback_asset_load` distinguishes `photo_kit`, `in_flight`
  and `memory_cache` reuse so cold/warm stage duration and invocation counts
  can be proven without recording the Photos identifier.
- Three clean-source same-device cold Recent-project launches each issued
  exactly one PhotoKit producer (175.211–179.943 ms), one in-flight reuse
  (83.142–175.471 ms) and one later memory-cache reuse (2.828–2.886 ms).
  The interactive shell appeared in 91–94 ms, media attach took 12–14 ms and
  the complete open took 716–811 ms.
- A Home/Recent open has no project-browser dismissal stage. The timing gate
  now records that explicit `not_presented` event without applying the
  browser-only 40 ms budget; all other stage and ordering gates remain
  fail-closed.

## Project-browser Photos asset reuse

- The ten-frame project-card thumbnail strip and project-open playback now
  share the exact resolved Photos `AVAsset` handle instead of issuing a second
  PhotoKit request after the thumbnails are already visible.
- The bridge is bounded to eight entries and 120 seconds through `NSCache`, so
  iOS can discard it immediately under memory pressure. Authorization and
  current Photos-asset existence are still checked before every reuse.
- `photo_library_playback_asset_load` records authorization, Photos lookup,
  resource lookup, asset preparation, total time and cache-hit state without
  persisting the Photos identifier.
- On the physical iPad Pro 12.9-inch (6th generation), all nine runtime
  playback-asset requests after three project-card taps hit the shared handle
  and completed in 2.408–3.727 ms. The same opens reached the interactive
  shell in 77/66/70 ms and completed with the player attached in
  442/827/471 ms; all passed the Photos-backed 180 ms shell and 1,200 ms
  complete-open budgets.

## 50% timeline drag 240 Hz path

- The exact displayed 50% zoom scale of the retained `How-to-Filter...`
  project keeps the complete subtitle, clip, waveform and magnetic-snap data
  in memory, including immutable frame indexes prepared at project open and
  refreshed at touch-down.
- GPU-backed subtitle fill/text surfaces use a bounded current-window,
  continuity and velocity-prefetch cache. An experiment that materialized all
  648 subtitle surfaces at once was rejected after the first physical drag
  regressed to 575.6 ms p95; the second warm drag was 2.52 ms p95, proving
  cold surface faulting rather than data lookup was the bottleneck.
- Touch-down prewarms the immutable subtitle-frame, clip and magnetic-snap
  indexes. Waveform peaks, clip ranges, subtitle timing/text and segment
  geometry remain in memory for the gesture; intermediate samples are
  preview-only and the root selection commits once on release.
- Fixed-center navigation no longer republishes the same viewport through the
  SwiftUI root on every input sample. The video subtitle, subtitle-editor
  highlight, timeline highlight and playhead badge still receive the exact
  project frame through retained leaf transactions on every sample.
- Full-document surface residency is disabled in production and remains only
  as an environment-gated A/B seam. This prevents one root update from
  touching hundreds of off-screen text surfaces while preserving immediate
  access to the complete semantic timeline in memory.
- The p95 interaction budget is explicitly 240 Hz (`4.166 ms`). A physical-device
  XCUI gate selects the exact logarithmic 0%, 50% and 100% scales and records
  real trackpad touch-to-visual p50/p95/max measurements on the named project.
- Fit/low zoom no longer publishes a SwiftUI offset through the complete
  waveform and subtitle lane trees on every input frame. Those bounded lanes
  are hosted once and translated by the retained render clock through direct
  `CALayer.transform` mutation; enlarged timelines keep the existing
  three-viewport resident window so GPU surface size remains bounded.
- The moving 30-point touch indicator is now a reusable GPU-backed
  `CAShapeLayer` owned by the UIKit touch surface. Its position and theme
  colors update inside disabled-action layer transactions, so a drag no
  longer publishes the indicator through `TimelineTrackpadView` SwiftUI state.
  Drag summaries report the layer-update count and prove the removed SwiftUI
  publish count independently.
- Build-560 physical-iPad A/B waited for all 162,488 cached waveform peaks
  before each drag. At the requested exact 50% scale, forward/return
  touch-to-visual p95 was 1.933/1.924 ms and the corresponding maxima were
  7.349/2.815 ms. Both p95 values passed the 4.167 ms processing budget and
  every 50% sample stayed below one 8.333 ms physical display frame.
- The same 50% drags changed the touch-indicator path from 33/36 SwiftUI
  publishes in the clean build-559 control to 0/0 in build 560, while the
  retained `CAShapeLayer` handled 39/42 position updates. Callback work stayed
  in budget; the 119–169 ms gaps between some callbacks reflect the physical
  XCUI driver's sparse event-delivery cadence and are not counted as app
  processing time. No pending re-entry, render-packet rebuild or snap-index
  lookup occurred during either drag.
- The 0%, 50% and 100% screenshots show the waveform, two clips, timed
  subtitle blocks and internal subtitle text still painted after the frame
  movement. The selected editor row, video subtitle overlay and fixed-center
  playhead agree on the current frame.
- On iPad Pro 12.9-inch (6th generation), two build-547 baseline sweeps measured
  exact-50% p95 values of 2.03/1.96 ms and 2.12/2.08 ms for the forward/return
  drags. All four p95 values stayed inside the 4.166 ms input-processing
  budget. The corresponding maxima were 4.181/3.973 ms and 4.500/3.731 ms:
  the two forward sweeps had one isolated sample 0.014 ms and 0.333 ms above
  the p95 budget, but remained below both the 8.333 ms physical-display frame
  and the 33.333 ms visible-stall gate. No render packet rebuilt during either
  drag.
- The current runs kept 643 source subtitles, 648 projected timeline rows, two
  clips and 162,488 waveform peaks resident. The immutable editing indexes
  prewarmed in 1.66 ms, the saved waveform hit its eight-level project cache,
  and only 37 nearby subtitle surfaces were materialized at 50%.

## Device and video-player volume synchronization

- The video-side volume rail now follows the device output volume as its
  single source of truth. Hardware-button changes immediately update the rail.
- Rebuilding the NLE composition no longer replaces the rail's current device
  volume with a new AVPlayer's default 100% value.
- AVPlayer stays at unity gain while the rail changes system output volume,
  removing the previous double attenuation from applying the same percentage
  at both audio stages.

## Timeline trackpad boundary stalls

- On the 28-minute, 643-subtitle physical-iPad project, slow drags were
  input-fast but main-thread blocked: touch-to-visual work stayed in the
  single-digit millisecond range while unattributed busy gaps reached 1.67
  seconds exactly when the playhead crossed subtitle boundaries. Silent gaps
  stayed fast because they did not repeatedly publish a new root selection.
- Intermediate timeline-navigation frames now hand the exact subtitle, text
  and highlight to the video overlay, subtitle editor, timeline strip and
  playhead badge through a leaf visual transaction. The root selection commits
  once on release, so boundary crossings no longer rebuild the whole editor.
- Low-zoom full-document materialization is now used only when its raster width
  fits the bounded resident policy and cache shedding is inactive. Larger or
  editing-scale timelines keep the continuous viewport/prefetch window.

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
- Removed 11 dated validation artifacts from `docs/`; active generators
  now write under `ios/Reports/ValidationEvidence`, and the physical-device
  performance record moved from the repository root to `docs/benchmarking.md`.
- Removed completed waveform persistence, timeline sidecar, base clip-editing
  and bounded viewport items from the unfinished-work queue.

## Imported AISS project subtitle backup

- Saving an imported `.aissproj` writes only its editable `final.srt`, even
  when the imported desktop project has attached video.
- Before overwrite, the previous final track is copied to the sibling
  `자막백업` folder as a collision-safe timestamped SRT. Recognition/STT
  reference tracks remain untouched.
- A backup failure cancels the overwrite and opens the normal SRT Save As
  fallback. A subsequent write failure restores the backup atomically; logs
  contain only short filenames and the recovery route.

## Project and waveform restore correctness

- Native FCPXML/FCP bundle saves once again use the complete project-package
  writer. The `final.srt`-only backup route is limited to sessions imported
  from `.aissproj`, so native timelines no longer lose their package payload.
- When media metadata has not resolved beyond the one-frame placeholder,
  restored waveform duration now comes from the saved/extracted waveform
  result instead of being truncated to one frame. Reopening a project can
  therefore reuse its full cached waveform without a false re-analysis.

## Release contract audits

- Removed the obsolete iPhone-HOLD and future-device audits after the public
  contract changed to shared iPad+iPhone behavior. The active device audit now
  checks both target families, both orientation surfaces, compatible-device
  wording and App Store copy together.
- Paid-upfront/no-ad policy literals now live beside `ProductManager` and are
  consumed by the public root surface. Generated legal/account evidence that
  is absent from a clean checkout fails closed rather than throwing or being
  treated as current proof.

## Deferred

- The whisper progressive interaction-gate deferral was held back: its
  drag-finish flush overwrote owner edits (guard test caught it). The
  work is preserved as a patch for a follow-up fix.
