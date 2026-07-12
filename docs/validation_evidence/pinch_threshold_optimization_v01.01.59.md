# Pinch threshold optimization — 01.01.59 (191)

Date: 2026-07-12  
Device: iPad Pro 12.9-inch (6th generation), iPadOS 26.5  
Installed app: `01.01.59 (191)`

## Change

The production two-finger pinch scale threshold changed from `2.0%` to `0.5%`.
The `2.5pt` minimum distance, centroid-dominance, and vertical-dominance guards
are unchanged, and vertical slice classification still runs first.

## Validation

- version validation: PASS.
- generic iOS build: PASS.
- connected-iPad gesture policy tests: `52/52` PASS.
- physical-multitouch pinch XCUITest: `1/1` PASS.
- deterministic two-finger slice replay: `1/1` PASS.
- installed app version/build check: PASS.

The policy suite includes three explicit ambiguity boundaries:

- a `0.5125%` scale change with all dominance guards true locks pinch;
- a `0.75%` distance change with significant centroid drift stays pending;
- a `0.5%` distance change during dominant vertical motion remains slice.

## Timing

| Metric | Build 190 | Build 191 | Change |
| --- | ---: | ---: | ---: |
| Touch down to first preview | 186.23ms | 40.55ms | -78.2% |
| First move to mode lock | 158.78ms | 10.45ms | -93.4% |
| Mode lock to first preview | 0.28ms | 0.12ms | -57.1% |

Build 191's touch-down-to-pending and pending-to-first-move intervals were
`1.78ms` and `28.24ms`. The remaining first-preview time is primarily input
arrival/arbitration rather than post-lock rendering.

## Evidence paths

- `ios/Reports/TestResults/pinch-threshold-unit-ipad-191.xcresult`
- `ios/Reports/TestResults/pinch-threshold-gesture-ipad-191.xcresult`
- `ios/Reports/TestResults/pinch-threshold-pinch-ipad-191.xcresult`
- `ios/Reports/BetaDeviceTest/pinch-threshold-slice-ipad-191/`
- `ios/Reports/BetaDeviceTest/pinch-threshold-pinch-ipad-191/`
- `ios/Reports/Logs/pinch-threshold-generic-build-191.log`

## Proof boundary

The pinch test uses an actual XCUITest multi-touch stream on the connected iPad.
The slice proof is a deterministic in-app replay. Neither replaces the owner's
manual same-direction physical two-finger slice/feel gate.
