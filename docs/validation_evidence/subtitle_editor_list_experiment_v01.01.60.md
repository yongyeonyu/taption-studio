# Subtitle editor List experiment — 01.01.60 (192)

Date: 2026-07-12  
Device: iPad Pro 12.9-inch (6th generation), iPadOS 26.5  
Installed measurement candidate: `01.01.60 (192)`

## Question

Can SwiftUI `List` replace the custom subtitle editor `LazyVStack` while
preserving large-project scroll, selection, inline edit, and keyboard focus?

## Experiment

- The prototype was gated to internal XCTest/beta-device sessions only.
- Public/default resolution stayed on `LazyVStack` (`5/5` policy tests PASS).
- A real 104-subtitle SRT was staged into the app container.
- Generic iOS build PASS.

## Result

- The List prototype custom scrollbar moved from the first rows to row 89.
- The first run used the default two-row fixture and was discarded as a fixture
  error.
- With the 104-row fixture, tapping the row container did not prove selection.
- The explicit nested selection button was reported non-hittable.
- A production `LazyVStack` control run also reported its nested selection
  button and subtitle text as non-hittable on this physical XCUITest surface.

The physical automation surface therefore could not prove selection/edit-focus
parity for either container. Because parity is a prerequisite, no performance
comparison or production adoption was justified. The prototype was rejected
and removed; production remains on the custom `LazyVStack`.

## Evidence paths

- `ios/Reports/TestResults/subtitle-list-prototype-policy-ipad-192.xcresult`
- `ios/Reports/TestResults/subtitle-list-prototype-parity-ipad-192.xcresult`
- `ios/Reports/TestResults/subtitle-lazy-baseline-parity-ipad-192.xcresult`
- `ios/Reports/BetaDeviceTest/subtitle-list-prototype-failure-ipad-192/`
- `ios/Reports/Logs/subtitle-list-prototype-generic-build-192.log`

## Decision

Rejected, fail-closed. This closes the reuse experiment without changing the
shipping row container. A future attempt needs a physical automation hit route
or owner/manual selection/edit proof before any performance benchmark matters.
