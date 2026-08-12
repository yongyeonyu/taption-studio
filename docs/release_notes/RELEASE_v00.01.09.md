# Taption 00.01.09 (110)

- Release app version: `00.01.09`
- Document version: `00.01.09-ios`
- App build number: `110`
- Engine contract: `01.09.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntimeV1_1`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`

## Changes

- Retains frame-domain timeline presentation rows in the derived cache and
  patches only the edited neighborhood for split, merge, delete, silence-add,
  timing and text commits instead of requantizing every subtitle row.
- Reuses already ordered subtitle presentation rows without a second full sort
  and reconciles only currently resident retained nodes on a committed edit.
- Moves whole-document committed-snapshot diagnostics and retained-text audits
  out of the synchronous input callback while preserving immediate visible
  publication and post-callback evidence.
- Gives split, merge, delete and silence-add commits exact bounded cache/history
  ranges, and measures undo as one operation instead of including its setup.
- Replaces per-input-frame waveform, clip-boundary and cut-candidate
  fingerprint scans with mutation-owned revision counters.
- Caches the NLE timeline end frame when clips change instead of scanning every
  clip during navigation and global-canvas input updates.
- Reuses the drag-session maximum frame and snap result during subtitle-boundary
  adjustment, avoiding duplicate full-range and snap-candidate scans.
- Resolves overwrite proposals from the sparse boundary adjustment and adjacent
  rows instead of materializing and rescanning every subtitle on each drag tick.
- Removes duplicate clip-selection synchronization during navigation previews.
- Defers the redundant retained-host render for intermediate timeline and
  global-canvas input frames; the same callback's render clock still publishes
  every visible frame and final input continues to settle immediately.
- Keeps full active-subtitle, retained-text, waveform-frame and playhead
  diagnostic payload construction outside intermediate input transactions while
  retaining idle, final-batch and forced lifecycle evidence.
- Reuses the exact live-surface presentation state for the matching AVPlayer
  seek instead of recalculating the same frame envelope and subtitle projection
  twice in one input callback.
- Moves release-only scrub diagnostic packet construction behind the final
  visible frame, selection and retained-surface commit.
- Reuses one uptime sample and one mounted video-preview lane registration per
  scrub request while preserving the exact requested-frame evidence.
- Moves scrub decoder arbitration, active-seek cancellation and terminal reuse
  decisions onto the existing serial submission queue. The input callback no
  longer waits on the lock shared with AVPlayer completion bookkeeping, while
  latest-frame coalescing and exact release ordering remain unchanged.
- Adds launch-gated scalar stage attribution for the physical D2/D3/D4 budget
  lane without per-input logging, locks or diagnostic dictionaries.
- Batches waveform columns into one inactive path and one playhead path per
  frame instead of resolving a theme color and issuing a fill for every column.
- Retains the device-pixel waveform geometry path across live input frames and
  changes the active clip color with clipped fills instead of rebuilding every
  column rectangle.
- Caches merge-eligible clip seam frames at clip-index construction and uses a
  binary search during playhead updates instead of rescanning every clip.
- Retains the complete playhead clip index across view evaluations until the
  clip snapshot changes.
- Reuses the resident subtitle frame index for scrub-release selection instead
  of sorting and projecting the entire subtitle document on the terminal input
  frame.
- Narrows low-zoom density-strip subtitle presentation from the entire visible
  document to the exact playhead overlap while preserving live replacement
  blocks and the document-owned density texture.
- Removes a playhead-marker transaction subscription whose localized subtitle
  state was never read by its view.
- Coalesces each video subtitle boundary transaction into one equatable visible
  state update and retains the terminal value until the canonical input catches
  up, avoiding duplicate boundary invalidation and release clearing.
- Paints retained subtitle-editor focus directly on the old and new visible
  cells instead of entering UICollectionView selection bookkeeping, while
  offscreen cells continue to derive focus from the canonical active ID.
- Removes scrub-frame-only stage timing and normal-mode exposure-mask work from
  the subtitle editor; playback diagnostics and edit-mode masking remain intact.
- Separates the retained subtitle editor's row background, focus chrome and
  focus-dependent controls from its static time, text and marker drawing. A
  boundary focus change no longer redraws the entire subtitle row.
- Keeps derived silence-row boundaries available to multi-selection magnets and
  cursor feedback, but removes those presentation-only rows from collision
  packing. A local selection move now publishes only the selected real subtitle
  rows unless it actually displaces another real subtitle.
- Adds launch-gated fixed-slot stage attribution for physical multi-selection
  movement, separating policy, snap/pause, cursor, live publication,
  presentation-state and diagnostic costs without input-frame logging or locks.
- Prepares multi-selection movement with the complete editable-timeline frame
  range at gesture start. Projects whose edit timeline is longer than the
  currently presented video no longer reject that prepared context and repeat
  whole-document policy, snap and cursor scans on every input frame.
- Retains the persistent subtitle-index high-water mark in the warm frame index
  so a split does not rescan all captions before its one document commit.
- Replaces structural middle edits in the retained subtitle array with one
  exact range splice and retains the cached document extent when an untouched,
  non-overlapping suffix proves it cannot change. This removes two full
  1,000-caption passes from split and covered-subtitle overwrite commits.
- Shifts the retained frame index's count-changing UUID offsets in one dense
  table pass and reuses unchanged suffix entries, avoiding a second UUID hash
  update for every subtitle after a split or delete.
- Builds a split subtitle document once at its final capacity and reuses the
  left-side text normalization when both outputs retain the same text, removing
  a second 1,000-caption tail move and redundant string work from the input
  callback.
- Allocates count-changing frame-index results at their final size before
  copying retained prefixes, and builds overwrite-delete documents once at
  their final capacity instead of copying and shifting the same dense prefix
  and suffix twice.
- Resolves the split frame-rate conversion once per edit and reuses already
  normalized single-line split text while keeping document, selection, undo
  and save visibility immediate.
- Enqueues the canonical committed-presentation diagnostic directly to the
  background logger in publication order instead of leaving MainActor tasks
  that can wake during a later input frame. The split callback no longer emits
  a redundant second diagnostic, and high-frequency boundary overwrite logs
  keep their behavior fields without duplicate ID-list payloads.
- Preallocates the bounded subtitle undo/redo stacks, retains their capacity
  across resets, and trims a full stack before append so input callbacks do not
  intermittently grow and copy history storage.
- Builds the bounded unsaved-change UUID set directly at final capacity instead
  of allocating temporary mapped arrays during split, merge and delete commits.
- Updates structural-edit dirty state by walking its exact before/after splice
  directly, avoiding temporary UUID sets, dictionaries and filtered arrays.
- Allocates count-changing canonical, timeline-row and retained-presentation
  arrays at their final sizes, eliminating duplicate full-buffer growth copies
  during middle split and covered-subtitle delete commits.
- Releases the split builder's second full-document reference immediately after
  commit and registers undo/dirty state from the exact two-row replacement.
- Makes the physical subtitle-commit p95 lane use 24 samples and restores its
  clean dirty-state fixture outside timing, preventing vanished split UUIDs
  from accumulating across synthetic document resets.
- Drains each synthetic full-document reset before timing the following
  discrete commit, so setup-only SwiftUI reconciliation is not charged to the
  split/delete input callback.
- Keeps bounded retained-surface replacement eligible when only an adjacent
  unsaved-change text tone differs, avoiding a full 2,000-row presentation
  rebuild while preserving the tone until its owning UI transaction.

## Evidence status

- The pre-change USB-connected iPad Pro 12.9-inch (6th generation), iPadOS
  26.5.2 (`23F84`), exceeded the 4.167 ms 240 Hz budget in boundary drag,
  timeline navigation, global-canvas navigation, scrub release and
  edit-boundary scenarios.
- Candidate `00.00.77 (78)` improved timeline-navigation E1 from 7.29 ms to
  0.80 ms p95 and E4 from 7.31 ms to 0.80 ms p95. Detailed navigation D2,
  global-canvas D3 and release D4 remained above budget at 6.84, 6.57 and
  7.82 ms p95.
- Candidate `00.00.78 (79)` moved full active-subtitle and retained-text audits
  off intermediate input. D2, D3 and D4 remained above budget at 6.28, 6.99
  and 7.48 ms p95; its device log showed waveform-frame and playhead diagnostic
  construction still repeated inside the same input transaction.
- The source before the final diagnostic-path change passed the focused
  simulator selection 134/134 with zero failures or skips.
- Candidate base revision: `beeb16f7eb32ad379992601d330f68e6f2b1785c`.
  This is an uncommitted owner-requested physical-test candidate and must read
  back with dirty build provenance before attribution to this source state.
- Candidate `00.00.80 (81)` kept D2, D3 and D4 above the 4.167 ms Tier-A
  budget at 6.32, 7.13 and 7.75 ms p95. A same-build diagnostic A/B that
  suppressed every active-subtitle surface subscriber improved them by only
  0.26, 0.65 and 0.76 ms, ruling that fan-out out as the primary bottleneck.
- Candidate `00.00.81 (82)` was built, installed and read back on the connected
  iPad. Its D2, D3 and D4 Tier-A results were 6.74, 6.30 and 7.51 ms p95,
  confirming that retained-frame reuse alone did not meet the 4.167 ms budget.
- Candidate `00.00.82 (83)` kept D2, D3 and D4 above budget at 6.48, 7.16 and
  8.20 ms p95. Deferring decoder submission to a later main turn did not help
  and was removed before this candidate.
- Candidate `00.00.83 (84)` stage attribution found the live timeline surface
  to be the remaining D2/D3 bottleneck. A physical Time Profiler sample traced
  the dominant work to per-column waveform fills and repeated merge-eligible
  clip-seam scans.
- Candidate `00.00.84 (85)` improved D2 to 5.03 ms and D3 to 6.68 ms p95 in
  the first physical pass, but repeat measurements still exceeded the Tier-A
  budget. A second Time Profiler sample isolated retained waveform geometry,
  clip-index rebuilding and terminal subtitle selection as the remaining work.
- Candidate `00.00.85 (86)` physical stage attribution measured D2 at 4.98 ms,
  D3 at 5.58 ms and D4 at 5.39 ms p95. A same-build subscriber A/B reduced D2
  to 3.37 ms and D4 to 1.24 ms while D3 remained 6.43 ms, isolating D2/D4 to
  boundary subscriber work and D3 to the retained global-canvas surface.
- Candidate `00.00.86 (87)` was built, installed, launched and read back on the
  USB-connected iPad. Its first physical matrix measured D2 at 5.47 ms and D3
  at 4.88 ms p95. A same-build run suppressing only the subtitle-editor visual
  subscriber reduced D2 to 3.90 ms and D3 to 3.50 ms, isolating the remaining
  continuous-navigation overrun to that retained editor surface.
- Candidate `00.00.87 (88)` was built, installed, launched and read back on the
  USB-connected iPad. D2 improved to 4.10 ms p95 and A2 to 4.16 ms, while D3
  still exceeded the Tier-A budget at 4.86 ms p95. Stage attribution and Time
  Profiler evidence identified full subtitle-row redraw on each focus boundary.
- Candidate `00.00.88 (89)` was built, installed, launched and read back on the
  USB-connected iPad. Its first physical matrix kept D1, D2, D3 and D4 within
  the 4.167 ms Tier-A p95 budget at 1.92, 3.58, 3.78 and 2.48 ms. The same run
  exposed multi-selection move E9 at 22.38 ms p95 because derived silence rows
  were being packed as persistent collision units.
- Candidate `00.00.89 (90)` was built, installed, launched and read back on the
  USB-connected iPad. Excluding derived silence rows reduced E9 from 22.38 to
  19.85 ms p95 and limited its final sparse preview to 9 ranges, but it remained
  above the 4.167 ms budget. The timed session was stopped before its five-minute
  macro after preserving the E9 result; an older installed app process was also
  found and terminated before the next measurement.
- Candidate `00.00.90 (91)` stage attribution isolated E9's 21.94 ms p95 to
  three repeated whole-document paths: policy 7.86 ms, snap/pause 7.87 ms and
  cursor 6.16 ms. Its gesture-begin cache used the 600-second presentation
  length while updates used the 1,800-second editable timeline, so the prepared
  context was rejected on every sample.
- Candidate `00.00.91 (92)` passed the serialized device build after retrying
  without the index store when the first run exhausted the host disk. USB
  install and installed-app readback both report `00.00.91 (92)` for
  `com.taption.studio`.
- On the USB-connected iPad, E9 multi-selection movement improved from
  21.94 ms to 0.25 ms p95 (24 samples). Fixed-slot attribution measured policy
  0.03 ms, snap/pause 0.02 ms, cursor 0.00 ms and live publication 0.19 ms
  p95. The paired S5 three-row subtitle-move lane measured 0.2321 ms p95.
- A clean-process repeat with 1,000 subtitles and 300 clips kept all continuous
  drag input callbacks inside the 4.167 ms 240 Hz input budget: D1 0.98 ms,
  D2 3.95 ms, D3 3.55 ms, D4 1.54 ms, E3 1.98 ms, E4 0.79 ms and E9 0.25 ms
  p95. D3's live-surface stage was 3.51 ms p95 over 36 samples.
- Candidate `00.01.08 (109)` reproduced the remaining discrete subtitle-commit
  overrun on the USB-connected iPad. Its 24-sample S2 split and S3 covered-row
  overwrite p95 values were 4.89 ms and 5.98 ms; retained-surface publication
  accounted for 2.78 ms and 2.86 ms because an independent warning text tone
  rejected the otherwise exact bounded replacement anchors.
- Candidate `00.01.09 (110)` passed the serialized device build, signature
  verification, USB install and installed-app readback. Two independent
  physical-device runs, each with 24 samples per scenario, kept all five
  subtitle edit/move lanes within the 4.167 ms input budget: pass 1 measured
  S1-S5 at 1.19, 3.13, 4.12, 2.21 and 0.25 ms p95; pass 2 measured 0.99,
  3.72, 4.00, 2.17 and 0.24 ms p95. Both acceptance assertions completed with
  zero failures.
- The second `110` device session recorded 48/48 split/reset replacement
  packets on the bounded document path, with zero full-rebuild fallbacks and a
  retained-surface apply p95 of 0.89 ms. The test source includes anchor-tone
  and flat-geometry regressions; the full simulator test module could not
  finish on this host because its build output exhausted the remaining disk
  space (`No space left on device`) after the app device build had succeeded.
- The separate global-drag zoom sweep remains unsuitable as a 240 Hz input
  verdict: it waits for a retained generation at the physical display boundary
  after every input while this device reports a 120 Hz maximum refresh rate.
  Suppressing every visual-transaction-bus subscriber did not improve that
  sweep (43/44 request-wall scales still exceeded 4.167 ms), ruling out the bus
  as its cause. Its fixed-center movement check also expects nonzero screen-X
  motion while separately confirming fixed-center X and content translation.
  These display-boundary and contradictory geometry assertions are not promoted
  to a continuous-input regression.
- Real UIKit touch automation remains a separate gate; the prior attempt stopped
  at the device UI-automation passcode prompt before the selector executed.
- Archive, TestFlight/App Store upload and processing are not requested for this
  candidate and remain unproved.
- Public-release blockers in `docs/planning_queue/ACTION_ITEMS.md` remain open.
