# Taption 01.04.28 (460)

- Release app version: `01.04.28`
- Document version: `01.04.28-ios`
- App build number: `460`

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

- Version validation and the generic iOS build pass for `01.04.28 (460)`.
  Connected-iPad install, launch and installed-version readback confirm the
  same version and build.
- The local performance fixture check passes with a 30-minute video and exactly
  1,000 parsed SRT cues.
- The focused simulator regression bundle passes `200/200` tests with no
  failures or skips, covering diagnostics durability, scrub telemetry,
  selection deferral, viewport mapping, zoom policy and retained playback
  rendering.
- The focused source-anchored clip/subtitle synchronization suite passes
  `11/11` tests with no failures or skips. Its 30-minute, 300-clip,
  1,000-subtitle stable-ID trim case completes 12 exact remaps in `0.025 s`
  total on the iPad Pro 11-inch (M5) simulator test process.
- The full connected-iPad zoom-button sweep passes `44/44` scales. Worst warm
  input-to-leaf p95 is `4.66 ms` against the `8.333 ms` one-frame budget and
  worst max is `8.18 ms`. Every row disables fixed-center fallback, moves the
  retained playhead at least `512 px`, preserves monotonic motion with zero
  blank ticks, matches the exact release frame and publishes no selected
  subtitle, selected clip or root scrub state during the drag.
- Across all 44 stages, synchronous request-wall p95 improves from a
  `0.79 ms` median and `0.99 ms` worst value to `0.51/0.65 ms`. The worst
  one-off request falls from `16.33` to `2.33 ms`. At the former highest-cost
  `14%` stage, zoom-in p95/max changes from `0.88/16.33` to `0.56/0.57 ms`;
  zoom-out changes from `0.78/0.99` to `0.54/0.55 ms`.
- The connected-iPad `0%` zoom-in and zoom-out rows report input-to-leaf p95
  `4.61/4.66 ms`; their request-wall p95 values are `0.65/0.56 ms`.
- The display reports a `120` maximum FPS and nominal thermal state. Across the
  44 rows there are `44` inferred over-budget intervals, one per stage; worst
  display-interval p95/max are `8.37/16.53 ms`. Peak process CPU is `112.1%`
  and peak resident memory is `284.69 MiB`. CPU was intentionally not capped,
  thermal state remained nominal, and this evidence is not a continuous
  zero-drop 120 Hz claim.
- Connected-iPad AVPlayer playback over the same fixture advances from frame
  `0` to `474` during the requested 16 seconds with 1,000 parsed subtitles,
  zero reported anomalies and status `ok`.
- The physical-iPad zoomed waveform XCUITest passes `1/1`. An injected
  two-finger pinch leaves fit-to-view at viewport `0–54%`; six stepped drags
  advance monotonically through frames `31, 48, 64, 81, 97, 114`. Visible playhead X
  values `367.5, 549.5, 720.5, 902.5, 1074, 1255.5` track the corresponding
  touch X values `368.82, 546.4, 723.98, 901.56, 1079.14, 1256.72` within
  `5.14 px`. This physical-device automation uses the bundled playable fixture
  and is separate from both owner-finger proof and the 30-minute,
  1,000-subtitle performance proof above.
- The language catalog contains `1,175` editable entries; all have an English
  base, `758` have authored Korean, and every reserved language remains `N/A`
  for on-device automatic translation. Generator tests pass `10/10`, catalog
  drift/source-coverage checks pass, and focused localization/Help tests pass
  `61/61` with no failures or skips.
