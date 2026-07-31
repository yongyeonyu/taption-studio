# Taption 01.06.62 (694)

- Release app version: `01.06.62`
- Document version: `01.06.62-ios`
- App build number: `694`

This candidate restores input-callback-local subtitle boundary presentation,
adds the standard touchpad history gestures to the timeline surface, and keeps
all touchpad gesture policy in one UX owner.

## Immediate subtitle boundary presentation

- Every delivered boundary-drag sample publishes its visible preview before
  the main-actor input callback returns.
- The display clock remains only as a terminal-sample buffer; it is no longer
  the sole publisher of the live boundary preview.
- The exact document, undo and save mutation still commits once at release.

## Touchpad history gestures

- A two-finger single tap invokes subtitle edit undo.
- A nearby second two-finger tap resolves to the existing `→ I ←` timing action
  without also firing the pending undo.
- A three-finger tap invokes subtitle edit redo immediately.
- Window-level and timeline-surface history gestures share
  `TimelineTrackpadGesturePolicy.swift`; the two former standalone history
  policy files are removed.

## Transport icon

- The center `I` stroke in `→ I ←` is 30% longer while arrow geometry, stroke
  width, icon bounds and hit target remain unchanged.

## Documentation

- Fresh-chat Taption continuation now fetches and compares repository truth,
  falls back to installed readback evidence when no completed handoff folder
  exists, and avoids rebuilding unchanged candidates.

## Required gates

- Pass version and documentation validation.
- Execute the focused subtitle-boundary, touchpad-history, shuttle, transport
  icon and timeline-layout suites with nonzero execution.
- Pass the release checkpoint test and a serialized signed iOS Release build.
- Commit and push the complete candidate before connected-iPad installation.
- Install, launch and read back `01.06.62 (694)` on the connected iPad.
- Keep install/readback separate from direct physical touch observation.

## Evidence status

- Version and documentation validation pass for `01.06.62 (694)`.
- The focused simulator regression executes 218 tests with 218 passed, 0
  failed and 0 skipped. Evidence:
  `ios/Reports/20260801-694-focused-rerun.xcresult`.
- The release checkpoint executes 1 test with 1 passed, 0 failed and 0 skipped.
  Evidence: `ios/Reports/20260801-694-release-checkpoint.xcresult`.
- The serialized signed Release build, connected-device install and installed
  app readback remain post-commit gates.
- Direct physical touch and visual behavior remains owner-observed evidence.
