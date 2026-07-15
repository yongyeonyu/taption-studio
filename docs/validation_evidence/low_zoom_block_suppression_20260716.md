# Low-zoom timeline block suppression — 2026-07-16

## Result

- `01.02.61 (293)` treats the displayed `0...50%` zoom range as a lightweight
  navigation overview. Subtitle blocks and NLE clip blocks, including their
  text, handles, highlights and hit geometry, are not materialized in that
  range.
- Ruler, waveform, fixed-center playhead, time/frame widgets and timeline
  navigation remain active. At displayed `51%` the read-only block surfaces
  return; the existing triangle-to-maximum editing gate remains unchanged.
- This batch does not restore playback-boundary root invalidation and does not
  change fixed-center playhead ownership.

## Implementation

- `TimelineZoomState` owns the logarithmic displayed-percent conversion used by
  the zoom label, render policy and device diagnostics.
- `SegmentTimelineLowZoomBlockVisibilityPolicy` hides blocks through displayed
  `50%` inclusive. `AISS_NLE_HIDE_LOW_ZOOM_BLOCKS=0` is a launch-frozen A/B
  escape hatch; the compiled default is enabled.
- `SubtitleFrameTrackBlockCollectionCache` returns one retained empty
  resolution before invoking the visible block builder. Retained spine
  segments and downstream static/dynamic block surfaces therefore receive an
  empty collection.
- `NLEClipStripBlockCacheOwner` returns before signature/cache work, and NLE
  trim-handle scrub exclusions are empty while the blocks are hidden.

## Physical baseline and proof boundary

- The connected-iPad `01.02.58 (290)` A/B baseline forced block suppression
  off on the real 1,800-second / 1,000-subtitle / 300-clip fixture. `LZ1` drove
  48 published viewport-offset inputs at displayed `50%` and recorded:
  - blocks visible: `true`;
  - Tier-A p95: `0.02 ms`;
  - Tier-B event-to-display-link input p95: `305.31 ms`;
  - dropped intervals: `45`;
  - body evaluations: `403`, top surface `timelineViewportCanvas`;
  - verdict: `OPEN`.
- Baseline artifact:
  `ios/Reports/BetaDeviceTest/01.02.58-290-lowzoom-blocks-ab-off-valid/lowzoom-blocks-ab-off-valid.jsonl`.
- The candidate runner launched and completed, but CoreDevice file service did
  not return its JSON/PNG from the large app container. No candidate Tier-B
  timing or Mac-side image review is claimed from that run.
- The deterministic candidate proof instead verifies the eliminated work
  directly: 10,000 hidden-zoom subtitle resolutions invoke the visible builder
  `0` times, and 10,000 hidden-zoom NLE clip resolutions perform cache rebuilds
  and cache hits `0/0`.

## Validation

- `Scripts/validate_version.sh`: PASS (`01.02.61`).
- `git diff --check`: PASS.
- Beta-device flag forwarding tests: `12/12 PASS`.
- Generic iOS app+test build-for-testing: PASS.
  Log: `ios/Reports/Logs/low-zoom-block-suppression-v293-generic-ios-build-for-testing.log`.
- Generic iOS Release build: PASS.
  Log: `ios/Reports/Logs/low-zoom-block-suppression-v293-generic-release.log`.
- Connected-iPad focused policy/cache suite: `107/107 PASS`, failures `0`,
  skipped `0`.
  Result: `ios/Reports/Logs/low-zoom-block-suppression-v293-focused-ipad.xcresult`.
- Connected-iPad install/launch/readback: PASS at `01.02.61 (293)` Debug.
- A generic x86_64 simulator attempt cannot link the bundled arm64-only codec
  slices. This is a simulator-architecture boundary; generic iOS and physical
  arm64 compilation both pass.

## Remaining visual gate

- On the installed iPad candidate, confirm with the representative project that
  subtitle/NLE blocks disappear throughout displayed `0...50%`, return at
  `51%`, and low-zoom finger dragging feels materially faster.
- Build/install, automated policy/cache proof and actual tactile/visual UX are
  separate facts. No TestFlight upload is claimed; the retained TestFlight
  checkpoint remains `01.02.31 (263)`, `VALID / INTERNAL_ONLY`.
