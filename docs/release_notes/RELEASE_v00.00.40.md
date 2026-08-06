# Taption 00.00.40 (41)

- Release app version: `00.00.40`
- Document version: `00.00.40-ios`
- App build number: `41`
- Engine contract: `01.06.00`

This candidate fixes waveform continuity during project-open loading and keeps
the same high-resolution renderer throughout timeline drag and release. Source
FPS, frame boundaries, subtitle timing, project data and export timing remain
unchanged.

## Fixed

- A valid memory or disk waveform cache is restored immediately during
  photo-library project open, before the player-ready gate releases background
  extraction. Starting a drag while refresh work is still deferred no longer
  removes cached waveform pixels.
- Pan, scrub and trim keep the Metal waveform as the visible pixel owner for the
  complete gesture. The retained SwiftUI Canvas remains resident as a fail-safe
  but no longer replaces Metal during shipping interaction, so drag and release
  use the same column density and visual resolution.
- Device diagnostics now read build provenance generated from the actual Git
  checkout on every app build. The log records the full commit SHA, branch/short
  SHA tag and commit date instead of stale hand-maintained constants.

## Diagnostics

- Cached preview logs identify eager project-open memory or disk restoration.
- Existing bounded `waveform_presented_frame` telemetry continues to report the
  actual pixel owner, live/page geometry, transform, frame span and Metal draw
  plan for physical-device comparison.

## Known issues

- Simulator and unit evidence cannot prove the physical iPad's moving waveform
  pixels. Representative-media drag/release observation remains a separate
  owner/device gate after installation.
- Edit-mode diamond-handle parity remains open and is not changed by this
  waveform candidate.

## Evidence status

- Focused waveform/project-open tests: 88 passed, 0 failed on the iPad Pro 13
  simulator (`2026-08-06-release-00.00.40-waveform-focused-final.xcresult`).
- Adjacent waveform/timeline regression tests: 226 passed, 0 failed
  (`2026-08-06-release-00.00.40-waveform-regression-final.xcresult`).
- Version contract validation passed for app `00.00.40`, build `41`, engine
  `01.06.00`.
- Signed device build, iPad installation/readback and TestFlight upload remain
  separate pending gates until produced from the clean release commit.
