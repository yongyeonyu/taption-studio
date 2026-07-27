# Taption 01.06.14 (646)

- Release app version: `01.06.14`
- Document version: `01.06.14-ios`
- App build number: `646`

## Immediate subtitle timing alignment

- The main transport `I` timing-alignment action still commits exactly once on
  touch-down, before touch release.
- The 643-subtitle target lookup uses a precomputed boundary index and
  binary-local search instead of scanning the complete subtitle document for
  each press.
- The timing-only model commit carries its exact changed range through history,
  dirty-state and timeline-cache invalidation. Unchanged subtitle rows and
  cached ID indexes are retained.
- The next boundary lookup context is prepared away from the main input path so
  repeated alignment actions do not rebuild the complete index on touch-down.

## Validation

- Five focused timing-alignment tests pass, including the 643-subtitle
  4.167 ms interaction-budget gate.
- Version validation, generic iOS build, connected-iPad install/readback and
  observed physical timing logs are reported as separate evidence.
