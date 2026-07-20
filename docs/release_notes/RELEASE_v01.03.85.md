# Taption 01.03.85 (417)

- Release app version: `01.03.85`
- Document version: `01.03.85-ios`
- App build number: `417`
- Bundle identifier: `com.taption.app`

## Scope

- Reuse one frame projection across full-timeline extent, silence-row construction and both playback frame indices during a cold timeline-cache rebuild.
- Build frame-index ordering and latest-entry metadata during the existing entry pass instead of rescanning the full index.
- Skip the gap-overlap sweep when the source snapshot contains no silence rows while preserving overlap warnings for imported or progressively generated gap rows.
- Preserve subtitle ordering, fractional-frame quantization, silence-row identity, zoom thresholds, timeline geometry and all editing behavior.

## Benchmark contract

- Baseline and candidate use the same connected iPad Pro 12.9-inch (6th generation), 30-minute H.264 fixture, 1,000 captions and 300 NLE clips.
- The primary metric is the forced-cold `timelineDerivedState` p95 over 24 rebuilds, with per-stage attribution.
- The existing 0...100% viewport-window A/B, 50% low-zoom proxy and five-minute mixed-editing macro remain regression evidence, not substitutes for owner-visible touch feel.

## Validation

- Focused projection, fractional-FPS, playback-index and timing-splice tests:
  `36/36 PASS`.
- Full simulator `TaptionTests`: `3521 PASS / 0 FAIL / 8 SKIP`.
- Generic iOS build: PASS.
- Connected-iPad candidate forced-cold p95: `21.769 -> 14.983 ms`
  (`-31.2%`) on 24 rebuilds; both frame-index stages improved by about 59%.
- Connected-iPad device build/install/launch and installed-app readback:
  `com.taption.app 01.03.85 (417)` PASS.
- Detailed A/B: `docs/validation_evidence/timeline_projection_reuse_20260721.md`.
- No TestFlight archive or upload is included.
