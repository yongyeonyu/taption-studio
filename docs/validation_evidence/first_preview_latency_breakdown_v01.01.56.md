# First-preview latency breakdown — v01.01.56

- Date: 2026-07-12
- Device: iPad Pro 12.9-inch (6th generation)
- Installed app: `01.01.56 (188)`
- Policy tests: `47/47` PASS
- Analyzer focused test: PASS
- XCUITest multi-touch pinch: `1/1` PASS
- Internal two-finger slice replay: `1/1` PASS

## XCUITest pinch (`ui_touch` / `physical_uikit_callback`)

| Stage | Time |
| --- | ---: |
| touch-down -> two-finger pending | 2.90ms |
| pending -> first move | 28.13ms |
| first move -> mode lock | 155.46ms |
| pending -> mode lock | 183.59ms |
| mode lock -> first preview | 0.29ms |
| first move -> first preview | 155.75ms |
| total touch-down -> first preview | 186.79ms |
| move -> visual p95 | 0.053ms |

The dominant stage is the `155.46ms` gesture-classification window between the
first delivered move and the pinch mode lock. Render/visual callback after lock
is `0.29ms`, so render scheduling is not the current first-preview bottleneck.

## Internal slice replay

- Explicit source: `xcui_internal_two_finger_slice_replay`.
- touch-down -> first preview: `0.64ms`.
- classification window: `0ms`.
- mode lock -> first preview: `0.58ms`.
- model commit count: `1`.

The replay proves the callback/model path but bypasses physical ambiguity and
must not be substituted for a manual same-direction two-finger slice.

## Decision boundary

- No gesture threshold is changed in this candidate.
- The next trace must record first-move and lock-time scale delta, distance
  delta and centroid translation to identify the last condition preventing the
  mode lock.
- A current-session owner/manual same-direction two-finger slice remains open.

## Artifacts

- `ios/Reports/TestResults/first-preview-breakdown-unit-ipad-188.xcresult`
- `ios/Reports/TestResults/first-preview-pinch-ipad-188.xcresult`
- `ios/Reports/BetaDeviceTest/first-preview-pinch-ipad-188/analysis.json`
- `ios/Reports/TestResults/first-preview-slice-replay-ipad-188.xcresult`
- `ios/Reports/BetaDeviceTest/first-preview-slice-replay-ipad-188/analysis.json`
- `docs/handoff/screenshots/v01.01.56-ipad-pinch-latency-breakdown.png`
