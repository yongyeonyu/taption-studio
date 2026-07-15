# RELEASE v01.02.45

Release app version: `01.02.45`
Document version: `01.02.45-ios`
App build number: `277`

## Changes

- Carries the `01.02.44` source-responsibility refactor, warning cleanup,
  fail-closed Whisper proof validation, and single-pass subtitle symbol
  normalization.
- Integrates the latest main snapshot optimization that removes the unconsumed
  export-cue index dictionary while preserving subtitle-index and D1 splice
  equivalence.

## Validation

- `git diff --check`, version validation, generic iOS Debug/Release builds, and
  focused subtitle-index/splice tests PASS.
- Connected-iPad build/install/launch/readback PASS at `01.02.45 (277)`.
- Earlier focused refactor evidence remains recorded in
  `docs/quality_validation/test_result.md`; no TestFlight upload is claimed.
