# RELEASE v01.02.42

Release app version: `01.02.42`
Document version: `01.02.42-ios`
App build number: `274`

## Changes

- Retains the stable silence-row UUID allocation removal from `01.02.41`.
- Stores frame-index UUID lookups as sorted integer offsets instead of duplicate full entries.
- Computes the latest frame-index entry during construction and removes the extra full-array maximum scan.
- Text-only cache replacement now uses the O(1) UUID offset directly instead of a linear entry search.

## Validation

- Playback subtitle sync, subtitle indexing, timeline rows, sorted-hint, and D1 timeline-cache splice focused tests PASS.
- The connected-iPad candidate measured cold p95 `10.091ms` and frame-index p95 regression beyond the 2% noise gate.
- This frame-index offset-map experiment is rejected and is not present in the final source.
