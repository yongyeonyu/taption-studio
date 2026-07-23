# Taption 01.04.24 (456)

- Release app version: `01.04.24`
- Document version: `01.04.24-ios`
- App build number: `456`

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

## Validation

- Version validation passes for `01.04.24 (456)`, and the connected iPad
  install, launch and installed-version readback all confirm that exact build.
- The focused simulator regression bundle passes `593/593` tests with no
  failures or skips, covering clip/subtitle edit models, timeline caches,
  gesture previews, retained playhead rendering, playback and project restore.
- The connected-iPad 30-minute, 1,000-subtitle performance matrix passes the
  `8.333 ms` 120 Hz p95 budget for subtitle boundary resize (`4.921 ms`),
  split (`7.302 ms`), overwrite (`6.035 ms`), one-row move (`5.058 ms`) and
  three-row move (`4.883 ms`). Single-sample maxima reached `19.52 ms` for
  resize and `13.40 ms` for one-row move, so this is a p95 pass rather than a
  zero-drop claim.
- The final connected-iPad 300-clip, 1,000-subtitle matrix passes the same p95
  budget for clip trim (`7.443 ms`), cut (`7.044 ms`), join (`8.309 ms`) and
  move (`6.939 ms`), including source-anchored crossing-subtitle split/remap.
- Connected-iPad AVPlayer playback over the same fixture advances from frame
  `0` to `474` during the requested 16 seconds with 1,000 parsed subtitles,
  zero reported anomalies and status `ok`.
- The final generic iOS build passes; existing Swift concurrency and
  deprecation diagnostics remain warnings rather than build failures.
- The final `01.04.24` connected-iPad warm-drag plan passes `44/44`
  zoom-button scales with the shipped retained spine enabled. Both directions
  preserve monotonic visible movement, zero blank ticks, exact release frames,
  centered and non-centered playback movement, zero mid-drag root selection
  publishes and at most one release root publish. Worst input-to-leaf p95 was
  `15.39 ms` against the two-frame `16.67 ms` gate; worst single sample was
  `20.06 ms`.
- The actual display interval p95 stayed below `9 ms` at 42 of 44 scales. The
  81% and 23% zoom-out scales measured `15.91 ms` and `15.40 ms`,
  respectively. Peak RSS was about `281 MB` and thermal state remained
  nominal. The app requested and reported a 120 Hz maximum, but this is not
  evidence of a zero-drop 120 Hz session.
- The same focused plan with retained spine forced off failed `44/44`, with
  repeated full canvas body evaluation and roughly one fully occupied CPU core.
  The device-test script now exercises the shipped spine-on default unless an
  explicit A/B override requests the legacy baseline.
- The dedicated physical-iPad XCUITest with five subtitles per clip previously
  passed `1/1`: trimming deleted the one fully removed caption, shifted the
  following clip's five captions and left a zero-frame clip gap. Two final
  `01.04.24` reruns timed out while CoreDevice enabled automation mode before
  the selector body ran, so current-build real-touch deletion remains open
  rather than being inferred from the earlier pass.
