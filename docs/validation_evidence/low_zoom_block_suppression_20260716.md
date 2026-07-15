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
- A targeted single-file CoreDevice copy recovered the same-build v290 A/B-on
  candidate from
  `Library/Caches/TaptionBetaDeviceTest/01.02.58-290-lowzoom-blocks-ab-fixture/lowzoom-blocks-ab-on-direct.jsonl`.
  Its `LZ1` recorded:
  - blocks visible: `false`;
  - Tier-A p95: `0.02 ms`;
  - Tier-B event-to-display-link input p95: `120.23 ms` (`-60.62%`);
  - Tier-B input max: `202.04 ms` (`-34.08%`);
  - frame-interval p95: `264.22 ms` (`-12.94%`);
  - dropped intervals: `45` (unchanged);
  - body evaluations: `379` (`-5.96%`);
  - longest stall: `317.31 ms` (`+4.12%`);
  - verdict: `OPEN`.
- Recovered-file metadata and the exact A/B comparison are preserved at
  `ios/Reports/BetaDeviceTest/01.02.58-290-lowzoom-blocks-ab-on-direct/recovered-lz1-summary.json`.
  The raw 70,428-byte device file had SHA-256
  `93493be0d0eb9beb5686b91281dd00e69b8f3cc8d56b05ba11b5d84eb565392f`.
- This demonstrates a material p95 improvement, not complete frame-health
  closure: dropped intervals did not improve and the longest stall regressed.
  The final-v293 runner JSON/PNG and Mac-side image review remain unavailable.
- A later v293 per-surface diagnostic rerun did not reach `LZ1`: the preceding
  physical XCTest install had reset the app data container, leaving only the
  new proof-log sentinel. The terminal row reports `media_file_exists=false`,
  `paired_subtitle_file_exists=false`, subtitle count `24` versus expected
  `1,000`, and no `LZ1` row. This is a fixture-precondition failure, not a
  product/performance failure; the 1.74 GB fixture was not restaged.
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
