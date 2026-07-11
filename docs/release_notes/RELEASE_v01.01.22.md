# RELEASE v01.01.22

Release date: 2026-07-12
Phase: IOS_REAL_TOUCH_STORAGE_GUARD_TEST_TILES_V01_01_22
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.01.21`
Release app version: `01.01.22`
Document version: `01.01.22-ios`
App build number: `154`

## Summary

This internal validation build repairs the real-touch readiness and video-only
fixture contracts, guards Whisper cache cleanup during downloads, and exposes
the Mac-driven real-touch flows in Taption Tests.

## Changes

- Replaced the stale real-touch editor selector with the live global-canvas
  readiness seam and normalized physical-test report paths.
- Treated the bundled sample as an intentional video-only fixture when no SRT
  ships with it.
- Deferred Whisper download-cache reclamation while a model download is active.
- Added highlighted Real-touch (XCUITest) tiles to the standalone test console.

## Validation

- Script suites, dry-run fixture preflight, and both generic iOS builds passed.
- Connected-iPad focused results are recorded in the Dex handoff.
