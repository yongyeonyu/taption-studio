# Two-finger decision trace — v01.01.57

- Date: 2026-07-12
- Device: iPad Pro 12.9-inch (6th generation)
- Installed app: `01.01.57 (189)`
- Policy tests: `49/49` PASS
- Analyzer focused test: PASS
- XCUITest multi-touch pinch: `1/1` PASS
- Threshold changes: none

## Current-session pinch decision

The analyzer selected session `D7A924F7-6739-4D59-B7FE-B6055B2D43C8` and
reported no failures.

| Condition | First delivered decision | Locked decision |
| --- | ---: | ---: |
| decision | pending | pinch |
| scale delta | 0.376% | 2.045% |
| distance delta | 2.97pt | 16.12pt |
| pinch scale condition | **false** | true |
| pinch distance condition | true | true |
| centroid dominance | true | true |
| vertical dominance | true | true |

- Decision samples before/including lock: `17`.
- First-move -> mode-lock classification window: `153.39ms`.
- Mode-lock -> first preview: `1.16ms`.
- The only first-decision blocking condition was `pinch_scale_met`.

## Conclusion and next gate

The current `2%` scale threshold is the last condition keeping this XCUITest
pinch pending. The absolute distance and both dominance guards already pass at
the first delivered decision. No threshold is changed yet because the trace
does not contain counterfactual crossing times for `0.5/1.0/1.5%`, and the
owner/manual same-direction gesture remains unavailable.

## Artifacts

- `ios/Reports/TestResults/two-finger-decision-unit-ipad-189.xcresult`
- `ios/Reports/TestResults/two-finger-decision-pinch-ipad-189.xcresult`
- `ios/Reports/BetaDeviceTest/two-finger-decision-pinch-ipad-189/input.jsonl`
- `ios/Reports/BetaDeviceTest/two-finger-decision-pinch-ipad-189/analysis.json`
