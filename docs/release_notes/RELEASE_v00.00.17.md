# Taption 00.00.17 (18)

- Release app version: `00.00.17`
- Document version: `00.00.17-ios`
- App build number: `18`

This candidate completes the frozen binary distribution path for the UI-free
`TaptionCoreEngine` public contract. It does not change source FPS, frame
boundaries, subtitle timing, project data, export output, or the app's local
Swift-package integration.

## Fixed

- Added a reproducible builder for iOS arm64 device and simulator
  `TaptionCoreEngine.xcframework` slices with library-evolution module
  interfaces and embedded contract-tag/source-revision metadata.
- Added a public binary-consumer fixture that typechecks against each emitted
  framework slice without `@testable` or the local package module.
- Kept `Packages/TaptionCoreEngine` as the app's canonical dependency and
  added an architecture guard against silently rewiring the app to the binary.
- Moved the durable binary-distribution contract to `API_CONTRACT.md` and
  `CODEMAP.md`; deleted the completed `01_ARCHITECTURE.md` plan.

## Evidence status

- Static diff validation, documentation-link validation, the CoreEngine public
  API suite, and XCFramework binary-consumer typechecks: passed for this
  candidate.
- Focused simulator tests: skipped by owner direction; no simulator runtime is
  used for this install.
- Serialized signed generic iOS build: pending for this candidate.
- Connected-iPad install, launch and bundle readback: pending for
  `com.taption.app`, `00.00.17 (18)` on iPad Pro 12.9-inch (6th generation).
- Physical-device interaction behavior: not implicated by this source-only
  distribution change and remains unproved until separately observed.
