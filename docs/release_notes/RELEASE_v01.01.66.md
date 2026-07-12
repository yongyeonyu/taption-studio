# RELEASE v01.01.66

Release date: 2026-07-12
Phase: DEVICE_INSTALLED
Base branch: `main`
Latest behavior-validated candidate: `v01.01.65`
Release app version: `01.01.66`
Document version: `01.01.66-ios`
App build number: `198`

## Summary

Create a unique iPad-installable build for the owner's download request. This
release changes version/build metadata and the active release-snapshot audit;
it does not claim new editor, playback, Recognition or export behavior.

## Validation

- version validation: PASS (`Version OK: 01.01.66`).
- active release-snapshot audit tests: `6/6` PASS; repository audit `20/20`
  PASS with source/installed `198` and behavior-validated `197` separated.
- touched automation suite: `35/35` PASS.
- generic iOS build: PASS,
  `ios/Reports/Logs/device-download-generic-ios-198.log`.
- connected-iPad package resolve, device build, one-time install and launch:
  PASS (`device-package-resolve.log`, `device-build.log`,
  `device-install.log`, `device-launch.log`).
- installed app metadata: `com.taption.app`, `01.01.66 (198)`.
- explicit no-reinstall relaunch returned PID `27098`; the process remained in
  the device process list.
- current container log contains `app_launched` with `version=01.01.66`,
  `build=198`, medium performance tier and integrated landscape/portrait policy:
  `ios/Reports/Automation/device-download-198/`.
- no same-version reinstall occurred. Install/launch/runtime-entry proof does
  not claim editor, playback, Recognition or export behavior completion; the
  latest behavior-validated candidate remains `01.01.65 (197)`.
