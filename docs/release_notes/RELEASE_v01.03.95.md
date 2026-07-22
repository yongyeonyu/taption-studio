# Taption 01.03.95 (427)

- Release app version: `01.03.95`
- Document version: `01.03.95-ios`
- App build number: `427`
- Bundle identifier: `com.taption.app`

## Scope

- Clean `main`-compatible USB iPad installation checkpoint carrying the PR20 D3
  retained-playhead scrub route, the bidirectional exact zoom-sweep benchmark,
  and now the integrated PR20 global-canvas overview selection-deferral intent.
- Root selection fan-out fix: during an intermediate global-canvas overview drag
  tick (`usesGlobalCanvasOverviewSeekThrottle == true`, `finished == false`) the
  playhead crosses hundreds of subtitle and NLE-clip boundaries.
  `scrubTimelineNavigation → previewTimelinePosition` (and any throttled `seek`)
  ran ahead of the existing `syncTimelineNavigationSelection` defer and still
  published root `@Published selectedSubtitleID` and `selectedNLEClipID` on every
  crossing, invalidating the whole editor tree. A single gesture-scoped flag now
  suppresses BOTH root selection publishes for the duration of each intermediate
  tick while the leaf playhead (`playTimePublisher`) keeps tracking every input;
  the release tick clears the flag so the final selection publishes exactly once.
  Detailed (non-overview) navigation and waveform scrub keep live selection, and
  a cancelled drag leaves no pending state.
- Single-release root video-state fix: a settled paused-seek time-observer update
  re-reported the exact frame the scrub release already committed, so an
  unguarded same-frame `videoState` write produced a second redundant root
  publish per release (device `root_publish_count == 2`). The paused-tick write
  is now equality-gated (matching `previewTimelinePosition`/`seek`), so a release
  commits at most one root video-state publish without changing the exact final
  seek or selection.
- The DEBUG-only D3 device harness now records, per scale, mid-drag selected
  subtitle/NLE-clip publish counts, the overview-deferred suppressed count, and
  the committed root-publish count. Acceptance fails closed unless both mid-drag
  selection publish counts are `0`, the suppressed count is `> 0` (proving the
  gate executed), and the committed root-publish count is `<= 1`.

## Verification

- Exact-head generic iOS build, simulator build-for-testing, connected USB iPad
  install/launch, and installed metadata readback are required before pushing
  this checkpoint.
- The bidirectional 22-step warm latency, ≥50% Canvas body-eval A/B reduction,
  the mid-scrub root-publish contract, the D3 root selection-publish contract,
  and the `<= 1` committed root-publish contract remain physical-device runtime
  gates owned by Dex; build/install proof does not close them.
- Runtime behavior and the open PR performance gates remain separate from
  build/install proof.
