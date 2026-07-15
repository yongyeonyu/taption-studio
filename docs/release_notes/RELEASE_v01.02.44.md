# RELEASE v01.02.44

Release app version: `01.02.44`
Document version: `01.02.44-ios`
App build number: `276`

## Changes

- Separates oversized NLE editing, project import, playback, Whisper recognition,
  timeline rendering, waveform loading, keyboard navigation, and trackpad touch
  responsibilities into focused source files without changing product behavior.
- Clears the current Swift concurrency, actor-isolation, deprecated API, and
  audio-buffer ownership warnings found by the Release build audit.
- Moves project Photos identifier normalization into a pure policy with direct
  regression coverage.

## Validation

- `git diff --check` and version validation PASS.
- Generic iOS Debug and Release builds PASS with zero emitted warnings.
- Connected-iPad focused NLE, project import, playback, timeline, waveform, and
  project identifier tests PASS.
- Whisper, keyboard, and trackpad focused device verification is recorded in
  `docs/quality_validation/test_result.md`.
- This version is an internal source/device validation candidate; no TestFlight
  upload is claimed by this release note.
