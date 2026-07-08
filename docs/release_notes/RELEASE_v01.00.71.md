# RELEASE v01.00.71

Release date: 2026-07-08
Phase: IOS_EDITOR_RELEASE_V01_00_71
Base branch: `main`
Immediately previous release: `v01.00.70`
Release app version: `01.00.71`
Document version: `01.00.71-ios`
App build number: `128`

## Summary

v01.00.71 packages the final device-free closeout for the low-zoom render core
and hardens the newly landed Canvas/focus-LOD policies before the next device
proof lane.

## Changes

### Low-Zoom Render Core
- Keeps the landed #6 pure render levers on main: analytic frame-X lookup,
  static surface coalescing, transform-decoupled surface projection,
  quantization, low-zoom block coalescing, Canvas fill draw planning, and
  text focus-LOD.
- Hardens low-zoom block coalescing so separated same-kind blocks do not merge
  across real X gaps.
- Hardens text focus-LOD tuning thresholds so invalid minimum text width values
  fail open instead of hiding otherwise legible text.

### Boundary Selection
- Includes the landed #4 boundary-jump selection sync so `<<` / `>>` keeps the
  selected subtitle aligned with the half-open right-hand active subtitle.

## Validation

- `git diff --check` passed.
- Focused simulator tests passed:
  `TimelineRenderSurfaceStaticCacheTests`,
  `SegmentTimelineTextFocusLODPolicyTests`, and
  `SegmentTimelineCanvasDrawPlanTests`.
- Generic iOS build passed.
- Archive succeeded:
  `ios/Reports/Archives/Taption-01.00.71-128.xcarchive`.
- Export succeeded:
  `ios/Reports/TestFlightExport/01.00.71-128/Taption.ipa`.
- TestFlight upload succeeded and processed as `VALID` / `INTERNAL_ONLY`.
  Delivery UUID: `86bbc99c-7a85-4630-8220-7cde3ddc5aab`.
  Upload log: `ios/Reports/Logs/testflight-upload-01.00.71-128.log`.

## Remaining Device Proof

- Connected-iPad proof is still required for boundary-jump visual single
  highlight and 0% zoom frame-time/log improvement.
- Low-zoom Canvas/focus-LOD render-path wiring remains device-gated and is not
  enabled by this release note alone.
