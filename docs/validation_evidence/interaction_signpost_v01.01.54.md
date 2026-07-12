# Interaction signpost evidence — v01.01.54

- Date: 2026-07-12
- Device: iPad Pro 12.9-inch (6th generation)
- Installed app: `01.01.54 (186)`
- Test: `ScrubResponsivenessUITests/testTimelineScrubEmitsRealInteractionMetric`
- Result: `1/1` PASS
- Metric: `XCTOSSignpostMetric(com.taption.perf, interaction, scrub)`
- Analyzer unit tests: `4/4` PASS
- Metric/app-log analyzer: PASS

## Fixed-device measurements

| Metric | Measurements | Mean | Range |
| --- | --- | ---: | ---: |
| Frame rate | 44.96, 43.42, 43.88, 54.86, 51.55fps | 47.73fps | 43.42–54.86fps |
| Duration | 2.202, 2.211, 2.211, 2.206, 2.211s | 2.208s | 2.202–2.211s |
| Hitch count | 0, 0, 1, 5, 3 | 1.8 | 0–5 |
| Hitch ratio | 0, 0, 3.77, 18.90, 11.31ms/s | 6.80ms/s | 0–18.90ms/s |
| Hitch duration | 0, 0, 8.34, 41.69, 25.02ms | 15.01ms | 0–41.69ms |

- App JSONL recorded six paired scrub intervals (one warm-up plus five measured
  iterations), duration `2200.05–2211.50ms`, with no unmatched begin/end.
- Independent functional scrub test `1/1` PASS: six samples advanced
  monotonically `64 -> 94 -> 125 -> 156 -> 186 -> 217`, and the video-frame
  cross-check matched every sample.
- Xcode also emitted `Frame Count (scrub) = 0` for all iterations while it
  emitted nonzero frame-rate and hitch metrics. That field is retained in the
  xcresult but is not accepted as frame-count proof.
- This establishes the first fixed-device baseline. It does not set a release
  regression threshold until a later candidate provides repeated variance.
- The analyzer now supports optional mean thresholds. Re-analysis of this
  retained artifact passes `--minimum-frame-rate-mean 45` and
  `--maximum-hitch-ratio-mean 10` at `47.732fps` and `6.797ms/s`. These are
  provisional guardrails for repeat comparison, not a new device measurement
  or a universal hardware threshold.

## Excluded attempts

- `01.01.53 (185)` test function passed but custom metrics were empty because
  the first instrumentation patch covered `TimelineViewportCanvas`, while the
  test drove the actual `SubtitleGlobalCanvasView` owner.
- The first `186` retry failed before app launch with `Timed out while enabling
  automation mode`; it is a runner infrastructure failure, not a product
  failure. The isolated `186-r2` run is the accepted proof.

## Artifacts

- `ios/Reports/TestResults/interaction-scrub-metric-ipad-186-r2.xcresult`
- `ios/Reports/TestResults/scrub-responsiveness-ipad-186.xcresult`
- `ios/Reports/TestResults/interaction-scrub-metric-ipad-186-r2-metrics.json`
- `ios/Reports/BetaDeviceTest/interaction-scrub-metric-ipad-186-r2/analysis.json`
- `docs/handoff/screenshots/v01.01.54-ipad-scrub-signpost-metric.png`
