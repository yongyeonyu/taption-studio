# Editor viewport windowing evidence — 2026-07-14

## Scope

- Device: connected iPad Pro 12.9-inch (6th generation), maximum refresh 120Hz.
- Fixture: 1,800 seconds, 1,000 SRT subtitles, 300 clip blocks, five
  triangle-to-maximum zoom samples.
- Baseline: `01.02.32 (264)`, windowing forced off, session
  `687FC48D-F17A-4329-8A57-4F640CA133B7`.
- Candidate: `01.02.33 (265)`, shipping windowing enabled plus cold-cache
  redundant-pass removal, session `AAD279D9-7CBB-49B5-8931-5175161D1696`.

## Same-device A/B

| Metric | Baseline | Candidate | Result |
| --- | ---: | ---: | ---: |
| Editor rows materialized | 2,000 | 75 | -96.25% |
| Timeline bodies at zoom 64/73/82/91/100% | 27/14/7/7/7 | 11/6/3/3/3 | candidate equals visible count |
| Cold timeline p50 | 13.323 ms | 11.978 ms | -10.09% |
| Cold timeline p95 | 13.793 ms | 12.090 ms | -12.35% |
| Cold timeline max | 15.037 ms | 12.739 ms | -15.28% |
| Boundary-drag p95 range | 4.159...4.427 ms | 5.069...5.336 ms | both under 8.33 ms |
| Maximum display refresh | 120Hz | 120Hz | held |

The materialization and cold-cache improvements are far outside the working
`2%` noise convention and the focused regressions are clean, so the structural
changes remain enabled. Cold p95 is still above the 120Hz `8.33 ms` target; that
residual is not closed or hidden. It is deferred to one bounded micro-optimization
batch over profiler top-N hot functions after the structural queue.

The candidate device workflow records one expected assertion failure only:
`interaction_performance_acceptance` for cold p95. All five zoom-specific drag,
clip-drag and touch-mapping records are `ok`.

## Code/test gates

- Viewport/layout/render-window/undo/predicted-touch/resource-governor/VAD/cut
  and timeline-row/frame-index/segment-index focused tests: PASS.
- `Scripts/validate_version.sh`: PASS for `01.02.33 (265)`.
- Generic iOS build: PASS.
- Release generic iOS build: PASS.
- Connected-iPad Debug build/install/launch: PASS.

## Artifacts

- Baseline:
  `ios/Reports/BetaDeviceTest/01.02.32-264-editor-windowing-ab-off-30m-1000/`
- Candidate:
  `ios/Reports/BetaDeviceTest/01.02.33-265-editor-windowing-final-30m-1000/`
- Focused tests:
  `ios/Reports/Logs/editor-windowing-focused-tests-01.02.33.log`
- Generic build:
  `ios/Reports/Logs/generic-build-01.02.33-265.log`
- Release build:
  `ios/Reports/Logs/release-build-01.02.33-265.log`
