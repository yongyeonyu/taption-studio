# RELEASE v01.01.09

Release date: 2026-07-11
Phase: IOS_EDITOR_VALIDATION_V01_01_09
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.01.08`
Release app version: `01.01.09`
Document version: `01.01.09-ios`
App build number: `141`

## Summary

This owner-validation build adds the internal Taption Tests console and the
deterministic Help screenshot scenario foundation to the installed main app.

## Changes

- Internal Debug builds expose Test Console from Settings and reuse the existing
  beta-device-test runner and unified run store inside `com.taption.app`.
- Test Console guards permission, storage, and zero-execution outcomes before
  presenting a run as successful.
- The Help screenshot registry maps all 36 feature illustrations to deterministic
  scenarios; 28 use existing production fixtures and eight retain explicit
  follow-up seams rather than placeholder artwork.
- Subtitle export avatar caching is explicitly nonisolated for its off-main
  rendering path.

## Validation

- `TestConsoleModelTests` and `HelpScreenshotScenarioRegistryTests` passed
  34/34 with zero failures or skips.
- Current-tip generic iOS build passed; the prior avatar-cache isolation warning
  is absent.
- Device installation, console execution, run-store retrieval, and screenshot
  asset capture are recorded separately after installing this build.
