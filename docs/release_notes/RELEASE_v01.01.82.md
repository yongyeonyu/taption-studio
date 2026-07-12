# RELEASE v01.01.82

Release app version: `01.01.82`
Document version: `01.01.82-ios`
App build number: `214`

## Scope

- Carries the WebRTC APM VAD integration and physical gate from `01.01.81 (213)`.
- Resolves the physical gate selector to the identified accessibility element regardless of element type.

## Validation

- Generic iOS build and focused APM unit tests: PASS on `01.01.80 (212)`.
- Connected-iPad UI automation: PASS (`1/1`) for menu visibility, OFF-to-ON toggle, and persisted selection.
- Runtime log gate: FAIL; the APM-enabled extraction returned `duration=0`, `range_count=0` in 3 ms. The UI pass is not counted as behavior proof.
