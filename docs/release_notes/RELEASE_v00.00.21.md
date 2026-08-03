# Taption 00.00.21 (22)

- Release app version: `00.00.21`
- Document version: `00.00.21-ios`
- App build number: `22`

This TestFlight candidate hardens the package-owned subtitle-editing kernels
introduced in `TaptionCoreEngine 01.02.00`. It preserves the existing app
identity, source FPS, frame boundaries, subtitle timing, project data and
export output.

## Fixed

- Made ripple start-time calculation fail closed instead of trapping when a
  public raw-frame request exceeds representable `Int` arithmetic.
- Made drag-frame smoothing accept an extreme deliberate move without an
  overflowing subtraction or `abs(Int.min)` failure.
- Made magnetic snapping compare unsigned frame distances and ignore a
  candidate whose distance cannot be represented, while preserving existing
  distance, priority, exclusion and metadata behavior for valid frames.
- Restored the direct `TaptionSpeechPolicy` imports required by Swift 6 when
  the app test bundle exercises package-defined voice-quality members through
  the app-facing aliases.
- Added focused package regression coverage for all three overflow paths.
- Updated every TestFlight candidate checkpoint to `00.00.21 (22)`.

## Evidence status

- Static version, engine-boundary and diff validation: required for this
  candidate.
- `TaptionCoreEngine` public-contract and subtitle-editing tests: required for
  this candidate.
- App adapter test-bundle compilation and serialized generic iOS Release build:
  required for this candidate.
- Signed archive and App Store Connect IPA export: required for this candidate.
- App Store Connect upload and TestFlight processing state for
  `com.taption.studio`, `00.00.21 (22)`: required for this candidate.
- Connected-device install, launch, bundle readback and physical interaction:
  unproved by this TestFlight submission cycle.
