# Taption 00.00.20 (21)

- Release app version: `00.00.20`
- Document version: `00.00.20-ios`
- App build number: `21`

This candidate creates the separate Taption Studio app identity. It changes
the production bundle ID, iCloud container, background-task namespace,
diagnostic namespace and default device-validation targets from
`com.taption.app` to `com.taption.studio`. It also moves deterministic frame,
interval, 240 Hz interaction-budget and cache-allocation kernels into
`TaptionCoreEngine 01.02.00`, while live device-resource and subtitle/project
model ownership remains in the app adapter. It does not change source FPS,
frame boundaries, subtitle timing, project data or export output.

## Fixed

- Registered the `com.taption.studio` App ID for the separate Taption Studio
  App Store Connect product.
- Isolated on-device caches, diagnostics, background-task registrations and
  iCloud document scope under the Taption Studio namespace.
- Added package-owned frame quantization, timeline interval indexing, 240 Hz
  interaction budgets and cache byte/LOD allocation with source-compatible app
  adapters.
- Added a package-owned subtitle-editing calculation bundle for ripple timing,
  drag smoothing and raw-frame magnetic snapping. Subtitle, VAD, cut and
  project-model data is flattened by the app adapter and never enters the
  package.
- Updated the TestFlight candidate version and every repository release
  checkpoint to `00.00.20 (21)`.

## Evidence status

- Static identity, localization, diff, engine-boundary and version validation:
  required for this candidate.
- `TaptionCoreEngine` public-contract tests and app adapter test-bundle build:
  required for this candidate.
- Serialized signed generic iOS archive and App Store Connect IPA export:
  required for this candidate.
- App Store Connect upload and TestFlight processing state for
  `com.taption.studio`, `00.00.20 (21)`: required for this candidate.
- Connected-device install, launch, bundle readback and physical interaction:
  unproved by this TestFlight submission cycle.
