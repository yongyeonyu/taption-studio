# Timeline cold-cache frame projection reuse — 2026-07-21

## Result

- Connected-iPad forced-cold timeline-cache p95 improved from `21.769 ms` to
  `14.983 ms` (`-31.2%`) on the same 30-minute / 1,000-caption / 300-clip
  fixture.
- The candidate reuses one caption-to-frame projection for timeline extent,
  silence-row construction and both playback indices. Frame-index ordering and
  latest-entry metadata are also classified during the existing entry pass.
- User-visible subtitle timing, silence rows, zoom thresholds, pan sensitivity,
  frame mapping and editing availability are unchanged.

## Same-device A/B

Device: iPad Pro 12.9-inch (6th generation), iPad14,6, 120 Hz.

| Cold stage p95 | 01.03.84 (416) | 01.03.85 (417) | Change |
| --- | ---: | ---: | ---: |
| Full profiled rebuild | 21.769 ms | 14.983 ms | -31.2% |
| Timeline rows | 5.630 ms | 4.082 ms | -27.5% |
| Overlap detection | 4.179 ms | 3.819 ms | -8.6% |
| Displayed frame index | 2.856 ms | 1.166 ms | -59.2% |
| Timeline frame index | 5.674 ms | 2.321 ms | -59.1% |
| Subtitle ID snapshot | 0.899 ms | 0.883 ms | -1.8% |

Raw evidence:

- Baseline: `ios/Reports/BetaDeviceTest/release-01.03.84-416-timeline-projection-baseline/baseline-beta-device-test.jsonl`
- Candidate: `ios/Reports/BetaDeviceTest/release-01.03.85-417-timeline-projection-candidate/candidate-beta-device-test.jsonl`

Both runs used 24 forced-cold rebuilds after the same media/SRT fixture passed
device-side size preflight (`1,865,556,934` video bytes and `94,893` subtitle
bytes).

## 0% / low-zoom interpretation

- At displayed 0%, the timeline content width equals the viewport width, so
  there is no horizontal pan distance. The owner-visible delay at that state is
  primarily project-open / full-timeline cold preparation rather than
  materialization-window churn; this batch directly reduces that cold cost.
- The existing pure 0...100% viewport A/B stayed stable: exact-visible window
  changes `275`, retained candidate changes `61`, coverage failures `0`, and
  candidate p95 approximately `0.0225 ms` in both runs.
- `LZ1` is a deliberately pessimistic root-publish proxy at displayed 50%, not
  the production leaf-store gesture path. Candidate input p95 changed
  `104.78 -> 109.49 ms`, dropped intervals `48 -> 49`, and body evaluations
  `352 -> 348`; this is not claimed as a low-zoom interaction improvement.
  Frame-interval p95 changed `176.51 -> 122.06 ms`, but owner-visible touch
  confirmation remains a separate gate.

## Validation boundary

- Focused projection/fractional-FPS/playback-index/timing-splice suite:
  `36/36 PASS` on the iPad Pro 11-inch (M5) simulator.
- The baseline full interaction run recorded all catalog rows through the
  five-minute `H1` macro, but the existing runner did not emit its terminal
  completion row after `H1`; the host closed it at timeout. The candidate was
  intentionally bounded after the cold/LZ1/window measurements and also closed
  at timeout. Neither timeout is reported as a product PASS.
- Full regression, generic build and final connected-iPad install/readback are
  recorded separately in the release closeout.
