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

## Remaining Device Proof

- Connected-iPad proof is still required for boundary-jump visual single
  highlight and 0% zoom frame-time/log improvement.
- Low-zoom Canvas/focus-LOD render-path wiring remains device-gated and is not
  enabled by this release note alone.
