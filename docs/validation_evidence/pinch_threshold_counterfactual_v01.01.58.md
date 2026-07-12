# Pinch threshold counterfactual — 01.01.58 (190)

Date: 2026-07-12  
Device: iPad Pro 12.9-inch (6th generation), iPadOS 26.5  
Installed app: `01.01.58 (190)`

## Scope

This build adds measurement only. The production pinch scale threshold remains
`2.0%`. Candidate crossing time is recorded only after the distance, centroid
dominance, and vertical-dominance pinch guards are all true.

## Results

- version validation: PASS.
- analyzer focused test: PASS.
- generic iOS build: PASS.
- `TimelineTrackpadGesturePolicyTests` on connected iPad: `49/49` PASS.
- `testPhysicalDeviceTrackpadMultiTouchPinchProof`: `1/1` PASS.
- current-session app version/build and XCUITest pinch evidence: PASS.

First-move-relative candidate crossings:

| Scale threshold | Crossing time |
| --- | ---: |
| 0.5% | 8.29ms |
| 1.0% | 50.01ms |
| 1.5% | 150.17ms |
| 2.0% | 158.55ms |

The actual production mode lock was `158.78ms` after first move and the first
preview followed `0.28ms` later. These numbers show classification, not visual
propagation, owns the delay for this gesture.

## Evidence paths

- `ios/Reports/TestResults/pinch-counterfactual-unit-ipad-190.xcresult`
- `ios/Reports/TestResults/pinch-counterfactual-pinch-ipad-190.xcresult`
- `ios/Reports/BetaDeviceTest/pinch-counterfactual-pinch-ipad-190/`
- `ios/Reports/Logs/pinch-counterfactual-generic-build-190.log`

## Boundary

XCUITest supplies the physical multi-touch pinch stream, but it is not the
owner's manual same-direction two-finger slice proof. Lowering the production
threshold requires explicit slice/noise ambiguity tests and a separately
versioned changed install.
