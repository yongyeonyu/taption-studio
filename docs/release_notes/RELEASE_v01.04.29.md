# Taption 01.04.29 (461)

- Release app version: `01.04.29`
- Document version: `01.04.29-ios`
- App build number: `461`

## Main-thread-free diagnostics during 120 Hz editing

- Moves automation-log JSON encoding, rotation checks and file writes off the
  main actor so diagnostics cannot consume a timeline gesture frame.
- Batches up to 16 adjacent records in memory and otherwise flushes within
  250 milliseconds, preserving event order, timestamps and session IDs while
  reducing append syscalls.
- Adds an explicit durability boundary before diagnostics-package export; unit
  and physical proof readers therefore see every record queued before export.
- Replaces two detailed JSON records for every intermediate scrub seek with one
  allocation-free in-memory counter and one bounded release summary. Exact
  release diagnostics remain detailed, ordered and durable.

## Direct-touch playhead at every zoom

- Maps a direct timeline touch to the exact visible frame and moves the
  retained playhead to that touch X at every zoom-button scale.
- Retires shipped fixed-center pan-as-scrub behavior. The legacy transform
  remains internal A/B-only and cannot activate in the default product path.
- Keeps the viewport transform stable during a one-finger scrub so content
  translation cannot visually substitute for the requested playhead movement.
- Preserves two-finger pan/zoom, exact release-frame commit and the retained
  display-linked AVPlayer playback path.
- Measures input-to-present latency from the current display presentation
  timestamp instead of the next refresh deadline, while retaining the next
  deadline for display-interval diagnostics.
- Extends the connected-iPad gate to every zoom scale in both directions:
  input-to-visible-playhead p95 must stay within `8.333 ms`, movement must be
  monotonic and fixed-center fallback must remain disabled.

## 120 Hz timeline and dense edit responsiveness

- Makes the connected-iPad-proven retained playhead layer the default for
  scrubbing and playback, avoiding whole-timeline SwiftUI invalidation on every
  display tick while preserving exact release frames and playback motion.
- Isolates pan and zoom interaction state to the timeline widgets that consume
  it, so unrelated player, menu and keyboard surfaces do not re-evaluate during
  timeline gestures.
- Reuses one bounded subtitle edit classification per commit and preserves
  already ordered subtitle arrays instead of rewriting all 1,000 cue indices.
- Commits subtitle split as one array publication and precomputes the dense
  multi-selection move order, snap candidates and cursor boundaries once when
  the drag starts instead of sorting roughly 2,000 timeline rows every tick.
- Keeps split and overwrite commits on bounded replacement ranges, defers
  advisory lint preparation past the release frame, and incrementally updates
  undo, progressive-recognition protection and unsaved markers.
- Reuses unchanged suffix frame projections and ID maps after count-changing
  subtitle edits, and removes duplicate displayed/row lookup dictionaries from
  the derived timeline cache.
- Bounds new overlap detection to the edited neighborhood when the prior
  document was overlap-free, while retaining the full sweep for existing
  conflicts.
- Builds one shared source-interval prefix index per clip lineage, so trim,
  cut, join and reorder do not rescan every preceding same-source clip for
  each subtitle.
- Reuses already ordered clip storage and sorts remapped subtitles in place,
  avoiding redundant array copies on clip edit commit.
- Skips the final subtitle sort when trim, cut or join already emitted rows in
  monotonic timeline order; clip reorder retains the exact existing sort
  fallback.
- Keeps clip-shortening commits off the lengthen-only neighbor/merge proposal
  path, and reuses already ordered same-track clip arrays in planner queries.
- Detects pure same-track clip reorder and maps each owned subtitle slice
  directly from the old clip ID to its new timeline start, bypassing the
  general source-lineage interval index while preserving split semantics.
- Uses the same direct clip-ID placement for stable-order trim/ripple commits,
  so a one-frame trim no longer rebuilds the 300-clip source-space index before
  remapping the 1,000-subtitle fixture.
- Indexes clip timeline/source intervals once per edit, caches source FPS
  normalization and reuses one exact rational frame rate for all 1,000 captions.
  Trim, cut, join and move remapping avoids 300-by-1,000 filtering, per-caption
  placement arrays and repeated frame-rate resolution.
- Extends the physical performance matrix with clip trim, cut, join and move
  cases over the 30-minute, 1,000-subtitle and 300-clip fixture.

## Gapless ripple clip trim and reorder

- Shortening or lengthening a selected clip ripples following clips without a
  timeline gap and keeps source-anchored subtitles and reused VAD ranges aligned.
- Supports same-track drag/drop clip reorder and preserves subtitle ownership,
  splitting subtitles that cross clip boundaries at the exact boundary so only
  each clip-owned slice moves with that clip.

## Editable screen language catalog

- Moves menus, buttons, status messages, accessibility copy and Help topics into
  screen-grouped JSON under the repository-root `Language/screens` folder.
- Keeps English and Korean side by side and reserves `jpn`, `spa`, `fra`, `deu`,
  `por`, `hin` and `zho` as editable three-letter language fields.
- Treats `N/A` as an automatic-translation request, never as visible UI: English
  appears immediately and Apple on-device translation is cached by language and
  catalog signature.
- Preserves runtime filename/count/error values with editable placeholders and
  fails the catalog check when a new AppUIStrings, SwiftUI literal or Help entry
  has not been added.

## Validation

- Version validation and the generic iOS build pass for `01.04.29 (461)`.
- The local performance fixture check passes with a 30-minute video and exactly
  1,000 parsed SRT cues.
- On the connected iPad Pro 12.9-inch (6th generation), iPadOS `26.5.2`, the
  focused source-anchored clip/subtitle synchronization suite passes `11/11`
  tests with no failures or skips. Its 30-minute, 300-clip, 1,000-subtitle
  stable-ID trim case completes 12 exact remaps in `0.043 s` total.
- The same physical iPad and candidate run the 30-minute interaction matrix.
  The clip calculation / next-display input values are: trim `5.36/7.19 ms`,
  cut `7.16/7.97 ms`, join `8.19/6.50 ms`, and move `6.59/8.24 ms`.
- The 44-stage zoom sweep preserves direct-touch playhead synchronization,
  monotonic movement, exact release frames and zero intermediate root-model
  publications at every scale. Worst warm p95 is `8.24 ms`, including `6.59 ms`
  at 0% zoom, against the `8.333 ms` one-frame budget.
- That interaction run is not an overall PASS: it reaches the 300-second host
  proof timeout before the workflow completion event. The sweep also records a
  `129.01 ms` worst one-off presentation delay and 22 max-budget failures.
  These remain active optimization evidence, not a continuous 120 Hz claim.
