# Taption 01.03.77 (409)

- Release app version: `01.03.77`
- Document version: `01.03.77-ios`
- App build number: `409`
- Bundle identifier: `com.taption.app`
- Supported device families: iPhone and iPad (`TARGETED_DEVICE_FAMILY = 1,2`)

## Summary

- Adds a compact mandatory change-impact analysis contract to the root
  `AGENTS.md`.
- Adds a Taption-specific impact matrix covering editor state, frame timing,
  waveform generation, project persistence, subtitle rendering/export,
  keyboard focus, performance and device-specific paths.
- Adds a reusable project-local Codex skill for bounded pre-change analysis and
  post-change evidence reporting.
- Removes 37 disabled tests for discarded `.aissproj`, legacy direct-save and
  legacy backup contracts.
- Does not change application runtime behavior, UI or UX.

## TestFlight packaging

- Produces one signed universal iOS archive for both iPhone and iPad.
- Archive:
  `ios/Reports/Archives/Taption-01.03.77-409.xcarchive`.
- Export:
  `ios/Reports/TestFlightExport/01.03.77-409/Taption.ipa`.
- Upload log:
  `ios/Reports/Logs/testflight-upload-01.03.77-409.log`.
- Build, archive, upload, App Store Connect processing and physical-device
  behavior remain separate proof surfaces.
