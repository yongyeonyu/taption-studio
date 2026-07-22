# Taption 01.03.92 (424)

- Release app version: `01.03.92`
- Document version: `01.03.92-ios`
- App build number: `424`
- Bundle identifier: `com.taption.app`

## Scope

- Global-canvas overview dragging keeps the leaf playhead live while deferring
  root subtitle and NLE clip selection publication until release, reducing
  large-project SwiftUI invalidation fan-out.
- Detailed timeline navigation and waveform scrubbing retain their existing
  live-selection behavior.
- Carries the verified `01.03.90 (422)` timeline scrub diagnostic baseline.

## Verification

- Focused global-canvas overview selection-deferral tests and adjacent playback
  selection suites must pass with non-zero executed-test counts.
- Generic arm64 iOS build must pass.
- Connected USB iPad install/readback must report `01.03.92 (424)`.
- Device interaction-performance evidence must retain D1/D2 behavior and prove
  the D3 root-selection publication contract.
