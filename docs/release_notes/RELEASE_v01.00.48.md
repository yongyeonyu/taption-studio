# RELEASE v01.00.48

Release date: 2026-07-02
Phase: IOS_EDITOR_RELEASE_V01_00_48
Base branch: `main`
Immediately previous release: `v01.00.47`
Release app version: `01.00.48`
Document version: `01.00.48-ios`
App build number: `104`

## Summary

v01.00.48 refreshes the post-v01.00.47 NLE proof and release routing state.
The app-facing binary remains aligned with the paid-upfront public release
surface while the validation harness now resolves duplicate simulator devices by
UDID during timeline playback and AV1 rehearsals.

## Changes

- Recognizes the current connected-iPad NLE real-device proof gate as complete
  when the proof is current, SHA-matched, version-pinned, and device-launched.
- Keeps NLE snapshot wording aligned with the current `NLE C97` audit token.
- Resolves duplicated iPad simulator names to concrete UDIDs for timeline
  playback rehearsal, avoiding ambiguous `xcodebuild` destinations.
- Stabilizes the timeline UI drift proof by using the explicit play/pause
  control for playback state changes instead of relying on a center video-frame
  tap.
- Resolves duplicated simulator routing in the AV1 HEVC rehearsal and pins
  `simctl` environment setup to the same selected simulator UDID.

## Validation

- `git diff --check` passed.
- `cd ios && Scripts/validate_version.sh` passed with
  `Version OK: 01.00.48`.
- NLE full non-device rehearsal passed at
  `ios/Reports/Logs/current-head-full-non-device-allow-caffeinate-20260702T122615Z-manifest.json`.
  The run used `ALLOW_MISSING_CAFFEINATE=1` because host `caffeinate` was not
  staying alive; this is not sleep-guard proof.
- Connected-iPad install/launch passed for
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` with logs under
  `ios/Reports/Logs/device-build.log`, `device-install.log`, and
  `device-launch.log`.
- Connected-iPad NLE playback matrix passed for
  `ios/Reports/NLEValidationMatrix/current-head-nle-playback-proof-20260702T123536Z/manifest.json`
  with required failures `0`; snap-on and snap-off `nle_playback` both passed.
- Strict real-device NLE proof gate passed with `status=proved` at
  `ios/Reports/Logs/current-head-nle-real-device-proof-20260702T123536Z-analysis.txt`.
- NLE completion audit is improved to `proved=9`, `partial=6`, `unproved=0`.
  Remaining partials are visual/manual proof, connected keyboard/focus proof,
  and representative AV1 device route proof, not TestFlight delivery blockers.
- Release archive passed:
  `ios/Reports/Archives/Taption-01.00.48-104.xcarchive`.
- App Store Connect export passed:
  `ios/Reports/TestFlightExport/01.00.48-104/Taption.ipa`.
- TestFlight upload passed and App Store Connect processing returned
  `VALID` / `INTERNAL_ONLY`. Delivery UUID:
  `c70412ef-6a79-44bd-b17d-048f099537b1`.
- Binary-size observation was refreshed at
  `docs/validation_evidence/release_binary_size_observations.json`; IPA size is
  `25.6MB`, app bundle size is `41.9MB`, and archive size is `93.0MB`.

## Next Owner

Connected-iPad touch/L-handle physical coordinate proof remains blocked until
host Automation Mode allows the XCUITest body to run. App Store account-side
metadata, pricing, screenshot, privacy answer, and public support URL proof
remain separate open gates.
