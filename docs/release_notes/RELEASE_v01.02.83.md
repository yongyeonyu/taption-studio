# RELEASE v01.02.83

Release app version: `01.02.83`
Document version: `01.02.83-ios`
App build number: `315`

Status: `PHASE3_PHASE4_INTEGRATED_VALIDATION_CANDIDATE` / `NOT_UPLOADED`

## Changes

- Integrates phase3 (A4 special-button rail + drag-and-drop palette, A5
  scissors tint by cut target, Q7 configurable keyboard shortcuts, lasso and
  English-translate wiring) and phase4 (subtitle search, YouTube chapter
  export, subtitle style presets) rebuilt on the ad-free main line.
- Cancels an obsolete debounced interaction-to-model zoom publish before an
  asynchronously restored project zoom is synchronized model-to-interaction
  (real-project segment-flicker fix, second stage).
- Fixes Q7 key-binding normalization: an action reassigned to a new chord now
  releases its old chord, so a later claim of that chord no longer erases the
  action's new binding.
- Marks the selected-clip stroke color nonisolated to clear a main-actor
  isolation warning in the scissors tint policy.

## Validation

- v314 candidate: hotfix suite 14/14 (simulator + connected iPad), phase4
  suites 28/28, phase3 suites 28/29 -> key-binding normalization fixed here.
- Version gate: this note satisfies `Scripts/validate_version.sh` for
  `01.02.83 (315)`.
