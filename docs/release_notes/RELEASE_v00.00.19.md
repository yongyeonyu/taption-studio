# Taption 00.00.19 (20)

- Release app version: `00.00.19`
- Document version: `00.00.19-ios`
- App build number: `20`

This candidate moves the deterministic microphone recording-quality policy
into the UI-free `TaptionSpeechPolicy` local package. The app keeps its
existing recording, Apple Speech and UI ownership through a small adapter.
It does not change source FPS, frame boundaries, subtitle timing, project data
or export output.

## Fixed

- Added the public, UI-free `TaptionSpeechPolicy` package for RMS/peak quality
  classification and rolling warning hysteresis.
- Kept existing app-facing policy names through the app adapter, so capture,
  recognition runtime and UI publication stay in their current owners.
- Added package public-contract coverage and an app boundary test that rejects
  UI, capture, recognition-runtime and app-target imports from the package.

## Evidence status

- `TaptionSpeechPolicy` public-contract tests, static diff validation,
  documentation validation and version validation: required for this candidate.
- Serialized signed generic iOS build: required for this candidate.
- Connected-iPad install, launch and bundle readback: required for
  `com.taption.app`, `00.00.19 (20)` on iPad Pro 12.9-inch (6th generation).
- Physical microphone capture quality indication: unproved until directly
  observed on a connected device.
